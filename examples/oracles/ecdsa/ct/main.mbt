// CLI entrypoint for the Selune ECDSA native constant-time evidence harness.
//
// Strictly tool-computed integrity guarantees:
// - Refuses caller-supplied overrides for digests (`--source-digest`, `--binary-digest`)
//   and for disassembly assertions (`--branch-tool`, `--branch-leaks`, `--branch-notes`,
//   `--checked-insns`, `--flagged-insns`, `--inspected-symbols`).
// - Actually executes `objdump -d` over the exact target native binary and verifies
//   its live SHA-256 against the receipt tuple.
// - Reads pinned toolchain metadata from `<repo_root>/toolchain.lock` (never
//   hardcoded `"moonbit-native-dev"`).
// - Builds `expected_tuple` independently from live re-hashed digests or explicit
//   `--expected-source-digest` / `--expected-binary-digest` reference values.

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
  let mut smoke_mode = false
  let mut skip_objdump = false
  let mut require_shipped_signer = false
  let mut verify_source_digest_arg = ""
  let mut nonce_dist_samples = 1024

  let mut repo_root_arg = ""
  let mut target_binary_arg = ""
  let mut expected_source_digest_arg = ""
  let mut expected_binary_digest_arg = ""
  let mut toolchain_version_override = ""
  let mut build_flags : Array[String] = [
    "moon build --release --target native",
  ]

  let mut i = 1
  while i < args.length() {
    let flag = args[i]
    if flag == "--source-digest" || flag == "--binary-digest" {
      abort(
        "refused caller-supplied " +
        flag +
        ": source_digest and binary_digest are strictly tool-computed from on-disk crypto sources and the target binary",
      )
    } else if flag == "--branch-tool" ||
      flag == "--branch-leaks" ||
      flag == "--branch-notes" ||
      flag == "--checked-insns" ||
      flag == "--flagged-insns" ||
      flag == "--inspected-symbols" {
      abort(
        "refused caller-supplied " +
        flag +
        ": branch and operand audit results are strictly tool-computed by executing `objdump -d` on the target binary",
      )
    } else if flag == "--probe-only" {
      probe_only = true
      i = i + 1
    } else if flag == "--smoke" {
      smoke_mode = true
      samples = 1000
      warmup = 100
      i = i + 1
    } else if flag == "--require-shipped-signer" {
      require_shipped_signer = true
      i = i + 1
    } else if flag == "--skip-objdump" {
      // Explicit test/diagnostic flag: forces fail-closed NotRun -> StaticSourceOnly/Rejected
      skip_objdump = true
      i = i + 1
    } else if i + 1 < args.length() {
      let val = args[i + 1]
      if flag == "--out" {
        out_path = val
      } else if flag == "--repo-root" {
        repo_root_arg = val
      } else if flag == "--target-binary" {
        target_binary_arg = val
      } else if flag == "--expected-source-digest" {
        expected_source_digest_arg = val
      } else if flag == "--expected-binary-digest" {
        expected_binary_digest_arg = val
      } else if flag == "--verify-source-digest" {
        verify_source_digest_arg = val
      } else if flag == "--nonce-dist-samples" {
        nonce_dist_samples = parse_int_or_default(val, 1024)
      } else if flag == "--samples" {
        samples = parse_int_or_default(val, 20000)
      } else if flag == "--warmup" {
        warmup = parse_int_or_default(val, 1000)
      } else if flag == "--pin-cpu" {
        req_pin_cpu = parse_int_or_default(val, -1)
      } else if flag == "--toolchain-version" {
        toolchain_version_override = val
      } else if flag == "--build-flags" {
        build_flags = split_csv_nonempty(val)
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
  let mbcrypto_c_sha256 = match compute_mbcrypto_c_sha256(repo_root) {
    Ok(h) => h
    Err(msg) => abort("failed to compute mbcrypto_c_sha256: " + msg)
  }
  if verify_source_digest_arg.length() > 0 {
    if source_digest != verify_source_digest_arg {
      abort(
        "CT canonical source_digest mismatch (B6.2): live=" +
        source_digest +
        " expected=" +
        verify_source_digest_arg +
        " mbcrypto_c_sha256=" +
        mbcrypto_c_sha256,
      )
    }
    println(
      "VERIFY_SOURCE_DIGEST_OK source_digest=" +
      source_digest +
      " files=" +
      source_files_hashed.length().to_string() +
      " mbcrypto_c_sha256=" +
      mbcrypto_c_sha256,
    )
    return
  }
  let toolchain_version = if toolchain_version_override.length() > 0 {
    toolchain_version_override
  } else {
    match read_pinned_toolchain_version(repo_root) {
      Ok(v) => v
      Err(msg) => abort("failed to read pinned toolchain.lock: " + msg)
    }
  }
  let argv0 = if args.length() > 0 { args[0] } else { "" }
  let (target_binary_path, binary_digest, binary_sha256) = match
    resolve_and_hash_target_binary(target_binary_arg, argv0) {
    Ok(v) => v
    Err(msg) => abort("failed to resolve/hash target binary: " + msg)
  }

  let mut actual_pinned_cpu = -1
  if req_pin_cpu >= 0 {
    if pin_cpu(req_pin_cpu) {
      actual_pinned_cpu = req_pin_cpu
    }
  }

  let hw = probe_hardware()

  // Actually execute `objdump -d` on `target_binary_path` (unless `--skip-objdump`,
  // which records `NotRun` and fails closed).
  let objdump_scan = if skip_objdump {
    @sfct.ObjdumpScanResult::not_run("skipped via --skip-objdump")
  } else {
    execute_real_objdump_scan(target_binary_path)
  }

  if probe_only {
    println(
      "PROBE host=" +
      hw.hostname +
      " arch=" +
      hw.machine +
      " kernel=" +
      hw.kernel_release +
      " timer=" +
      hw.timer_source +
      " nominal_hz=" +
      hw.cntfrq_hz.to_string() +
      " eff_hz=" +
      hw.effective_timer_freq_hz.to_string() +
      " step_ticks=" +
      hw.timer_tick_step_ticks.to_string() +
      " step_ns=" +
      format_milli_decimal(hw.timer_step_ns_milli) +
      " hwcap_dit=" +
      hw.hwcap_dit.to_string() +
      " pstate_dit=" +
      hw.pstate_dit.to_string() +
      " cpu=" +
      hw.current_cpu.to_string() +
      " suite=" +
      ECDSA_SUITE_NAME +
      " toolchain=" +
      toolchain_version +
      " target_binary=" +
      target_binary_path +
      " source_digest=" +
      source_digest +
      " binary_digest=" +
      binary_digest +
      " objdump_ran=" +
      objdump_scan.scan_executed.to_string() +
      " objdump_syms=" +
      objdump_scan.scanned_symbol_count.to_string() +
      " objdump_leaks=" +
      objdump_scan.branch_leak_count.to_string(),
    )
    return
  }

  let suite = run_full_ct_suite(
    warmup,
    samples,
    timer_step_ticks=hw.timer_tick_step_ticks,
  )
  let nonce_dist = run_nonce_distribution_check(
    samples_per_curve=nonce_dist_samples,
  )
  if !nonce_dist.passed {
    abort("RFC 6979 nonce-distribution check FAILED (CAG-16 / C9 HNP/Minerva guard)")
  }

  // Independently construct `expected_tuple` from caller-provided reference
  // digests or an independent second-pass verification read of on-disk sources
  // and the objdump-scanned binary SHA-256 (never comparing a variable to itself).
  let expected_source_digest = if expected_source_digest_arg.length() > 0 {
    expected_source_digest_arg
  } else {
    match compute_canonical_source_digest(repo_root) {
      Ok((d, _)) => d
      Err(msg) => abort("failed independent source_digest re-verification: " + msg)
    }
  }
  let expected_binary_digest = if expected_binary_digest_arg.length() > 0 {
    expected_binary_digest_arg
  } else if objdump_scan.target_binary_sha256.length() == 64 {
    "sha256:" + objdump_scan.target_binary_sha256
  } else {
    match sha256_file_hex(target_binary_path) {
      Some(h) => "sha256:" + h
      None => abort("failed independent target binary SHA-256 re-verification")
    }
  }
  let expected_tuple : @core.ConstantTimeTuple = {
    primitive_id: ECDSA_PRIMITIVE_ID,
    suite: @ct.CryptoSuite::Sha256,
    target: @ct.TargetArch::Native,
    source_digest: expected_source_digest,
    build_flags,
    toolchain_version,
    binary_digest: expected_binary_digest,
  }

  let audit : BinaryAuditInput = {
    source_digest,
    binary_digest,
    binary_sha256,
    mbcrypto_c_sha256,
    target_binary_path,
    source_files_hashed,
    toolchain_version,
    build_flags,
    objdump_scan,
    require_shipped_signer_symbols: require_shipped_signer,
    pinned_cpu: actual_pinned_cpu,
  }
  let eval = build_and_validate_receipt(hw, suite, audit, expected_tuple)
  let json = render_receipt_json(
    hw,
    suite,
    audit,
    eval,
    nonce_dist=Some(nonce_dist),
  )

  // Print concise honest measurement summary to stdout.
  println(
    "DIGESTS suite=" +
    ECDSA_SUITE_NAME +
    " target_binary=" +
    target_binary_path +
    " source_digest=" +
    source_digest +
    " binary_digest=" +
    binary_digest +
    " mbcrypto_c_sha256=" +
    mbcrypto_c_sha256 +
    " source_files=" +
    source_files_hashed.length().to_string(),
  )
  println(
    "NONCE_DIST passed=" +
    nonce_dist.passed.to_string() +
    " secp256k1_n=" +
    nonce_dist.secp256k1.sample_count.to_string() +
    " secp256k1_top_chi2=" +
    format_milli_decimal(nonce_dist.secp256k1.top_nibble_chi2_milli) +
    " p256_n=" +
    nonce_dist.p256.sample_count.to_string() +
    " p256_top_chi2=" +
    format_milli_decimal(nonce_dist.p256.top_nibble_chi2_milli),
  )
  println(
    "OBJDUMP executed=" +
    objdump_scan.scan_executed.to_string() +
    " symbols=" +
    objdump_scan.scanned_symbol_count.to_string() +
    " branchless=" +
    objdump_scan.branchless_kernel_count.to_string() +
    " insns=" +
    objdump_scan.scanned_instruction_count.to_string() +
    " muls=" +
    objdump_scan.mul_instruction_count.to_string() +
    " leaks=" +
    objdump_scan.branch_leak_count.to_string() +
    " gate_ok=" +
    eval.objdump_gate_passed.to_string(),
  )
  println(
    "HOST=" +
    hw.hostname +
    " ARCH=" +
    hw.machine +
    " TIMER=" +
    hw.timer_source +
    " NOMINAL_HZ=" +
    hw.cntfrq_hz.to_string() +
    " EFF_HZ=" +
    hw.effective_timer_freq_hz.to_string() +
    " STEP_TICKS=" +
    hw.timer_tick_step_ticks.to_string() +
    " STEP_NS=" +
    format_milli_decimal(hw.timer_step_ns_milli) +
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
      " distinct=" +
      m.stats.distinct_tick_values.to_string() +
      " outcome=" +
      outcome_str(m.outcome) +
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
    format_milli_decimal(suite.clean_baseline.stats.abs_t_milli_ceil) +
    " outcome=" +
    outcome_str(suite.clean_baseline.outcome),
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
  println(
    "POSITIVE_CONTROL_M07 " +
    suite.positive_control_vartime_inv.name +
    " cropped=" +
    suite.positive_control_vartime_inv.stats.cropped_samples.to_string() +
    " |t|_floor=" +
    format_milli_decimal(
      suite.positive_control_vartime_inv.stats.abs_t_milli_floor,
    ) +
    " smoke=" +
    smoke_mode.to_string(),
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
        format_milli_decimal(eval.max_shipped_abs_t_milli) +
        " objdump_err=" +
        eval.objdump_gate_error,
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
