///|
/// Whitebox tests for Unified Memory Telemetry (`SRC-001`) and Memory & Disk Admission (`SRC-002`).

///|
fn tel_test_meminfo_fixture(avail_gib : Int64) -> MemInfo {
  {
    mem_total_bytes: 128L * GIB,
    mem_available_bytes: avail_gib * GIB,
    swap_total_bytes: 16L * GIB,
    swap_free_bytes: 16L * GIB,
  }
}

///|
fn tel_test_psi_fixture(some_avg10 : Int, full_avg10 : Int) -> MemoryPsi {
  {
    some: {
      avg10_hundredths: some_avg10,
      avg60_hundredths: 5,
      avg300_hundredths: 11,
      total_us: 1_299_090_939L,
    },
    full: {
      avg10_hundredths: full_avg10,
      avg60_hundredths: 0,
      avg300_hundredths: 0,
      total_us: 42_000L,
    },
  }
}

///|
fn tel_test_mount_fixture(
  total_bytes : Int64,
  used_bytes : Int64,
  free_bytes : Int64,
  total_inodes? : Int64 = 1_000_000L,
  used_inodes? : Int64 = 1_000L,
  is_tmpfs? : Bool = true,
) -> MountStat {
  {
    total_bytes,
    free_bytes,
    used_bytes,
    total_inodes,
    free_inodes: total_inodes - used_inodes,
    used_inodes,
    fs_magic: if is_tmpfs { TMPFS_MAGIC } else { 0xEF53L },
    dev_id: 42L,
    is_tmpfs,
  }
}

///|
fn tel_test_gpu_healthy() -> GpuObservation {
  {
    aggregate_memory: Unavailable("aggregate GPU memory counter unavailable ([N/A])"),
    processes: Available([
      {
        pid: 4217,
        process_name: "/usr/bin/python3 --serve",
        used_memory_bytes: 262L * MIB,
      },
    ]),
    temperature_c: Available(54),
  }
}

///|
fn tel_test_gpu_all_unavailable() -> GpuObservation {
  {
    aggregate_memory: Unavailable("UMA aggregate memory counter not exposed"),
    processes: Unavailable("per-process GPU counters unavailable ([Not Supported])"),
    temperature_c: Unavailable("GPU thermal sensor unavailable"),
  }
}

///|
fn tel_test_healthy_telemetry() -> HostTelemetry {
  build_host_telemetry(
    100_000L,
    1_796_000_000_000L,
    30_000L,
    "/mnt/ai-scratch",
    "/run/user/1000/disk-governor/STOP",
    false,
    tel_test_meminfo_fixture(72L),
    Available(tel_test_psi_fixture(14, 0)),
    Available(tel_test_mount_fixture(16L * GIB, 1L * GIB, 15L * GIB)),
    tel_test_gpu_healthy(),
  )
}

///|
test "tel_meminfo_parser_exact_bytes_and_errors" {
  let raw =
    #|MemTotal:       126120948 kB
    #|MemFree:         6337952 kB
    #|MemAvailable:   77062624 kB
    #|SwapTotal:      16777216 kB
    #|SwapFree:       10485760 kB
  let m = parse_proc_meminfo(raw).unwrap()
  assert_eq(m.mem_total_bytes, 126_120_948L * 1024L)
  assert_eq(m.mem_available_bytes, 77_062_624L * 1024L)
  assert_eq(m.swap_total_bytes, 16_777_216L * 1024L)
  assert_eq(m.swap_free_bytes, 10_485_760L * 1024L)

  // Explicit B / MiB / GiB units and omitted swap defaults to 0
  let mixed =
    #|MemTotal: 64 GiB
    #|MemAvailable: 32768 MiB
  let m2 = parse_proc_meminfo(mixed).unwrap()
  assert_eq(m2.mem_total_bytes, 64L * GIB)
  assert_eq(m2.mem_available_bytes, 32768L * MIB)
  assert_eq(m2.swap_total_bytes, 0L)
  assert_eq(m2.swap_free_bytes, 0L)

  // Error cases
  assert_true(parse_proc_meminfo("MemAvailable: 1024 kB") is Err(_))
  assert_true(parse_proc_meminfo("MemTotal: 1024 kB") is Err(_))
  assert_true(parse_proc_meminfo("MemTotal: 0 kB\nMemAvailable: 0 kB") is Err(_))
  assert_true(parse_proc_meminfo("MemTotal: abc kB\nMemAvailable: 1024 kB") is Err(_))
  assert_true(parse_proc_meminfo("MemTotal: 1024 TB\nMemAvailable: 1024 kB") is Err(_))
  assert_true(
    parse_proc_meminfo("MemTotal: 9223372036854775807 kB\nMemAvailable: 1024 kB")
    is Err(_),
  )
}

