///|
/// Memory and Disk Admission (`SRC-002`) for Dreamscape (`hoskinson/agentic_ramdisk`).
/// Enforces disk-governor STOP, telemetry freshness, incremental GPU budgets (without
/// double-subtracting current allocations reflected in MemAvailable), MemAvailable/PSI/temp
/// fences, stage copy 80% free ceiling, context index 80% total cutover, and delegates
/// final numeric bounds to the formally proved `@proofs.admit_memory_growth` and
/// `@proofs.scratch_cutover` kernels.

// ============================================================================
// Admission Domain Types
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum GpuBudget {
  /// Incremental bytes still to be allocated beyond current allocations already
  /// reflected in kernel `MemAvailable`.
  KnownIncrementalBytes(Int64)
  /// Budget is unknown or not yet registered.
  UnknownBudget(String)
}

///|
#derive(Eq, Debug)
pub(all) struct GpuJobReservation {
  job_id : String
  high_memory : Bool
  incremental_budget : GpuBudget
  /// Informational current GPU allocation already reflected in `MemAvailable`.
  /// NEVER subtracted a second time in admission arithmetic.
  current_allocated_bytes : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct AdmissionPolicy {
  cpu_headroom_bytes : Int64
  min_mem_available_bytes : Int64
  max_psi_some_avg10_hundredths : Int
  max_psi_full_avg10_hundredths : Int
  max_gpu_temp_c : Int
  max_sample_age_ms : Int64
  require_tmpfs : Bool
  require_psi : Bool
  /// Optional explicit total context RAM cap; 0 derives `min(512 MiB, MemTotal/128, mount_total/32)`.
  context_ram_cap_bytes : Int64
  workspace_ram_cap_bytes : Int64
}

///|
#derive(Eq, Debug)
pub(all) enum AdmissionRequest {
  WorktreeGrowth(requested_bytes~ : Int64, requested_inodes~ : Int64)
  ContextIndexGrowth(
    requested_bytes~ : Int64,
    requested_inodes~ : Int64,
    current_context_used_bytes~ : Int64,
    current_workspace_used_bytes~ : Int64,
  )
  StageCopy(requested_bytes~ : Int64, requested_inodes~ : Int64)
  GenericGrowth(
    requested_bytes~ : Int64,
    requested_inodes~ : Int64,
    quota_bytes~ : Int64,
    used_bytes~ : Int64,
  )
}

///|
#derive(Eq, Debug)
pub(all) struct AdmissionDecision {
  admitted : Bool
  limiting_observation : String
  reason : String
  next_used_bytes : Int64
  effective_reserve_bytes : Int64
  effective_quota_bytes : Int64
  gpu_incremental_reserve_bytes : Int64
  available_after_reserve_bytes : Int64
}

// ============================================================================
// Private Helpers (`tel_` prefix to avoid cross-file collisions)
// ============================================================================

///|
fn tel_adm_min_i64(a : Int64, b : Int64) -> Int64 {
  if a < b { a } else { b }
}

///|
fn tel_adm_max_i64(a : Int64, b : Int64) -> Int64 {
  if a > b { a } else { b }
}

///|
fn tel_adm_sat_add_i64(a : Int64, b : Int64) -> Int64 {
  match tel_checked_add_i64(a, b) {
    Some(s) => s
    None => TEL_INT64_MAX
  }
}

///|
fn tel_adm_deny(
  limiting : String,
  reason : String,
  preserved_used : Int64,
  effective_reserve : Int64,
  effective_quota : Int64,
  gpu_reserve : Int64,
  avail_after_reserve : Int64,
) -> AdmissionDecision {
  {
    admitted: false,
    limiting_observation: limiting,
    reason,
    next_used_bytes: preserved_used,
    effective_reserve_bytes: effective_reserve,
    effective_quota_bytes: effective_quota,
    gpu_incremental_reserve_bytes: gpu_reserve,
    available_after_reserve_bytes: avail_after_reserve,
  }
}

///|
fn tel_adm_admit(
  next_used : Int64,
  effective_reserve : Int64,
  effective_quota : Int64,
  gpu_reserve : Int64,
  avail_after_reserve : Int64,
) -> AdmissionDecision {
  {
    admitted: true,
    limiting_observation: "none",
    reason: "admitted",
    next_used_bytes: next_used,
    effective_reserve_bytes: effective_reserve,
    effective_quota_bytes: effective_quota,
    gpu_incremental_reserve_bytes: gpu_reserve,
    available_after_reserve_bytes: avail_after_reserve,
  }
}

///|
fn tel_adm_headroom_limiting_label(gpu_reserve : Int64) -> String {
  if gpu_reserve > 0L {
    "gpu_and_cpu_headroom_exceeded"
  } else {
    "cpu_headroom_exceeded"
  }
}

// ============================================================================
// Policy Defaults & Capacity Bound Helpers
// ============================================================================

///|
pub fn default_admission_policy() -> AdmissionPolicy {
  {
    cpu_headroom_bytes: MEM_AVAILABLE_CRIT_BYTES,
    min_mem_available_bytes: MEM_AVAILABLE_CRIT_BYTES,
    max_psi_some_avg10_hundredths: PSI_SOME_AVG10_CRIT_HUNDREDTHS,
    max_psi_full_avg10_hundredths: PSI_FULL_AVG10_CRIT_HUNDREDTHS,
    max_gpu_temp_c: GPU_TEMP_CRIT_C,
    max_sample_age_ms: DEFAULT_TELEMETRY_MAX_AGE_MS,
    require_tmpfs: true,
    require_psi: true,
    context_ram_cap_bytes: 0L,
    workspace_ram_cap_bytes: DEFAULT_WORKSPACE_RAM_CAP_BYTES,
  }
}

///|
/// Exact overflow-free 80% ceiling of currently free scratch bytes (`floor(4 * free_bytes / 5)`).
pub fn stage_copy_ceiling_bytes(free_bytes : Int64) -> Int64 {
  if free_bytes <= 0L {
    return 0L
  }
  (free_bytes / 5L) * 4L + ((free_bytes % 5L) * 4L) / 5L
}

///|
/// Check whether a stage copy request strictly exceeds 80% of *currently free* scratch bytes
/// (`5 * requested_bytes > 4 * free_bytes`), delegated directly to `@proofs.scratch_cutover`.
pub fn is_stage_copy_over_ceiling(free_bytes : Int64, requested_bytes : Int64) -> Bool {
  if free_bytes <= 0L || requested_bytes < 0L {
    return true
  }
  if requested_bytes == 0L {
    return false
  }
  if free_bytes % 5L == 0L {
    // At exact multiples of 5, 80% is an integer `4k`. Strictly > 80% iff `req - 1 >= 4k`.
    @proofs.scratch_cutover(free_bytes, requested_bytes - 1L)
  } else {
    // When `free % 5 != 0`, `free - floor(free / 5) == floor(4*free/5) + 1`, so `>=` equals `> 80%`.
    @proofs.scratch_cutover(free_bytes, requested_bytes)
  }
}

///|
/// Spec-derived context RAM cap: `min(512 MiB, MemTotal / 128, mount_total / 32)`.
pub fn derived_context_ram_cap_bytes(
  mem_total_bytes : Int64,
  mount_total_bytes : Int64,
) -> Int64 {
  if mem_total_bytes <= 0L || mount_total_bytes <= 0L {
    return 0L
  }
  tel_adm_min_i64(
    DEFAULT_CONTEXT_RAM_CAP_BYTES,
    tel_adm_min_i64(mem_total_bytes / 128L, mount_total_bytes / 32L),
  )
}

// ============================================================================
// Core Admission Evaluator (`SRC-002`)
// ============================================================================

///|
/// Evaluate scratch/memory admission for a requested growth operation against fresh host
/// telemetry, disk-governor state, incremental GPU reservations, policy fences, and the
/// formally verified `@proofs.admit_memory_growth` and `@proofs.scratch_cutover` kernels.
pub fn evaluate_admission(
  telemetry : HostTelemetry,
  policy : AdmissionPolicy,
  gpu_jobs : Array[GpuJobReservation],
  request : AdmissionRequest,
  now_boottime_ms : Int64,
) -> AdmissionDecision {
  // 1. Validate policy and request domain bounds first.
  if policy.cpu_headroom_bytes < 0L ||
    policy.min_mem_available_bytes < 0L ||
    policy.max_sample_age_ms <= 0L ||
    policy.context_ram_cap_bytes < 0L ||
    policy.workspace_ram_cap_bytes <= 0L ||
    policy.max_psi_some_avg10_hundredths < 0 ||
    policy.max_psi_full_avg10_hundredths < 0 {
    return tel_adm_deny(
      "invalid_policy",
      "admission policy contains invalid negative or non-positive bounds",
      0L,
      0L,
      0L,
      0L,
      0L,
    )
  }

  let (req_bytes, req_inodes, preserved_used_fallback) = match request {
    WorktreeGrowth(requested_bytes~, requested_inodes~) =>
      (requested_bytes, requested_inodes, 0L)
    ContextIndexGrowth(
      requested_bytes~,
      requested_inodes~,
      current_context_used_bytes~,
      current_workspace_used_bytes~,
    ) => {
      if current_context_used_bytes < 0L || current_workspace_used_bytes < 0L {
        return tel_adm_deny(
          "invalid_request",
          "context index usage counts must be non-negative",
          0L,
          0L,
          0L,
          0L,
          0L,
        )
      }
      (requested_bytes, requested_inodes, current_context_used_bytes)
    }
    StageCopy(requested_bytes~, requested_inodes~) =>
      (requested_bytes, requested_inodes, 0L)
    GenericGrowth(requested_bytes~, requested_inodes~, quota_bytes~, used_bytes~) => {
      if quota_bytes < 0L || used_bytes < 0L || used_bytes > quota_bytes {
        return tel_adm_deny(
          "invalid_request",
          "generic growth requires 0 <= used_bytes <= quota_bytes",
          if used_bytes >= 0L { used_bytes } else { 0L },
          0L,
          if quota_bytes >= 0L { quota_bytes } else { 0L },
          0L,
          0L,
        )
      }
      (requested_bytes, requested_inodes, used_bytes)
    }
  }
  if req_bytes < 0L || req_inodes < 0L {
    return tel_adm_deny(
      "invalid_request",
      "requested bytes and inodes must be non-negative",
      preserved_used_fallback,
      0L,
      0L,
      0L,
      0L,
    )
  }

  // 2. Host disk-governor STOP check.
  if telemetry.disk_governor_stop {
    return tel_adm_deny(
      "disk_governor_stop",
      "host disk governor STOP flag is active at " + telemetry.disk_governor_stop_path,
      preserved_used_fallback,
      0L,
      0L,
      0L,
      0L,
    )
  }

  // 3. Telemetry freshness check (`now - sample_boottime_ms > max_age_ms`).
  if telemetry.sample_boottime_ms < 0L ||
    now_boottime_ms < 0L ||
    telemetry.max_sample_age_ms <= 0L {
    return tel_adm_deny(
      "invalid_telemetry_timestamp",
      "telemetry or current boottime timestamp is invalid",
      preserved_used_fallback,
      0L,
      0L,
      0L,
      0L,
    )
  }
  if now_boottime_ms < telemetry.sample_boottime_ms {
    return tel_adm_deny(
      "telemetry_clock_skew",
      "current boottime (\{now_boottime_ms}ms) precedes telemetry sample (\{telemetry.sample_boottime_ms}ms)",
      preserved_used_fallback,
      0L,
      0L,
      0L,
      0L,
    )
  }
  let max_age_ms = tel_adm_min_i64(telemetry.max_sample_age_ms, policy.max_sample_age_ms)
  let age_ms = now_boottime_ms - telemetry.sample_boottime_ms
  if age_ms > max_age_ms {
    return tel_adm_deny(
      "stale_telemetry",
      "telemetry sample age \{age_ms}ms exceeds maximum allowed \{max_age_ms}ms",
      preserved_used_fallback,
      0L,
      0L,
      0L,
      0L,
    )
  }

  // 4. Declared GPU jobs: reject unknown budgets on high-memory jobs, and sum ONLY
  //    incremental future demand (never double-subtracting current_allocated_bytes or
  //    observed GPU process memory already reflected in MemAvailable; never substituting
  //    unavailable GPU counters).
  let mut gpu_incremental_reserve = 0L
  for job in gpu_jobs {
    if job.current_allocated_bytes < 0L {
      return tel_adm_deny(
        "invalid_gpu_job",
        "GPU job '\{job.job_id}' has negative current_allocated_bytes",
        preserved_used_fallback,
        0L,
        0L,
        gpu_incremental_reserve,
        0L,
      )
    }
    match job.incremental_budget {
      UnknownBudget(why) =>
        if job.high_memory {
          return tel_adm_deny(
            "unknown_gpu_budget",
            "high-memory GPU job '\{job.job_id}' has unknown incremental budget: \{why}",
            preserved_used_fallback,
            0L,
            0L,
            gpu_incremental_reserve,
            0L,
          )
        }
      KnownIncrementalBytes(inc) => {
        if inc < 0L {
          return tel_adm_deny(
            "invalid_gpu_job",
            "GPU job '\{job.job_id}' has negative incremental budget",
            preserved_used_fallback,
            0L,
            0L,
            gpu_incremental_reserve,
            0L,
          )
        }
        gpu_incremental_reserve = match tel_checked_add_i64(gpu_incremental_reserve, inc) {
          Some(next) => next
          None =>
            return tel_adm_deny(
              "gpu_reserve_overflow",
              "total incremental GPU reservation exceeds Int64 range",
              preserved_used_fallback,
              0L,
              0L,
              gpu_incremental_reserve,
              0L,
            )
        }
      }
    }
  }

  // 5. Compute checked effective reserve = max(cpu_headroom, min_mem_available) + gpu_incremental_reserve.
  let base_reserve = tel_adm_max_i64(
    policy.cpu_headroom_bytes,
    policy.min_mem_available_bytes,
  )
  let effective_reserve = match tel_checked_add_i64(base_reserve, gpu_incremental_reserve) {
    Some(r) => r
    None =>
      return tel_adm_deny(
        "reserve_overflow",
        "combined CPU and incremental GPU reserve exceeds Int64 range",
        preserved_used_fallback,
        0L,
        0L,
        gpu_incremental_reserve,
        0L,
      )
  }

  // 6. Validate host MemInfo & critical MemAvailable floor.
  let avail = telemetry.meminfo.mem_available_bytes
  let mem_total = telemetry.meminfo.mem_total_bytes
  if mem_total <= 0L || avail < 0L {
    return tel_adm_deny(
      "invalid_meminfo",
      "host meminfo has non-positive MemTotal or negative MemAvailable",
      preserved_used_fallback,
      effective_reserve,
      0L,
      gpu_incremental_reserve,
      0L,
    )
  }
  let avail_after_reserve = if avail >= effective_reserve {
    avail - effective_reserve
  } else {
    0L
  }
  if avail < policy.min_mem_available_bytes {
    return tel_adm_deny(
      "mem_available_critical",
      "MemAvailable \{avail} B is below critical floor \{policy.min_mem_available_bytes} B",
      preserved_used_fallback,
      effective_reserve,
      0L,
      gpu_incremental_reserve,
      avail_after_reserve,
    )
  }

  // 7. Critical PSI memory pressure fences.
  match telemetry.psi {
    Unavailable(why) =>
      if policy.require_psi {
        return tel_adm_deny(
          "psi_unavailable",
          "memory PSI telemetry unavailable: \{why}",
          preserved_used_fallback,
          effective_reserve,
          0L,
          gpu_incremental_reserve,
          avail_after_reserve,
        )
      }
    Available(p) => {
      if p.some.avg10_hundredths > policy.max_psi_some_avg10_hundredths {
        return tel_adm_deny(
          "psi_some_avg10_critical",
          "PSI some avg10 \{format_hundredths_pct(p.some.avg10_hundredths)}% exceeds critical threshold \{format_hundredths_pct(policy.max_psi_some_avg10_hundredths)}%",
          preserved_used_fallback,
          effective_reserve,
          0L,
          gpu_incremental_reserve,
          avail_after_reserve,
        )
      }
      if p.full.avg10_hundredths > policy.max_psi_full_avg10_hundredths {
        return tel_adm_deny(
          "psi_full_avg10_critical",
          "PSI full avg10 \{format_hundredths_pct(p.full.avg10_hundredths)}% exceeds critical threshold \{format_hundredths_pct(policy.max_psi_full_avg10_hundredths)}%",
          preserved_used_fallback,
          effective_reserve,
          0L,
          gpu_incremental_reserve,
          avail_after_reserve,
        )
      }
    }
  }

  // 8. Critical observed GPU temperature fence (ONLY when available; never guess when unavailable).
  match telemetry.gpu.temperature_c {
    Unavailable(_) => ()
    Available(tc) =>
      if tc >= policy.max_gpu_temp_c {
        return tel_adm_deny(
          "gpu_temp_critical",
          "observed GPU temperature \{tc} C >= critical threshold \{policy.max_gpu_temp_c} C",
          preserved_used_fallback,
          effective_reserve,
          0L,
          gpu_incremental_reserve,
          avail_after_reserve,
        )
      }
  }

  // 9. Scratch mount validation & pre-existing critical capacity checks.
  let mount = match telemetry.scratch {
    Unavailable(why) =>
      return tel_adm_deny(
        "scratch_mount_unavailable",
        "scratch mount unavailable: \{why}",
        preserved_used_fallback,
        effective_reserve,
        0L,
        gpu_incremental_reserve,
        avail_after_reserve,
      )
    Available(ms) => ms
  }
  if policy.require_tmpfs && !mount.is_tmpfs {
    return tel_adm_deny(
      "scratch_not_tmpfs",
      "scratch mount at \{telemetry.mount_path} is not a verified tmpfs",
      preserved_used_fallback,
      effective_reserve,
      0L,
      gpu_incremental_reserve,
      avail_after_reserve,
    )
  }
  if mount.total_bytes <= 0L ||
    mount.used_bytes < 0L ||
    mount.free_bytes < 0L ||
    mount.used_bytes > mount.total_bytes ||
    mount.total_inodes < 0L ||
    mount.used_inodes < 0L ||
    mount.free_inodes < 0L {
    return tel_adm_deny(
      "scratch_mount_invalid",
      "scratch mount reported invalid byte or inode counters",
      preserved_used_fallback,
      effective_reserve,
      0L,
      gpu_incremental_reserve,
      avail_after_reserve,
    )
  }

  let mount_quota = tel_adm_min_i64(
    mount.total_bytes,
    tel_adm_sat_add_i64(mount.used_bytes, mount.free_bytes),
  )
  let preserved_used = match request {
    WorktreeGrowth(..) | StageCopy(..) => mount.used_bytes
    ContextIndexGrowth(current_context_used_bytes~, ..) => current_context_used_bytes
    GenericGrowth(used_bytes~, ..) => used_bytes
  }

  if ratio_ge_percent(mount.used_bytes, mount.total_bytes, SCRATCH_BYTES_CRIT_PCT) {
    return tel_adm_deny(
      "scratch_bytes_critical",
      "scratch byte occupancy is already at or above 90% critical threshold",
      preserved_used,
      effective_reserve,
      mount_quota,
      gpu_incremental_reserve,
      avail_after_reserve,
    )
  }
  if mount.total_inodes > 0L &&
    ratio_ge_percent(mount.used_inodes, mount.total_inodes, SCRATCH_INODES_CRIT_PCT) {
    return tel_adm_deny(
      "scratch_inodes_critical",
      "scratch inode occupancy is already at or above 90% critical threshold",
      preserved_used,
      effective_reserve,
      mount_quota,
      gpu_incremental_reserve,
      avail_after_reserve,
    )
  }
  if req_inodes > 0L && mount.total_inodes > 0L {
    if req_inodes > mount.free_inodes {
      return tel_adm_deny(
        "scratch_inodes_exhausted",
        "requested \{req_inodes} inodes exceeds free scratch inodes (\{mount.free_inodes})",
        preserved_used,
        effective_reserve,
        mount_quota,
        gpu_incremental_reserve,
        avail_after_reserve,
      )
    }
    match tel_checked_add_i64(mount.used_inodes, req_inodes) {
      None =>
        return tel_adm_deny(
          "scratch_inodes_overflow",
          "projected scratch inode count overflows Int64",
          preserved_used,
          effective_reserve,
          mount_quota,
          gpu_incremental_reserve,
          avail_after_reserve,
        )
      Some(post_inodes) =>
        if ratio_ge_percent(post_inodes, mount.total_inodes, SCRATCH_INODES_CRIT_PCT) {
          return tel_adm_deny(
            "scratch_inodes_critical",
            "projected scratch inode occupancy would reach or exceed 90% critical threshold",
            preserved_used,
            effective_reserve,
            mount_quota,
            gpu_incremental_reserve,
            avail_after_reserve,
          )
        }
    }
  }

  // 10. Request-specific denominator guards & direct `@proofs` kernel invocations.
  match request {
    StageCopy(requested_bytes~, ..) => {
      // SRC-002 Stage copy ceiling: strictly against *currently free* scratch bytes!
      let ceiling = stage_copy_ceiling_bytes(mount.free_bytes)
      if is_stage_copy_over_ceiling(mount.free_bytes, requested_bytes) {
        return tel_adm_deny(
          "stage_copy_ceiling",
          "stage request \{requested_bytes} B exceeds 80% ceiling (\{ceiling} B) of currently free scratch bytes (\{mount.free_bytes} B)",
          mount.used_bytes,
          effective_reserve,
          ceiling,
          gpu_incremental_reserve,
          avail_after_reserve,
        )
      }
      let (ok, next_mount_used) = @proofs.admit_memory_growth(
        avail,
        effective_reserve,
        mount_quota,
        mount.used_bytes,
        requested_bytes,
      )
      if !ok {
        let limiting = if effective_reserve > avail ||
          requested_bytes > avail - effective_reserve {
          tel_adm_headroom_limiting_label(gpu_incremental_reserve)
        } else {
          "scratch_capacity_exceeded"
        }
        return tel_adm_deny(
          limiting,
          "memory admission kernel rejected stage growth of \{requested_bytes} B",
          next_mount_used,
          effective_reserve,
          mount_quota,
          gpu_incremental_reserve,
          avail_after_reserve,
        )
      }
      tel_adm_admit(
        next_mount_used,
        effective_reserve,
        mount_quota,
        gpu_incremental_reserve,
        avail_after_reserve,
      )
    }

    ContextIndexGrowth(
      requested_bytes~,
      requested_inodes~,
      current_context_used_bytes~,
      current_workspace_used_bytes~,
    ) => {
      // Context index cuts over at 80% of *total* mount block or inode capacity
      // (distinct denominator from StageCopy's 80% of currently free bytes).
      if @proofs.scratch_cutover(mount.total_bytes, mount.used_bytes) {
        return tel_adm_deny(
          "scratch_bytes_cutover",
          "scratch bytes already at or above 80% total-capacity cutover",
          current_context_used_bytes,
          effective_reserve,
          mount.total_bytes,
          gpu_incremental_reserve,
          avail_after_reserve,
        )
      }
      match tel_checked_add_i64(mount.used_bytes, requested_bytes) {
        None =>
          return tel_adm_deny(
            "scratch_bytes_overflow",
            "projected scratch byte usage overflows Int64",
            current_context_used_bytes,
            effective_reserve,
            mount.total_bytes,
            gpu_incremental_reserve,
            avail_after_reserve,
          )
        Some(post_mount_bytes) =>
          if @proofs.scratch_cutover(mount.total_bytes, post_mount_bytes) {
            return tel_adm_deny(
              "scratch_bytes_cutover",
              "projected scratch bytes would reach or exceed 80% total-capacity cutover",
              current_context_used_bytes,
              effective_reserve,
              mount.total_bytes,
              gpu_incremental_reserve,
              avail_after_reserve,
            )
          }
      }
      if mount.total_inodes > 0L {
        if @proofs.scratch_cutover(mount.total_inodes, mount.used_inodes) {
          return tel_adm_deny(
            "scratch_inodes_cutover",
            "scratch inodes already at or above 80% total-capacity cutover",
            current_context_used_bytes,
            effective_reserve,
            mount.total_inodes,
            gpu_incremental_reserve,
            avail_after_reserve,
          )
        }
        match tel_checked_add_i64(mount.used_inodes, requested_inodes) {
          None =>
            return tel_adm_deny(
              "scratch_inodes_overflow",
              "projected scratch inode count overflows Int64",
              current_context_used_bytes,
              effective_reserve,
              mount.total_inodes,
              gpu_incremental_reserve,
              avail_after_reserve,
            )
          Some(post_inodes) =>
            if @proofs.scratch_cutover(mount.total_inodes, post_inodes) {
              return tel_adm_deny(
                "scratch_inodes_cutover",
                "projected scratch inodes would reach or exceed 80% total-capacity cutover",
                current_context_used_bytes,
                effective_reserve,
                mount.total_inodes,
                gpu_incremental_reserve,
                avail_after_reserve,
              )
            }
        }
      }

      let derived_cap = derived_context_ram_cap_bytes(mem_total, mount.total_bytes)
      let effective_context_cap = if policy.context_ram_cap_bytes > 0L {
        tel_adm_min_i64(policy.context_ram_cap_bytes, derived_cap)
      } else {
        derived_cap
      }

      let (mount_ok, _) = @proofs.admit_memory_growth(
        avail,
        effective_reserve,
        mount_quota,
        mount.used_bytes,
        requested_bytes,
      )
      if !mount_ok {
        let limiting = if effective_reserve > avail ||
          requested_bytes > avail - effective_reserve {
          tel_adm_headroom_limiting_label(gpu_incremental_reserve)
        } else {
          "scratch_capacity_exceeded"
        }
        return tel_adm_deny(
          limiting,
          "memory admission kernel rejected context index mount growth of \{requested_bytes} B",
          current_context_used_bytes,
          effective_reserve,
          mount_quota,
          gpu_incremental_reserve,
          avail_after_reserve,
        )
      }

      let (ctx_ok, next_ctx_used) = @proofs.admit_memory_growth(
        avail,
        effective_reserve,
        effective_context_cap,
        current_context_used_bytes,
        requested_bytes,
      )
      if !ctx_ok {
        let limiting = if effective_reserve > avail ||
          requested_bytes > avail - effective_reserve {
          tel_adm_headroom_limiting_label(gpu_incremental_reserve)
        } else {
          "context_ram_cap_exceeded"
        }
        return tel_adm_deny(
          limiting,
          "context index growth of \{requested_bytes} B exceeds total context RAM cap (\{effective_context_cap} B)",
          next_ctx_used,
          effective_reserve,
          effective_context_cap,
          gpu_incremental_reserve,
          avail_after_reserve,
        )
      }

      let (ws_ok, _) = @proofs.admit_memory_growth(
        avail,
        effective_reserve,
        policy.workspace_ram_cap_bytes,
        current_workspace_used_bytes,
        requested_bytes,
      )
      if !ws_ok {
        let limiting = if effective_reserve > avail ||
          requested_bytes > avail - effective_reserve {
          tel_adm_headroom_limiting_label(gpu_incremental_reserve)
        } else {
          "workspace_ram_cap_exceeded"
        }
        return tel_adm_deny(
          limiting,
          "context index growth of \{requested_bytes} B exceeds per-workspace RAM cap (\{policy.workspace_ram_cap_bytes} B)",
          current_context_used_bytes,
          effective_reserve,
          policy.workspace_ram_cap_bytes,
          gpu_incremental_reserve,
          avail_after_reserve,
        )
      }

      tel_adm_admit(
        next_ctx_used,
        effective_reserve,
        effective_context_cap,
        gpu_incremental_reserve,
        avail_after_reserve,
      )
    }

    WorktreeGrowth(requested_bytes~, ..) => {
      let (ok, next_mount_used) = @proofs.admit_memory_growth(
        avail,
        effective_reserve,
        mount_quota,
        mount.used_bytes,
        requested_bytes,
      )
      if !ok {
        let limiting = if effective_reserve > avail ||
          requested_bytes > avail - effective_reserve {
          tel_adm_headroom_limiting_label(gpu_incremental_reserve)
        } else {
          "scratch_capacity_exceeded"
        }
        return tel_adm_deny(
          limiting,
          "memory admission kernel rejected worktree growth of \{requested_bytes} B",
          next_mount_used,
          effective_reserve,
          mount_quota,
          gpu_incremental_reserve,
          avail_after_reserve,
        )
      }
      if ratio_ge_percent(next_mount_used, mount.total_bytes, SCRATCH_BYTES_CRIT_PCT) {
        return tel_adm_deny(
          "scratch_bytes_critical",
          "projected worktree growth would reach or exceed 90% critical scratch byte threshold",
          mount.used_bytes,
          effective_reserve,
          mount_quota,
          gpu_incremental_reserve,
          avail_after_reserve,
        )
      }
      tel_adm_admit(
        next_mount_used,
        effective_reserve,
        mount_quota,
        gpu_incremental_reserve,
        avail_after_reserve,
      )
    }

    GenericGrowth(requested_bytes~, quota_bytes~, used_bytes~, ..) => {
      let (mount_ok, _) = @proofs.admit_memory_growth(
        avail,
        effective_reserve,
        mount_quota,
        mount.used_bytes,
        requested_bytes,
      )
      if !mount_ok {
        let limiting = if effective_reserve > avail ||
          requested_bytes > avail - effective_reserve {
          tel_adm_headroom_limiting_label(gpu_incremental_reserve)
        } else {
          "scratch_capacity_exceeded"
        }
        return tel_adm_deny(
          limiting,
          "memory admission kernel rejected generic growth against mount capacity",
          used_bytes,
          effective_reserve,
          mount_quota,
          gpu_incremental_reserve,
          avail_after_reserve,
        )
      }
      let (quota_ok, next_quota_used) = @proofs.admit_memory_growth(
        avail,
        effective_reserve,
        quota_bytes,
        used_bytes,
        requested_bytes,
      )
      if !quota_ok {
        let limiting = if effective_reserve > avail ||
          requested_bytes > avail - effective_reserve {
          tel_adm_headroom_limiting_label(gpu_incremental_reserve)
        } else {
          "quota_exceeded"
        }
        return tel_adm_deny(
          limiting,
          "memory admission kernel rejected generic growth of \{requested_bytes} B against quota \{quota_bytes} B",
          next_quota_used,
          effective_reserve,
          quota_bytes,
          gpu_incremental_reserve,
          avail_after_reserve,
        )
      }
      tel_adm_admit(
        next_quota_used,
        effective_reserve,
        quota_bytes,
        gpu_incremental_reserve,
        avail_after_reserve,
      )
    }
  }
}

///|
/// Convert an `AdmissionDecision` into a typed `Result[Int64, DreamscapeError]`.
pub fn AdmissionDecision::to_result(self : AdmissionDecision) -> Result[Int64, DreamscapeError] {
  if self.admitted {
    Ok(self.next_used_bytes)
  } else {
    Err(AdmissionDenied(self.limiting_observation + ": " + self.reason))
  }
}

///|
/// Render an `AdmissionDecision` as deterministic JSON.
pub fn format_admission_decision_json(d : AdmissionDecision) -> String {
  json_kv_obj([
    ("admitted", if d.admitted { "true" } else { "false" }),
    ("limiting_observation", json_quote(d.limiting_observation)),
    ("reason", json_quote(d.reason)),
    ("next_used_bytes", d.next_used_bytes.to_string()),
    ("effective_reserve_bytes", d.effective_reserve_bytes.to_string()),
    ("effective_quota_bytes", d.effective_quota_bytes.to_string()),
    ("gpu_incremental_reserve_bytes", d.gpu_incremental_reserve_bytes.to_string()),
    ("available_after_reserve_bytes", d.available_after_reserve_bytes.to_string()),
  ])
}