///|
test "tel_psi_parser_fixed_point_hundredths_and_errors" {
  let raw =
    #|some avg10=0.14 avg60=0.05 avg300=0.11 total=1299090939
    #|full avg10=5.01 avg60=1.00 avg300=100.00 total=1093042061
  let p = parse_proc_memory_psi(raw).unwrap()
  assert_eq(p.some.avg10_hundredths, 14)
  assert_eq(p.some.avg60_hundredths, 5)
  assert_eq(p.some.avg300_hundredths, 11)
  assert_eq(p.some.total_us, 1_299_090_939L)
  assert_eq(p.full.avg10_hundredths, 501)
  assert_eq(p.full.avg60_hundredths, 100)
  assert_eq(p.full.avg300_hundredths, 10000)
  assert_eq(p.full.total_us, 1_093_042_061L)
  assert_eq(format_hundredths_pct(14), "0.14")
  assert_eq(format_hundredths_pct(500), "5.00")
  assert_eq(format_hundredths_pct(1501), "15.01")

  // Short decimal & whole integer forms
  let short_raw =
    #|some avg10=5 avg60=5.5 avg300=0.0 total=0
    #|full avg10=1.0 avg60=0 avg300=0.05
  let p2 = parse_proc_memory_psi(short_raw).unwrap()
  assert_eq(p2.some.avg10_hundredths, 500)
  assert_eq(p2.some.avg60_hundredths, 550)
  assert_eq(p2.full.avg10_hundredths, 100)
  assert_eq(p2.full.avg300_hundredths, 5)
  assert_eq(p2.full.total_us, 0L)

  // Error cases
  assert_true(parse_proc_memory_psi("some avg10=0.00 avg60=0.00 avg300=0.00") is Err(_))
  assert_true(parse_proc_memory_psi("full avg10=0.00 avg60=0.00 avg300=0.00") is Err(_))
  assert_true(
    parse_proc_memory_psi(
      "some avg10=100.01 avg60=0.00 avg300=0.00\nfull avg10=0.00 avg60=0.00 avg300=0.00",
    )
    is Err(_),
  )
  assert_true(
    parse_proc_memory_psi(
      "some avg10=1.234 avg60=0.00 avg300=0.00\nfull avg10=0.00 avg60=0.00 avg300=0.00",
    )
    is Err(_),
  )
}

///|
test "tel_gpu_nvidia_smi_parsers_available_and_unavailable" {
  // Valid compute-apps CSV including embedded commas in process arguments and header row
  let csv =
    #|pid, process_name, used_gpu_memory [MiB]
    #|4217, /usr/lib/chromium/chromium --flags=a,b,c --gpu, 262
    #|8890, /usr/bin/vllm, 4 GiB
  match parse_nvidia_smi_compute_apps(csv) {
    Available(entries) => {
      assert_eq(entries.length(), 2)
      assert_eq(entries[0].pid, 4217)
      assert_eq(entries[0].process_name, "/usr/lib/chromium/chromium --flags=a,b,c --gpu")
      assert_eq(entries[0].used_memory_bytes, 262L * MIB)
      assert_eq(entries[1].pid, 8890)
      assert_eq(entries[1].used_memory_bytes, 4L * GIB)
      assert_eq(
        observed_gpu_process_bytes(Available(entries)),
        Some(262L * MIB + 4L * GIB),
      )
    }
    Unavailable(r) => abort("expected available GPU processes, got: " + r)
  }

  // Empty or no running processes => Available([])
  assert_eq(parse_nvidia_smi_compute_apps(""), Available([]))
  assert_eq(parse_nvidia_smi_compute_apps("No running processes found\n"), Available([]))

  // Unavailable per-process counters NEVER fabricate 0
  let na_obs = parse_nvidia_smi_compute_apps("4217, /usr/bin/python3, [N/A]\n")
  match na_obs {
    Unavailable(_) => assert_eq(observed_gpu_process_bytes(na_obs), None)
    Available(_) => abort("expected Unavailable for [N/A] GPU memory")
  }
  let ns_obs = parse_nvidia_smi_compute_apps("4217, /usr/bin/python3, [Not Supported]\n")
  match ns_obs {
    Unavailable(_) => assert_eq(observed_gpu_process_bytes(ns_obs), None)
    Available(_) => abort("expected Unavailable for [Not Supported] GPU memory")
  }

  // Unified-memory Spark nvidia-smi gpu query: `[N/A], [N/A], 54`
  let (agg_uma, temp_uma) = parse_nvidia_smi_gpu_query("[N/A], [N/A], 54\n")
  match agg_uma {
    Unavailable(_) => ()
    Available(_) => abort("expected Unavailable aggregate memory on UMA")
  }
  assert_eq(temp_uma, Available(54))

  // Multi-GPU discrete query: sums aggregate memory and tracks max temp
  let (agg_multi, temp_multi) = parse_nvidia_smi_gpu_query(
    "8192, 1024, 62\n8192, 2048, 78\n",
  )
  assert_eq(agg_multi, Available({ total_bytes: 16384L * MIB, used_bytes: 3072L * MIB }))
  assert_eq(temp_multi, Available(78))
}

///|
test "tel_severity_exact_boundaries" {
  let healthy_mem = tel_test_meminfo_fixture(32L)
  let healthy_psi = Available(tel_test_psi_fixture(0, 0))
  let healthy_mount = Available(tel_test_mount_fixture(16L * GIB, 1L * GIB, 15L * GIB))
  let no_gpu = tel_test_gpu_all_unavailable()

  // MemAvailable: < 24 GiB warn, < 16 GiB crit
  let (s_24, _) = classify_telemetry_severity(
    { ..healthy_mem, mem_available_bytes: 24L * GIB },
    healthy_psi,
    healthy_mount,
    no_gpu,
    false,
  )
  assert_eq(s_24, Healthy)
  let (s_24_m1, _) = classify_telemetry_severity(
    { ..healthy_mem, mem_available_bytes: 24L * GIB - 1L },
    healthy_psi,
    healthy_mount,
    no_gpu,
    false,
  )
  assert_eq(s_24_m1, Warning)
  let (s_16, _) = classify_telemetry_severity(
    { ..healthy_mem, mem_available_bytes: 16L * GIB },
    healthy_psi,
    healthy_mount,
    no_gpu,
    false,
  )
  assert_eq(s_16, Warning)
  let (s_16_m1, _) = classify_telemetry_severity(
    { ..healthy_mem, mem_available_bytes: 16L * GIB - 1L },
    healthy_psi,
    healthy_mount,
    no_gpu,
    false,
  )
  assert_eq(s_16_m1, Critical)

  // Scratch bytes: >= 75% warn, >= 90% crit
  let (sb_below75, _) = classify_telemetry_severity(
    healthy_mem,
    healthy_psi,
    Available(tel_test_mount_fixture(16L * GIB, 12L * GIB - 1L, 4L * GIB + 1L)),
    no_gpu,
    false,
  )
  assert_eq(sb_below75, Healthy)
  let (sb_at75, _) = classify_telemetry_severity(
    healthy_mem,
    healthy_psi,
    Available(tel_test_mount_fixture(16L * GIB, 12L * GIB, 4L * GIB)),
    no_gpu,
    false,
  )
  assert_eq(sb_at75, Warning)
  let (sb_below90, _) = classify_telemetry_severity(
    healthy_mem,
    healthy_psi,
    Available(tel_test_mount_fixture(1000L, 899L, 101L)),
    no_gpu,
    false,
  )
  assert_eq(sb_below90, Warning)
  let (sb_at90, _) = classify_telemetry_severity(
    healthy_mem,
    healthy_psi,
    Available(tel_test_mount_fixture(1000L, 900L, 100L)),
    no_gpu,
    false,
  )
  assert_eq(sb_at90, Critical)

  // Scratch inodes: no warn threshold, >= 90% crit
  let (si_89, _) = classify_telemetry_severity(
    healthy_mem,
    healthy_psi,
    Available(tel_test_mount_fixture(16L * GIB, 1L * GIB, 15L * GIB, total_inodes=1000L, used_inodes=899L)),
    no_gpu,
    false,
  )
  assert_eq(si_89, Healthy)
  let (si_90, _) = classify_telemetry_severity(
    healthy_mem,
    healthy_psi,
    Available(tel_test_mount_fixture(16L * GIB, 1L * GIB, 15L * GIB, total_inodes=1000L, used_inodes=900L)),
    no_gpu,
    false,
  )
  assert_eq(si_90, Critical)

  // PSI some avg10: > 5.00% warn, > 15.00% crit
  assert_eq(
    classify_telemetry_severity(healthy_mem, Available(tel_test_psi_fixture(500, 0)), healthy_mount, no_gpu, false).0,
    Healthy,
  )
  assert_eq(
    classify_telemetry_severity(healthy_mem, Available(tel_test_psi_fixture(501, 0)), healthy_mount, no_gpu, false).0,
    Warning,
  )
  assert_eq(
    classify_telemetry_severity(healthy_mem, Available(tel_test_psi_fixture(1500, 0)), healthy_mount, no_gpu, false).0,
    Warning,
  )
  assert_eq(
    classify_telemetry_severity(healthy_mem, Available(tel_test_psi_fixture(1501, 0)), healthy_mount, no_gpu, false).0,
    Critical,
  )

  // PSI full avg10: > 1.00% warn, > 10.00% crit
  assert_eq(
    classify_telemetry_severity(healthy_mem, Available(tel_test_psi_fixture(0, 100)), healthy_mount, no_gpu, false).0,
    Healthy,
  )
  assert_eq(
    classify_telemetry_severity(healthy_mem, Available(tel_test_psi_fixture(0, 101)), healthy_mount, no_gpu, false).0,
    Warning,
  )
  assert_eq(
    classify_telemetry_severity(healthy_mem, Available(tel_test_psi_fixture(0, 1000)), healthy_mount, no_gpu, false).0,
    Warning,
  )
  assert_eq(
    classify_telemetry_severity(healthy_mem, Available(tel_test_psi_fixture(0, 1001)), healthy_mount, no_gpu, false).0,
    Critical,
  )

  // GPU temp (when available): >= 85 C warn, >= 92 C crit
  assert_eq(
    classify_telemetry_severity(
      healthy_mem,
      healthy_psi,
      healthy_mount,
      { ..no_gpu, temperature_c: Available(84) },
      false,
    ).0,
    Healthy,
  )
  assert_eq(
    classify_telemetry_severity(
      healthy_mem,
      healthy_psi,
      healthy_mount,
      { ..no_gpu, temperature_c: Available(85) },
      false,
    ).0,
    Warning,
  )
  assert_eq(
    classify_telemetry_severity(
      healthy_mem,
      healthy_psi,
      healthy_mount,
      { ..no_gpu, temperature_c: Available(91) },
      false,
    ).0,
    Warning,
  )
  assert_eq(
    classify_telemetry_severity(
      healthy_mem,
      healthy_psi,
      healthy_mount,
      { ..no_gpu, temperature_c: Available(92) },
      false,
    ).0,
    Critical,
  )

  // Disk governor STOP always elevates to Critical
  assert_eq(
    classify_telemetry_severity(healthy_mem, healthy_psi, healthy_mount, no_gpu, true).0,
    Critical,
  )

  // Overflow-free exact ratio check near Int64::max
  assert_true(ratio_ge_percent(8_301_034_833_169_298_227L, 9_223_372_036_854_775_807L, 90L))
  assert_false(ratio_ge_percent(8_301_034_833_169_298_226L, 9_223_372_036_854_775_807L, 90L))
}

///|
test "tel_healthy_status_text_and_json_consistency" {
  let t = tel_test_healthy_telemetry()
  assert_eq(t.severity, Healthy)
  let text = format_telemetry_text(t)
  let json = format_telemetry_json(t)

  // Identical severity, sample times, amounts, units, and GPU observations in text & JSON
  assert_true(text.contains("severity: healthy"))
  assert_true(json.contains("\"severity\":\"healthy\""))

  assert_true(text.contains("sample_boottime_ms: 100000 ms"))
  assert_true(json.contains("\"sample_boottime_ms\":100000"))
  assert_true(text.contains("sample_realtime_ms: 1796000000000 ms"))
  assert_true(json.contains("\"sample_realtime_ms\":1796000000000"))

  let mem_total_s = (128L * GIB).to_string()
  let mem_avail_s = (72L * GIB).to_string()
  assert_true(text.contains("memory.mem_total_bytes: " + mem_total_s + " B"))
  assert_true(json.contains("\"mem_total_bytes\":" + mem_total_s))
  assert_true(text.contains("memory.mem_available_bytes: " + mem_avail_s + " B"))
  assert_true(json.contains("\"mem_available_bytes\":" + mem_avail_s))

  assert_true(text.contains("psi.some_avg10_pct: 0.14 %"))
  assert_true(json.contains("\"some_avg10_pct\":0.14"))
  assert_true(text.contains("scratch.used_bytes_pct: 6.25 %"))
  assert_true(json.contains("\"used_bytes_pct\":6.25"))

  let proc_bytes_s = (262L * MIB).to_string()
  assert_true(text.contains("gpu.processes.observed_used_bytes: " + proc_bytes_s + " B"))
  assert_true(json.contains("\"observed_used_bytes\":" + proc_bytes_s))
  assert_true(text.contains("gpu.temperature_c: 54 C"))
  assert_true(json.contains("\"temperature_c\":54"))
  assert_true(json.contains("\"units\":{\"memory\":\"B\",\"time\":\"ms\""))
}

///|
test "tel_unavailable_gpu_counters_excluded_from_admission" {
  let t = build_host_telemetry(
    200_000L,
    1_796_000_100_000L,
    30_000L,
    "/mnt/ai-scratch",
    "/run/user/1000/disk-governor/STOP",
    false,
    tel_test_meminfo_fixture(64L),
    Available(tel_test_psi_fixture(10, 0)),
    Available(tel_test_mount_fixture(16L * GIB, 2L * GIB, 14L * GIB)),
    tel_test_gpu_all_unavailable(),
  )
  assert_eq(t.severity, Healthy)
  let text = format_telemetry_text(t)
  let json = format_telemetry_json(t)
  assert_true(text.contains("gpu.aggregate_memory.status: unavailable"))
  assert_true(text.contains("gpu.processes.status: unavailable"))
  assert_true(text.contains("gpu.temperature.status: unavailable"))
  assert_false(text.contains("gpu.processes.observed_used_bytes:"))
  assert_false(text.contains("gpu.temperature_c:"))
  assert_true(json.contains("\"processes\":{\"status\":\"unavailable\""))
  assert_false(json.contains("\"observed_used_bytes\""))

  // Admission uses kernel telemetry and excludes unavailable GPU values from arithmetic
  let policy = default_admission_policy()
  let dec = evaluate_admission(
    t,
    policy,
    [],
    WorktreeGrowth(requested_bytes=2L * GIB, requested_inodes=100L),
    205_000L,
  )
  assert_true(dec.admitted)
  assert_eq(dec.gpu_incremental_reserve_bytes, 0L)
  assert_eq(dec.effective_reserve_bytes, MEM_AVAILABLE_CRIT_BYTES)
  assert_eq(dec.next_used_bytes, 4L * GIB)
}

///|
test "adm_pressure_thresholds_and_incremental_gpu_no_double_subtraction" {
  let policy = default_admission_policy()
  let gpu_job : GpuJobReservation = {
    job_id: "train-70b",
    high_memory: true,
    incremental_budget: KnownIncrementalBytes(8L * GIB),
    // Already reflected in kernel MemAvailable; MUST NOT be subtracted a second time!
    current_allocated_bytes: 40L * GIB,
  }

  // 1. Below critical MemAvailable floor (< 16 GiB) with declared GPU job -> rejected
  let low_mem = build_host_telemetry(
    100_000L,
    1_796_000_000_000L,
    30_000L,
    "/mnt/ai-scratch",
    "/run/user/1000/disk-governor/STOP",
    false,
    { ..tel_test_meminfo_fixture(16L), mem_available_bytes: 16L * GIB - 1L },
    Available(tel_test_psi_fixture(10, 0)),
    Available(tel_test_mount_fixture(16L * GIB, 1L * GIB, 15L * GIB)),
    tel_test_gpu_healthy(),
  )
  let d_mem = evaluate_admission(
    low_mem,
    policy,
    [gpu_job],
    WorktreeGrowth(requested_bytes=1L * GIB, requested_inodes=10L),
    101_000L,
  )
  assert_false(d_mem.admitted)
  assert_eq(d_mem.limiting_observation, "mem_available_critical")

  // 2. Above critical PSI some avg10 (> 15.00%) with declared GPU job -> rejected
  let high_psi_some = build_host_telemetry(
    100_000L,
    1_796_000_000_000L,
    30_000L,
    "/mnt/ai-scratch",
    "/run/user/1000/disk-governor/STOP",
    false,
    tel_test_meminfo_fixture(48L),
    Available(tel_test_psi_fixture(1501, 0)),
    Available(tel_test_mount_fixture(16L * GIB, 1L * GIB, 15L * GIB)),
    tel_test_gpu_healthy(),
  )
  let d_psi_some = evaluate_admission(
    high_psi_some,
    policy,
    [gpu_job],
    WorktreeGrowth(requested_bytes=1L * GIB, requested_inodes=10L),
    101_000L,
  )
  assert_false(d_psi_some.admitted)
  assert_eq(d_psi_some.limiting_observation, "psi_some_avg10_critical")

  // 3. Above critical PSI full avg10 (> 10.00%) -> rejected
  let high_psi_full = build_host_telemetry(
    100_000L,
    1_796_000_000_000L,
    30_000L,
    "/mnt/ai-scratch",
    "/run/user/1000/disk-governor/STOP",
    false,
    tel_test_meminfo_fixture(48L),
    Available(tel_test_psi_fixture(50, 1001)),
    Available(tel_test_mount_fixture(16L * GIB, 1L * GIB, 15L * GIB)),
    tel_test_gpu_healthy(),
  )
  let d_psi_full = evaluate_admission(
    high_psi_full,
    policy,
    [gpu_job],
    WorktreeGrowth(requested_bytes=1L * GIB, requested_inodes=10L),
    101_000L,
  )
  assert_false(d_psi_full.admitted)
  assert_eq(d_psi_full.limiting_observation, "psi_full_avg10_critical")

  // 4. Critical GPU temperature (>= 92 C) -> rejected
  let hot_gpu = build_host_telemetry(
    100_000L,
    1_796_000_000_000L,
    30_000L,
    "/mnt/ai-scratch",
    "/run/user/1000/disk-governor/STOP",
    false,
    tel_test_meminfo_fixture(48L),
    Available(tel_test_psi_fixture(10, 0)),
    Available(tel_test_mount_fixture(16L * GIB, 1L * GIB, 15L * GIB)),
    { ..tel_test_gpu_healthy(), temperature_c: Available(92) },
  )
  let d_temp = evaluate_admission(
    hot_gpu,
    policy,
    [],
    WorktreeGrowth(requested_bytes=1L * GIB, requested_inodes=10L),
    101_000L,
  )
  assert_false(d_temp.admitted)
  assert_eq(d_temp.limiting_observation, "gpu_temp_critical")

  // 5. Incremental GPU reservation: MemAvailable=26 GiB, cpu_headroom=16 GiB,
  //    gpu incremental=8 GiB => reserve=24 GiB, headroom=2 GiB.
  //    current_allocated_bytes=40 GiB MUST NOT be subtracted again!
  let tight_mem = build_host_telemetry(
    100_000L,
    1_796_000_000_000L,
    30_000L,
    "/mnt/ai-scratch",
    "/run/user/1000/disk-governor/STOP",
    false,
    tel_test_meminfo_fixture(26L),
    Available(tel_test_psi_fixture(10, 0)),
    Available(tel_test_mount_fixture(16L * GIB, 1L * GIB, 15L * GIB)),
    tel_test_gpu_healthy(),
  )
  let d_ok = evaluate_admission(
    tight_mem,
    policy,
    [gpu_job],
    WorktreeGrowth(requested_bytes=2L * GIB, requested_inodes=10L),
    101_000L,
  )
  assert_true(d_ok.admitted)
  assert_eq(d_ok.gpu_incremental_reserve_bytes, 8L * GIB)
  assert_eq(d_ok.effective_reserve_bytes, 24L * GIB)
  assert_eq(d_ok.available_after_reserve_bytes, 2L * GIB)
  assert_eq(d_ok.next_used_bytes, 3L * GIB)

  let d_over = evaluate_admission(
    tight_mem,
    policy,
    [gpu_job],
    WorktreeGrowth(requested_bytes=2L * GIB + 1L, requested_inodes=10L),
    101_000L,
  )
  assert_false(d_over.admitted)
  assert_eq(d_over.limiting_observation, "gpu_and_cpu_headroom_exceeded")
  assert_eq(d_over.next_used_bytes, 1L * GIB)
}

///|
test "adm_stale_telemetry_and_unregistered_gpu_demand" {
  let t = tel_test_healthy_telemetry()
  let policy = default_admission_policy()
  let wt_req = WorktreeGrowth(requested_bytes=1L * GIB, requested_inodes=50L)
  let ctx_req = ContextIndexGrowth(
    requested_bytes=8L * MIB,
    requested_inodes=10L,
    current_context_used_bytes=16L * MIB,
    current_workspace_used_bytes=8L * MIB,
  )

  // Exact max age boundary (30_000ms) is still fresh
  assert_true(evaluate_admission(t, policy, [], wt_req, 130_000L).admitted)
  assert_true(evaluate_admission(t, policy, [], ctx_req, 130_000L).admitted)

  // 1 ms past max_age_ms -> stale_telemetry
  let d_stale_wt = evaluate_admission(t, policy, [], wt_req, 130_001L)
  assert_false(d_stale_wt.admitted)
  assert_eq(d_stale_wt.limiting_observation, "stale_telemetry")

  let d_stale_ctx = evaluate_admission(t, policy, [], ctx_req, 130_001L)
  assert_false(d_stale_ctx.admitted)
  assert_eq(d_stale_ctx.limiting_observation, "stale_telemetry")

  // Clock skew (now < sample_boottime_ms) -> denied
  let d_skew = evaluate_admission(t, policy, [], wt_req, 99_999L)
  assert_false(d_skew.admitted)
  assert_eq(d_skew.limiting_observation, "telemetry_clock_skew")

  // Unknown GPU budget during declared high-memory GPU job -> denied
  let unknown_gpu_job : GpuJobReservation = {
    job_id: "unregistered-llm",
    high_memory: true,
    incremental_budget: UnknownBudget("model weight size not declared"),
    current_allocated_bytes: 0L,
  }
  let d_unk_wt = evaluate_admission(t, policy, [unknown_gpu_job], wt_req, 105_000L)
  assert_false(d_unk_wt.admitted)
  assert_eq(d_unk_wt.limiting_observation, "unknown_gpu_budget")

  let d_unk_ctx = evaluate_admission(t, policy, [unknown_gpu_job], ctx_req, 105_000L)
  assert_false(d_unk_ctx.admitted)
  assert_eq(d_unk_ctx.limiting_observation, "unknown_gpu_budget")
}

///|
test "adm_stage_copy_ceiling_and_distinct_context_cutover" {
  // Verify exact 80% free ceiling across all 5 residue classes mod 5
  assert_eq(stage_copy_ceiling_bytes(1000L), 800L)
  assert_false(is_stage_copy_over_ceiling(1000L, 800L))
  assert_true(is_stage_copy_over_ceiling(1000L, 801L))

  assert_eq(stage_copy_ceiling_bytes(1001L), 800L)
  assert_false(is_stage_copy_over_ceiling(1001L, 800L))
  assert_true(is_stage_copy_over_ceiling(1001L, 801L))

  assert_eq(stage_copy_ceiling_bytes(1002L), 801L)
  assert_false(is_stage_copy_over_ceiling(1002L, 801L))
  assert_true(is_stage_copy_over_ceiling(1002L, 802L))

  assert_eq(stage_copy_ceiling_bytes(1003L), 802L)
  assert_false(is_stage_copy_over_ceiling(1003L, 802L))
  assert_true(is_stage_copy_over_ceiling(1003L, 803L))

  assert_eq(stage_copy_ceiling_bytes(1004L), 803L)
  assert_false(is_stage_copy_over_ceiling(1004L, 803L))
  assert_true(is_stage_copy_over_ceiling(1004L, 804L))

  // StageCopy uses 80% of *currently free* bytes: total=16 GiB, used=6 GiB, free=10 GiB
  // 80% of free = 8 GiB (post-growth 14 GiB = 87.5% of total, still allowed for StageCopy!).
  let policy = default_admission_policy()
  let stage_tel = build_host_telemetry(
    100_000L,
    1_796_000_000_000L,
    30_000L,
    "/mnt/ai-scratch",
    "/run/user/1000/disk-governor/STOP",
    false,
    tel_test_meminfo_fixture(64L),
    Available(tel_test_psi_fixture(10, 0)),
    Available(tel_test_mount_fixture(16L * GIB, 6L * GIB, 10L * GIB)),
    tel_test_gpu_healthy(),
  )
  let d_stage_ok = evaluate_admission(
    stage_tel,
    policy,
    [],
    StageCopy(requested_bytes=8L * GIB, requested_inodes=100L),
    101_000L,
  )
  assert_true(d_stage_ok.admitted)
  assert_eq(d_stage_ok.next_used_bytes, 14L * GIB)

  let d_stage_over = evaluate_admission(
    stage_tel,
    policy,
    [],
    StageCopy(requested_bytes=8L * GIB + 1L, requested_inodes=100L),
    101_000L,
  )
  assert_false(d_stage_over.admitted)
  assert_eq(d_stage_over.limiting_observation, "stage_copy_ceiling")
  assert_eq(d_stage_over.next_used_bytes, 6L * GIB)

  // ContextIndexGrowth uses 80% of *total* block/inode capacity (distinct denominator!):
  // total=16 GiB, used=12 GiB (75% of total), free=4 GiB.
  // Adding 1 GiB (only 25% of free!) pushes total to 13 GiB = 81.25% >= 80% -> cutover!
  let ctx_cutover_tel = build_host_telemetry(
    100_000L,
    1_796_000_000_000L,
    30_000L,
    "/mnt/ai-scratch",
    "/run/user/1000/disk-governor/STOP",
    false,
    tel_test_meminfo_fixture(64L),
    Available(tel_test_psi_fixture(10, 0)),
    Available(tel_test_mount_fixture(16L * GIB, 12L * GIB, 4L * GIB)),
    tel_test_gpu_healthy(),
  )
  let d_ctx_cut = evaluate_admission(
    ctx_cutover_tel,
    policy,
    [],
    ContextIndexGrowth(
      requested_bytes=1L * GIB,
      requested_inodes=10L,
      current_context_used_bytes=0L,
      current_workspace_used_bytes=0L,
    ),
    101_000L,
  )
  assert_false(d_ctx_cut.admitted)
  assert_eq(d_ctx_cut.limiting_observation, "scratch_bytes_cutover")

  // Inode cutover at 80% of total inodes for ContextIndexGrowth
  let ctx_inode_tel = build_host_telemetry(
    100_000L,
    1_796_000_000_000L,
    30_000L,
    "/mnt/ai-scratch",
    "/run/user/1000/disk-governor/STOP",
    false,
    tel_test_meminfo_fixture(64L),
    Available(tel_test_psi_fixture(10, 0)),
    Available(
      tel_test_mount_fixture(
        16L * GIB,
        1L * GIB,
        15L * GIB,
        total_inodes=1000L,
        used_inodes=800L,
      ),
    ),
    tel_test_gpu_healthy(),
  )
  let d_inode_cut = evaluate_admission(
    ctx_inode_tel,
    policy,
    [],
    ContextIndexGrowth(
      requested_bytes=1L * MIB,
      requested_inodes=1L,
      current_context_used_bytes=0L,
      current_workspace_used_bytes=0L,
    ),
    101_000L,
  )
  assert_false(d_inode_cut.admitted)
  assert_eq(d_inode_cut.limiting_observation, "scratch_inodes_cutover")

  // Workspace 64 MiB cap and derived context RAM cap
  let t = tel_test_healthy_telemetry()
  assert_eq(derived_context_ram_cap_bytes(128L * GIB, 16L * GIB), 512L * MIB)
  assert_eq(derived_context_ram_cap_bytes(32L * GIB, 16L * GIB), 256L * MIB)
  let d_ws_cap = evaluate_admission(
    t,
    policy,
    [],
    ContextIndexGrowth(
      requested_bytes=32L * MIB + 1L,
      requested_inodes=5L,
      current_context_used_bytes=32L * MIB,
      current_workspace_used_bytes=32L * MIB,
    ),
    101_000L,
  )
  assert_false(d_ws_cap.admitted)
  assert_eq(d_ws_cap.limiting_observation, "workspace_ram_cap_exceeded")
}

///|
test "adm_disk_governor_stop_non_tmpfs_and_generic_growth" {
  let policy = default_admission_policy()

  // Disk governor STOP denies immediately
  let stop_tel = build_host_telemetry(
    100_000L,
    1_796_000_000_000L,
    30_000L,
    "/mnt/ai-scratch",
    "/run/user/1000/disk-governor/STOP",
    true,
    tel_test_meminfo_fixture(72L),
    Available(tel_test_psi_fixture(0, 0)),
    Available(tel_test_mount_fixture(16L * GIB, 1L * GIB, 15L * GIB)),
    tel_test_gpu_healthy(),
  )
  let d_stop = evaluate_admission(
    stop_tel,
    policy,
    [],
    StageCopy(requested_bytes=1L * MIB, requested_inodes=1L),
    101_000L,
  )
  assert_false(d_stop.admitted)
  assert_eq(d_stop.limiting_observation, "disk_governor_stop")
  assert_true(d_stop.to_result() is Err(_))

  // Non-tmpfs mount denied when require_tmpfs is true
  let non_tmpfs_tel = build_host_telemetry(
    100_000L,
    1_796_000_000_000L,
    30_000L,
    "/var/tmp",
    "/run/user/1000/disk-governor/STOP",
    false,
    tel_test_meminfo_fixture(72L),
    Available(tel_test_psi_fixture(0, 0)),
    Available(tel_test_mount_fixture(16L * GIB, 1L * GIB, 15L * GIB, is_tmpfs=false)),
    tel_test_gpu_healthy(),
  )
  let d_nt = evaluate_admission(
    non_tmpfs_tel,
    policy,
    [],
    WorktreeGrowth(requested_bytes=1L * MIB, requested_inodes=1L),
    101_000L,
  )
  assert_false(d_nt.admitted)
  assert_eq(d_nt.limiting_observation, "scratch_not_tmpfs")

  // GenericGrowth admitted and rejected against custom quota
  let t = tel_test_healthy_telemetry()
  let d_gen_ok = evaluate_admission(
    t,
    policy,
    [],
    GenericGrowth(
      requested_bytes=10L * MIB,
      requested_inodes=0L,
      quota_bytes=64L * MIB,
      used_bytes=54L * MIB,
    ),
    101_000L,
  )
  assert_true(d_gen_ok.admitted)
  assert_eq(d_gen_ok.to_result(), Ok(64L * MIB))
  assert_true(format_admission_decision_json(d_gen_ok).contains("\"admitted\":true"))

  let d_gen_over = evaluate_admission(
    t,
    policy,
    [],
    GenericGrowth(
      requested_bytes=10L * MIB + 1L,
      requested_inodes=0L,
      quota_bytes=64L * MIB,
      used_bytes=54L * MIB,
    ),
    101_000L,
  )
  assert_false(d_gen_over.admitted)
  assert_eq(d_gen_over.limiting_observation, "quota_exceeded")
  assert_eq(d_gen_over.next_used_bytes, 54L * MIB)
}

///|
test "tel_live_host_proc_meminfo_and_collector" {
  // Direct live /proc/meminfo read & parse
  let raw_meminfo = read_file_text("/proc/meminfo").unwrap()
  let live_mem = parse_proc_meminfo(raw_meminfo).unwrap()
  assert_true(live_mem.mem_total_bytes > 0L)
  assert_true(live_mem.mem_available_bytes > 0L)
  assert_true(live_mem.mem_available_bytes <= live_mem.mem_total_bytes)

  // Live collector against /tmp with non-existent STOP file
  let snap = collect_host_telemetry(
    "/tmp",
    "/nonexistent/dreamscape-disk-governor-stop-test",
    30_000L,
    probe_gpu=false,
  ).unwrap()
  assert_true(snap.sample_boottime_ms > 0L)
  assert_true(snap.sample_realtime_ms > 0L)
  assert_false(snap.disk_governor_stop)
  assert_true(snap.meminfo.mem_total_bytes > 0L)
  match snap.scratch {
    Available(ms) => assert_true(ms.total_bytes > 0L)
    Unavailable(r) => abort("expected /tmp mount stat to succeed: " + r)
  }
  match snap.gpu.processes {
    Unavailable(_) => ()
    Available(_) => abort("expected gpu.processes Unavailable when probe_gpu=false")
  }
  let text = format_telemetry_text(snap)
  let json = format_telemetry_json(snap)
  assert_true(text.contains(snap.meminfo.mem_total_bytes.to_string()))
  assert_true(json.contains(snap.meminfo.mem_total_bytes.to_string()))

  // Existing STOP path triggers disk_governor_stop == true
  let snap_stop = collect_host_telemetry(
    "/tmp",
    "/proc/meminfo",
    30_000L,
    probe_gpu=false,
  ).unwrap()
  assert_true(snap_stop.disk_governor_stop)
  assert_eq(snap_stop.severity, Critical)

  // Live GPU probe succeeds without panicking (reports Available or Unavailable cleanly)
  let snap_gpu = collect_host_telemetry(
    "/tmp",
    "/nonexistent/dreamscape-disk-governor-stop-test",
    30_000L,
    probe_gpu=true,
  ).unwrap()
  assert_true(snap_gpu.meminfo.mem_total_bytes > 0L)
  let gpu_json = format_telemetry_json(snap_gpu)
  assert_true(gpu_json.contains("\"gpu\":{\"aggregate_memory\":{\"status\":"))
}

///|
test "adm_multi_gpu_jobs_overflow_psi_unavailable_and_inode_guards" {
  let policy = default_admission_policy()
  let t = tel_test_healthy_telemetry()

  // Multiple GPU jobs sum incremental demand only (ignoring current_allocated_bytes)
  let jobs : Array[GpuJobReservation] = [
    {
      job_id: "job-a",
      high_memory: true,
      incremental_budget: KnownIncrementalBytes(10L * GIB),
      current_allocated_bytes: 30L * GIB,
    },
    {
      job_id: "job-b",
      high_memory: false,
      incremental_budget: KnownIncrementalBytes(6L * GIB),
      current_allocated_bytes: 12L * GIB,
    },
  ]
  let d_multi = evaluate_admission(
    t,
    policy,
    jobs,
    WorktreeGrowth(requested_bytes=1L * GIB, requested_inodes=10L),
    101_000L,
  )
  assert_true(d_multi.admitted)
  assert_eq(d_multi.gpu_incremental_reserve_bytes, 16L * GIB)
  assert_eq(d_multi.effective_reserve_bytes, 32L * GIB)

  // Overflowing GPU incremental reservations fail closed
  let overflow_jobs : Array[GpuJobReservation] = [
    {
      job_id: "huge-1",
      high_memory: true,
      incremental_budget: KnownIncrementalBytes(9_000_000_000_000_000_000L),
      current_allocated_bytes: 0L,
    },
    {
      job_id: "huge-2",
      high_memory: true,
      incremental_budget: KnownIncrementalBytes(9_000_000_000_000_000_000L),
      current_allocated_bytes: 0L,
    },
  ]
  let d_ovf = evaluate_admission(
    t,
    policy,
    overflow_jobs,
    WorktreeGrowth(requested_bytes=1L * MIB, requested_inodes=1L),
    101_000L,
  )
  assert_false(d_ovf.admitted)
  assert_eq(d_ovf.limiting_observation, "gpu_reserve_overflow")

  // Unavailable PSI fails closed when policy.require_psi is true, passes when false
  let no_psi = build_host_telemetry(
    100_000L,
    1_796_000_000_000L,
    30_000L,
    "/mnt/ai-scratch",
    "/run/user/1000/disk-governor/STOP",
    false,
    tel_test_meminfo_fixture(64L),
    Unavailable("CONFIG_PSI disabled"),
    Available(tel_test_mount_fixture(16L * GIB, 1L * GIB, 15L * GIB)),
    tel_test_gpu_all_unavailable(),
  )
  let d_no_psi = evaluate_admission(
    no_psi,
    policy,
    [],
    WorktreeGrowth(requested_bytes=1L * GIB, requested_inodes=10L),
    101_000L,
  )
  assert_false(d_no_psi.admitted)
  assert_eq(d_no_psi.limiting_observation, "psi_unavailable")
  assert_true(
    evaluate_admission(
      no_psi,
      { ..policy, require_psi: false },
      [],
      WorktreeGrowth(requested_bytes=1L * GIB, requested_inodes=10L),
      101_000L,
    ).admitted,
  )

  // WorktreeGrowth rejected when projected scratch bytes reach >= 90% critical threshold
  let near_full = build_host_telemetry(
    100_000L,
    1_796_000_000_000L,
    30_000L,
    "/mnt/ai-scratch",
    "/run/user/1000/disk-governor/STOP",
    false,
    tel_test_meminfo_fixture(64L),
    Available(tel_test_psi_fixture(10, 0)),
    Available(tel_test_mount_fixture(10L * GIB, 8L * GIB, 2L * GIB)),
    tel_test_gpu_healthy(),
  )
  let d_crit_bytes = evaluate_admission(
    near_full,
    policy,
    [],
    WorktreeGrowth(requested_bytes=1L * GIB, requested_inodes=1L),
    101_000L,
  )
  assert_false(d_crit_bytes.admitted)
  assert_eq(d_crit_bytes.limiting_observation, "scratch_bytes_critical")

  // Projected scratch inodes reaching >= 90% critical threshold rejected
  let near_inode = build_host_telemetry(
    100_000L,
    1_796_000_000_000L,
    30_000L,
    "/mnt/ai-scratch",
    "/run/user/1000/disk-governor/STOP",
    false,
    tel_test_meminfo_fixture(64L),
    Available(tel_test_psi_fixture(10, 0)),
    Available(
      tel_test_mount_fixture(
        16L * GIB,
        1L * GIB,
        15L * GIB,
        total_inodes=1000L,
        used_inodes=850L,
      ),
    ),
    tel_test_gpu_healthy(),
  )
  let d_crit_inodes = evaluate_admission(
    near_inode,
    policy,
    [],
    WorktreeGrowth(requested_bytes=1L * MIB, requested_inodes=50L),
    101_000L,
  )
  assert_false(d_crit_inodes.admitted)
  assert_eq(d_crit_inodes.limiting_observation, "scratch_inodes_critical")

  // ContextIndexGrowth total derived context RAM cap (512 MiB on 128 GiB / 16 GiB host)
  let d_ctx_cap = evaluate_admission(
    t,
    policy,
    [],
    ContextIndexGrowth(
      requested_bytes=16L * MIB,
      requested_inodes=5L,
      current_context_used_bytes=500L * MIB,
      current_workspace_used_bytes=0L,
    ),
    101_000L,
  )
  assert_false(d_ctx_cap.admitted)
  assert_eq(d_ctx_cap.limiting_observation, "context_ram_cap_exceeded")

  // JSON escaping for tricky GPU process names with quotes and backslashes
  let tricky = build_host_telemetry(
    100_000L,
    1_796_000_000_000L,
    30_000L,
    "/mnt/ai-scratch",
    "/run/user/1000/disk-governor/STOP",
    false,
    tel_test_meminfo_fixture(64L),
    Available(tel_test_psi_fixture(0, 0)),
    Available(tel_test_mount_fixture(16L * GIB, 1L * GIB, 15L * GIB)),
    {
      aggregate_memory: Unavailable("n/a"),
      processes: Available([
        { pid: 99, process_name: "app \"quoted\" \\path", used_memory_bytes: 16L * MIB },
      ]),
      temperature_c: Unavailable("n/a"),
    },
  )
  let j = format_telemetry_json(tricky)
  assert_true(j.contains("\"process_name\":\"app \\\"quoted\\\" \\\\path\""))
}
