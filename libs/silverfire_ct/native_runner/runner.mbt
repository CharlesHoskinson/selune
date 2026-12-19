///|
/// Native dudect timing runner for Silverfire cryptographic primitives
/// (`aarch64` `cntvct_el0` / `x86_64` `rdtsc` / POSIX `CLOCK_MONOTONIC_RAW`),
/// with honest timer-resolution probing, real `objdump -d` binary disassembly
/// scanning, power-of-two checkerboard pool enforcement, mandatory clean baseline,
/// built-in leaky positive control, and non-tautological
/// `@sfct.validate_constant_time_receipt` gate verification.

///|
extern "c" fn ffi_now_ns() -> UInt64 = "sf_ct_now_ns"

///|
extern "c" fn ffi_timer_source_id() -> Int = "sf_ct_timer_source_id"

///|
extern "c" fn ffi_read_cycle_counter() -> UInt64 = "sf_ct_read_cycle_counter"

///|
extern "c" fn ffi_read_timer_freq() -> UInt64 = "sf_ct_read_timer_freq"

///|
extern "c" fn ffi_measure_timer_tick_step() -> UInt64 = "sf_ct_measure_timer_tick_step"

///|
extern "c" fn ffi_has_hwcap_dit() -> Int = "sf_ct_has_hwcap_dit"

///|
extern "c" fn ffi_read_pstate_dit() -> Int = "sf_ct_read_pstate_dit"

///|
extern "c" fn ffi_black_box_u64(v : UInt64) -> UInt64 = "sf_ct_black_box_u64"

///|
#borrow(out_buf)
extern "c" fn ffi_uname_machine(out_buf : FixedArray[Byte], cap : Int) -> Int = "sf_ct_uname_machine"

///|
#borrow(out_buf)
extern "c" fn ffi_uname_release(out_buf : FixedArray[Byte], cap : Int) -> Int = "sf_ct_uname_release"

///|
#borrow(out_buf)
extern "c" fn ffi_uname_nodename(out_buf : FixedArray[Byte], cap : Int) -> Int = "sf_ct_uname_nodename"

///|
#borrow(out_buf)
extern "c" fn ffi_cpuinfo_features(out_buf : FixedArray[Byte], cap : Int) -> Int = "sf_ct_cpuinfo_features"

///|
#borrow(out_buf)
extern "c" fn ffi_resolve_self_exe(out_buf : FixedArray[Byte], cap : Int) -> Int = "sf_ct_resolve_self_exe"

///|
#borrow(out_buf)
extern "c" fn ffi_resolve_objdump_path(
  out_buf : FixedArray[Byte],
  cap : Int,
) -> Int = "sf_ct_resolve_objdump_path"

///|
#borrow(out_buf)
extern "c" fn ffi_objdump_version(out_buf : FixedArray[Byte], cap : Int) -> Int = "sf_ct_objdump_version"

///|
#borrow(path, out_hex)
extern "c" fn ffi_sha256_file(
  path : Bytes,
  path_len : Int,
  out_hex : FixedArray[Byte],
  out_cap : Int,
) -> Int = "sf_ct_sha256_file"

///|
#borrow(path)
extern "c" fn ffi_run_objdump_disasm(path : Bytes, path_len : Int) -> Bytes = "sf_ct_run_objdump_disasm"

///|
extern "c" fn ffi_current_cpu() -> Int = "sf_ct_current_cpu"

///|
extern "c" fn ffi_pin_cpu(cpu_id : Int) -> Int = "sf_ct_pin_cpu"

///|
#borrow(path, data)
extern "c" fn ffi_write_file_atomic(
  path : Bytes,
  path_len : Int,
  data : Bytes,
  data_len : Int,
) -> Int = "sf_ct_write_file_atomic"

///|
#borrow(path, tmp_path, data)
extern "c" fn ffi_write_file_atomic_with_tmp(
  path : Bytes,
  path_len : Int,
  tmp_path : Bytes,
  tmp_len : Int,
  data : Bytes,
  data_len : Int,
) -> Int = "sf_ct_write_file_atomic_with_tmp"

///|
pub fn now_ns() -> UInt64 {
  ffi_now_ns()
}

///|
pub fn read_cycle_counter() -> UInt64 {
  ffi_read_cycle_counter()
}

///|
pub fn black_box_u64(v : UInt64) -> UInt64 {
  ffi_black_box_u64(v)
}

///|
/// Construct a genuine runtime heap-allocated `CtWord4` via `black_box_u64` so its
/// MoonBit object header uses normal mutable heap refcounting (preventing compile-time
/// constant folding into immortal `.rodata` singletons whose RC fast-path would bias
/// fixed-vs-random timing tests).
pub fn heap_word4(
  l0 : UInt64,
  l1 : UInt64,
  l2 : UInt64,
  l3 : UInt64,
) -> @sfct.CtWord4 {
  @sfct.CtWord4::from_limbs(
    black_box_u64(l0),
    black_box_u64(l1),
    black_box_u64(l2),
    black_box_u64(l3),
  )
}

///|
/// Construct a runtime `CtChoice` via `black_box_u64` (no constant folding).
pub fn heap_choice(flag : Bool) -> @sfct.CtChoice {
  let raw = black_box_u64(if flag { 1UL } else { 0UL })
  @sfct.CtChoice::from_bit(raw)
}

///|
pub fn current_cpu() -> Int {
  ffi_current_cpu()
}

///|
pub fn pin_cpu(cpu_id : Int) -> Bool {
  ffi_pin_cpu(cpu_id) == 0
}

///|
pub fn write_receipt_file_atomic(path : String, content : String) -> Bool {
  let path_bytes = @utf8.encode(path)
  let data_bytes = @utf8.encode(content)
  ffi_write_file_atomic(
    path_bytes,
    path_bytes.length(),
    data_bytes,
    data_bytes.length(),
  ) ==
  0
}

///|
/// Publish a receipt atomically via an explicit caller-supplied temporary path
/// using `O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC` + `fsync` + `rename` (`V032-H-006`).
/// Fails closed (`false`) if `tmp_path` already exists or on any write/rename error.
pub fn write_receipt_file_atomic_with_tmp(
  path : String,
  tmp_path : String,
  content : String,
) -> Bool {
  let path_bytes = @utf8.encode(path)
  let tmp_bytes = @utf8.encode(tmp_path)
  let data_bytes = @utf8.encode(content)
  ffi_write_file_atomic_with_tmp(
    path_bytes,
    path_bytes.length(),
    tmp_bytes,
    tmp_bytes.length(),
    data_bytes,
    data_bytes.length(),
  ) ==
  0
}

///|
fn read_cstr(fill : (FixedArray[Byte], Int) -> Int, cap : Int) -> String {
  let buf = FixedArray::make(cap, b'\x00')
  let n = fill(buf, cap)
  if n <= 0 {
    return ""
  }
  let out : Array[Byte] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    out.push(buf[i])
  }
  @utf8.decode_lossy(Bytes::from_array(out))
}

///|
/// Resolve the canonical filesystem path of the currently executing native binary
/// (`/proc/self/exe` on Linux).
pub fn resolve_self_binary_path() -> String {
  read_cstr(ffi_resolve_self_exe, 1024)
}

///|
/// Compute the live lowercase 64-hex SHA-256 digest of a regular file on disk.
pub fn sha256_file_hex(path : String) -> String? {
  let path_bytes = @utf8.encode(path)
  let out_hex = FixedArray::make(64, b'\x00')
  let n = ffi_sha256_file(path_bytes, path_bytes.length(), out_hex, 64)
  if n != 64 {
    return None
  }
  let out : Array[Byte] = Array(capacity=64)
  for i = 0; i < 64; i = i + 1 {
    out.push(out_hex[i])
  }
  Some(@utf8.decode_lossy(Bytes::from_array(out)))
}

///|
/// Resolve the canonical absolute path of the pinned `objdump` executable (`A2-09`),
/// never consulting `PATH`.
pub fn resolve_objdump_path() -> String {
  read_cstr(ffi_resolve_objdump_path, 1024)
}

///|
/// Compute the live lowercase 64-hex SHA-256 digest of the pinned `objdump` executable (`A2-09`).
pub fn objdump_sha256_hex() -> String? {
  let p = resolve_objdump_path()
  if p.length() == 0 {
    return None
  }
  sha256_file_hex(p)
}

///|
/// Query the first line of `<pinned_objdump> --version` (`A2-09`).
pub fn objdump_version() -> String {
  read_cstr(ffi_objdump_version, 512)
}

///|
/// Execute real `<pinned_objdump> -d -- <binary_path>`, pin `objdump`'s canonical
/// absolute path, SHA-256, and `--version` (`A2-09`), compute the target binary's
/// live SHA-256, and parse the disassembly through `@sfct.parse_objdump_disassembly`.
/// Returns `ObjdumpScanResult::not_run(...)` on any I/O or tool failure (failing closed).
pub fn run_objdump_scan_binary(
  binary_path : String,
  symbol_substrings? : Array[String] = @sfct.default_ct_symbol_substrings(),
  excluded_substrings? : Array[String] = @sfct.default_non_ct_excluded_substrings(),
  strict_branchless_substrings? : Array[String] = @sfct.default_strict_branchless_substrings(),
  no_zero_bit_branch_substrings? : Array[String] = @sfct.default_no_zero_bit_branch_substrings(),
) -> @sfct.ObjdumpScanResult {
  if binary_path.length() == 0 {
    return @sfct.ObjdumpScanResult::not_run("empty binary_path")
  }
  let objdump_path = resolve_objdump_path()
  if objdump_path.length() == 0 || !objdump_path.has_prefix("/") {
    return @sfct.ObjdumpScanResult::not_run(
      "failed to resolve absolute pinned objdump executable",
    )
  }
  let objdump_sha = match sha256_file_hex(objdump_path) {
    Some(h) => h
    None =>
      return @sfct.ObjdumpScanResult::not_run(
        "failed to compute SHA-256 of pinned objdump: " + objdump_path,
      )
  }
  let objdump_ver = objdump_version()
  if objdump_ver.length() == 0 {
    return @sfct.ObjdumpScanResult::not_run(
      "failed to query --version of pinned objdump: " + objdump_path,
    )
  }
  let sha256_hex = match sha256_file_hex(binary_path) {
    Some(h) => h
    None =>
      return @sfct.ObjdumpScanResult::not_run(
        "failed to compute SHA-256 of target binary: " + binary_path,
      )
  }
  let path_bytes = @utf8.encode(binary_path)
  let disasm_bytes = ffi_run_objdump_disasm(path_bytes, path_bytes.length())
  if disasm_bytes.length() == 0 {
    return @sfct.ObjdumpScanResult::not_run(
      "objdump -d -- failed or produced empty output for: " + binary_path,
    )
  }
  let disasm = @utf8.decode_lossy(disasm_bytes)
  let pinned_tool_name = objdump_path +
    " -d -- (version=" +
    objdump_ver +
    "; sha256:" +
    objdump_sha +
    ")"
  @sfct.parse_objdump_disassembly(
    disasm,
    binary_path,
    sha256_hex,
    symbol_substrings~,
    excluded_substrings~,
    strict_branchless_substrings~,
    no_zero_bit_branch_substrings~,
    tool_name=pinned_tool_name,
  )
}

///|
fn split_ascii_tokens(s : String) -> Array[String] {
  let out : Array[String] = []
  let bytes = @utf8.encode(s)
  let mut cur : Array[Byte] = []
  for i = 0; i < bytes.length(); i = i + 1 {
    let b = bytes[i]
    if b == b' ' || b == b'\t' || b == b'\n' || b == b'\r' {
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
/// Probe live native host hardware, nominal counter frequency, empirical tick
/// quantization step (`timer_tick_step_ticks`), true effective tick frequency
/// (`timer_freq_hz = nominal / step`), and aarch64 DIT state.
pub fn probe_native_hardware(pinned_cpu? : Int = -1) -> @sfct.CtHardwareMetadata {
  let arch = read_cstr(ffi_uname_machine, 128)
  let kernel_release = read_cstr(ffi_uname_release, 256)
  let hostname = read_cstr(ffi_uname_nodename, 128)
  let timer_source = match ffi_timer_source_id() {
    1 => "aarch64:cntvct_el0"
    2 => "x86_64:rdtsc"
    _ => "posix:clock_monotonic_raw"
  }
  let nominal_timer_freq_hz = ffi_read_timer_freq()
  let timer_tick_step_ticks = ffi_measure_timer_tick_step()
  let effective_timer_freq_hz = if nominal_timer_freq_hz > 0UL &&
    timer_tick_step_ticks > 0UL {
    nominal_timer_freq_hz / timer_tick_step_ticks
  } else {
    nominal_timer_freq_hz
  }
  let timer_step_ns_milli : Int64 = if effective_timer_freq_hz > 0UL {
    (1_000_000_000_000UL / effective_timer_freq_hz).reinterpret_as_int64()
  } else {
    0L
  }
  let hwcap_dit = ffi_has_hwcap_dit() == 1
  let pstate_dit = ffi_read_pstate_dit()
  let raw_feats = read_cstr(ffi_cpuinfo_features, 1024)
  let features : Array[String] = []
  if arch.length() > 0 {
    features.push("arch:" + arch)
  }
  features.push("timer:" + timer_source)
  features.push("timer_step_ticks:" + timer_tick_step_ticks.to_string())
  features.push("timer_eff_hz:" + effective_timer_freq_hz.to_string())
  features.push(if hwcap_dit { "hwcap_dit:1" } else { "hwcap_dit:0" })
  features.push(
    if pstate_dit == 1 {
      "pstate_dit:1"
    } else if pstate_dit == 0 {
      "pstate_dit:0"
    } else {
      "pstate_dit:unsupported"
    },
  )
  for tok in split_ascii_tokens(raw_feats) {
    if tok == "dit" ||
      tok == "aes" ||
      tok == "pmull" ||
      tok == "sha2" ||
      tok == "sha3" ||
      tok == "sha512" ||
      tok == "atomics" ||
      tok == "sb" ||
      tok == "bti" ||
      tok == "sve2" ||
      tok == "avx2" ||
      tok == "bmi2" ||
      tok == "adx" {
      features.push(tok)
    }
  }
  {
    hostname,
    arch,
    kernel_release,
    timer_source,
    timer_freq_hz: effective_timer_freq_hz,
    nominal_timer_freq_hz,
    timer_tick_step_ticks,
    timer_step_ns_milli,
    hwcap_dit,
    pstate_dit,
    pinned_cpu,
    cpu_features: features,
  }
}

///|
/// Executable native workload entry for `run_dudect_suite`.
/// Stores ONE single shared batch closure `(cls, base_idx, reps) -> UInt64` so
/// class 0 and class 1 share identical closure address, PC alignment, and loop code.
pub struct CtRunnerWorkload {
  spec : @sfct.CtWorkloadSpec
  priv run_batch : (Int, Int, Int) -> UInt64
}

///|
/// Construct a `CtRunnerWorkload` from separate class-0 and class-1 closures.
pub fn CtRunnerWorkload::from_pair(
  name : String,
  description : String,
  run_class0 : (Int) -> UInt64,
  run_class1 : (Int) -> UInt64,
  inner_reps? : Int = 0,
  role? : @sfct.CtWorkloadRole = CandidatePrimitive,
) -> CtRunnerWorkload {
  {
    spec: { name, description, role, inner_reps },
    run_batch: fn(cls : Int, base_idx : Int, reps : Int) -> UInt64 {
      let f = if (cls & 1) == 0 { run_class0 } else { run_class1 }
      let mut acc : UInt64 = 0UL
      for r = 0; r < reps; r = r + 1 {
        acc = acc ^ f(base_idx + r)
      }
      acc
    },
  }
}

///|
/// Checked constructor for a `CtRunnerWorkload` backed by ONE checkerboard-interleaved
/// `FixedArray[T]`. Rejects empty or mismatched pool lengths, and accepts arbitrary
/// positive pool lengths (`n >= 1`, including non-power-of-two lengths such as `3`):
/// - Even `n` uses checkerboard period `n`; odd `n` uses period `2 * n` (repeating
///   each entry once with opposite even/odd slot parity) so BOTH classes hit 50% even
///   and 50% odd array slots.
/// - Power-of-two periods use branch-free bitmask wrapping (`& (period - 1)`);
///   non-power-of-two periods use exact modulo wrapping (`% period`) so every slot
///   in `[0, n)` is visited without skipping entries.
pub fn[T] CtRunnerWorkload::try_from_shared_pool(
  name : String,
  description : String,
  pool0 : FixedArray[T],
  pool1 : FixedArray[T],
  run_one : (T) -> UInt64,
  inner_reps? : Int = 0,
  role? : @sfct.CtWorkloadRole = CandidatePrimitive,
) -> Result[CtRunnerWorkload, String] {
  let n = match
    @sfct.validate_shared_pool_size(pool0.length(), pool1.length()) {
    Ok(v) => v
    Err(msg) => return Err(msg)
  }
  let period = if (n & 1) == 0 { n } else { n * 2 }
  let combined = FixedArray::make(period * 2, pool0[0])
  for j = 0; j < period; j = j + 1 {
    let idx = j % n
    if (j & 1) == 0 {
      combined[j * 2] = pool0[idx]
      combined[j * 2 + 1] = pool1[idx]
    } else {
      combined[j * 2] = pool1[idx]
      combined[j * 2 + 1] = pool0[idx]
    }
  }
  let is_pow2_period = (period & (period - 1)) == 0
  let run_batch = if is_pow2_period {
    let mask = period - 1
    fn(cls : Int, base_idx : Int, reps : Int) -> UInt64 {
      let c = cls & 1
      let mut acc : UInt64 = 0UL
      for r = 0; r < reps; r = r + 1 {
        let j = (base_idx + r) & mask
        let slot = (j << 1) | ((j ^ c) & 1)
        acc = acc ^ run_one(combined[slot])
      }
      acc
    }
  } else {
    fn(cls : Int, base_idx : Int, reps : Int) -> UInt64 {
      let c = cls & 1
      let mut acc : UInt64 = 0UL
      for r = 0; r < reps; r = r + 1 {
        let rem = (base_idx + r) % period
        let j = if rem < 0 { rem + period } else { rem }
        let slot = (j << 1) | ((j ^ c) & 1)
        acc = acc ^ run_one(combined[slot])
      }
      acc
    }
  }
  Ok({ spec: { name, description, role, inner_reps }, run_batch })
}

///|
/// Build a `CtRunnerWorkload` backed by ONE checkerboard-interleaved `FixedArray[T]`:
/// - Even `j`: `combined[2*j] = pool0[j % n]`, `combined[2*j + 1] = pool1[j % n]`
/// - Odd  `j`: `combined[2*j] = pool1[j % n]`, `combined[2*j + 1] = pool0[j % n]`
/// Lookup `slot = (j << 1) | ((j ^ cls) & 1)` executes ONE shared loop over ONE
/// array where BOTH classes hit 50% even and 50% odd slots and visit every pool
/// entry `0 .. n - 1` (for arbitrary positive lengths `n >= 1`).
/// Aborts if `pool0` and `pool1` are empty or mismatched in length.
pub fn[T] CtRunnerWorkload::from_shared_pool(
  name : String,
  description : String,
  pool0 : FixedArray[T],
  pool1 : FixedArray[T],
  run_one : (T) -> UInt64,
  inner_reps? : Int = 0,
  role? : @sfct.CtWorkloadRole = CandidatePrimitive,
) -> CtRunnerWorkload {
  match
    CtRunnerWorkload::try_from_shared_pool(
      name,
      description,
      pool0,
      pool1,
      run_one,
      inner_reps~,
      role~,
    ) {
    Ok(w) => w
    Err(msg) => abort("CtRunnerWorkload::from_shared_pool invalid pool: " + msg)
  }
}

///|
fn run_dudect_shared_batch(
  w : CtRunnerWorkload,
  cfg : @sfct.CtBatchConfig,
  seed_offset : UInt64,
  min_samples : Int64,
  timer_step_ticks : UInt64,
) -> @sfct.CtMeasurementReport {
  let reps = if w.spec.inner_reps > 0 {
    w.spec.inner_reps
  } else if cfg.inner_reps > 0 {
    cfg.inner_reps
  } else {
    1
  }
  let mut sink : UInt64 = 0UL
  let batch_fn = w.run_batch

  // Interleaved warmup phase (discarded)
  for w_idx = 0; w_idx < cfg.warmup_iters; w_idx = w_idx + 1 {
    sink = sink ^ black_box_u64(batch_fn(w_idx & 1, w_idx, reps))
  }

  let classes = @sfct.build_interleaved_schedule(
    cfg.samples_per_class,
    cfg.seed + seed_offset,
  )
  let total = classes.length()
  let ticks = FixedArray::make(total, 0UL)
  let mut idx0 = 0
  let mut idx1 = 0

  let wall_start = now_ns()
  for i = 0; i < total; i = i + 1 {
    let cls = classes[i].to_int()
    let base_idx = if cls == 0 {
      let b = idx0
      idx0 = idx0 + 1
      b
    } else {
      let b = idx1
      idx1 = idx1 + 1
      b
    }
    // Single shared closure & branch-free checkerboard pool access inside [t0, t1]
    let t0 = read_cycle_counter()
    let acc = batch_fn(cls, base_idx, reps)
    sink = sink ^ black_box_u64(acc)
    let t1 = read_cycle_counter()
    ticks[i] = t1 - t0
  }
  let wall_end = now_ns()

  let stats = @sfct.compute_welch_t(
    classes,
    ticks,
    crop_percentile=cfg.crop_percentile,
  )
  let outcome = @sfct.evaluate_measurement_outcome(
    w.spec.role,
    stats,
    cfg,
    min_samples,
    timer_step_ticks~,
  )
  {
    spec: { ..w.spec, inner_reps: reps },
    wall_ns: wall_end - wall_start,
    stats,
    outcome,
    passed: outcome == @sfct.CtTimingOutcome::Pass,
    sink_acc: black_box_u64(sink),
  }
}

///|
/// Run a single interleaved dudect timing measurement for `(run_class0, run_class1)`.
///
/// Class closure selection happens strictly BEFORE `read_cycle_counter()` so
/// `[t0, t1]` executes a single shared call site for both classes.
pub fn run_dudect_workload(
  name : String,
  cfg : @sfct.CtBatchConfig,
  run_class0 : (Int) -> UInt64,
  run_class1 : (Int) -> UInt64,
  role? : @sfct.CtWorkloadRole = CandidatePrimitive,
  description? : String = "",
  inner_reps? : Int = 0,
  seed_offset? : UInt64 = 0UL,
  min_samples? : Int64 = @sfct.ConstantTimeGatePolicy::default_v030().min_samples,
  timer_step_ticks? : UInt64 = 0UL,
) -> @sfct.CtMeasurementReport {
  let reps = if inner_reps > 0 {
    inner_reps
  } else if cfg.inner_reps > 0 {
    cfg.inner_reps
  } else {
    1
  }
  let mut sink : UInt64 = 0UL

  for w = 0; w < cfg.warmup_iters; w = w + 1 {
    let f = if (w & 1) == 0 { run_class0 } else { run_class1 }
    let mut acc : UInt64 = 0UL
    for r = 0; r < reps; r = r + 1 {
      acc = acc ^ f(w + r)
    }
    sink = sink ^ black_box_u64(acc)
  }

  let classes = @sfct.build_interleaved_schedule(
    cfg.samples_per_class,
    cfg.seed + seed_offset,
  )
  let total = classes.length()
  let ticks = FixedArray::make(total, 0UL)
  let mut idx0 = 0
  let mut idx1 = 0

  let wall_start = now_ns()
  for i = 0; i < total; i = i + 1 {
    let is_c0 = classes[i] == b'\x00'
    let f = if is_c0 { run_class0 } else { run_class1 }
    let base_idx = if is_c0 {
      let b = idx0
      idx0 = idx0 + 1
      b
    } else {
      let b = idx1
      idx1 = idx1 + 1
      b
    }
    let t0 = read_cycle_counter()
    let mut acc : UInt64 = 0UL
    for r = 0; r < reps; r = r + 1 {
      acc = acc ^ f(base_idx + r)
    }
    sink = sink ^ black_box_u64(acc)
    let t1 = read_cycle_counter()
    ticks[i] = t1 - t0
  }
  let wall_end = now_ns()

  let stats = @sfct.compute_welch_t(
    classes,
    ticks,
    crop_percentile=cfg.crop_percentile,
  )
  let outcome = @sfct.evaluate_measurement_outcome(
    role,
    stats,
    cfg,
    min_samples,
    timer_step_ticks~,
  )
  {
    spec: { name, description, role, inner_reps: reps },
    wall_ns: wall_end - wall_start,
    stats,
    outcome,
    passed: outcome == @sfct.CtTimingOutcome::Pass,
    sink_acc: black_box_u64(sink),
  }
}

///|
/// Built-in Clean Baseline Control (fixed vs identical fixed unboxed inputs through
/// one checkerboard-interleaved shared path). MUST yield `|t| < 4.500`, proving
/// zero harness timing bias.
pub fn run_clean_baseline_control(
  cfg : @sfct.CtBatchConfig,
  min_samples? : Int64 = @sfct.ConstantTimeGatePolicy::default_v030().min_samples,
  timer_step_ticks? : UInt64 = 0UL,
) -> @sfct.CtMeasurementReport {
  let n = 64
  let pool0 = FixedArray::make(n, 0UL)
  let pool1 = FixedArray::make(n, 0UL)
  for i = 0; i < n; i = i + 1 {
    let v = black_box_u64(0x0123_4567_89AB_CDEFUL ^ i.to_uint64())
    pool0[i] = v
    pool1[i] = v
  }
  let base_a = heap_word4(
    0x0123_4567_89AB_CDEFUL,
    0xFEDC_BA98_7654_3210UL,
    0x0F1E_2D3C_4B5A_6978UL,
    0x8796_A5B4_C3D2_E1F0UL,
  )
  let base_b = heap_word4(
    0xA5A5_5A5A_1111_2222UL,
    0x3333_4444_5555_6666UL,
    0x7777_8888_9999_AAAAUL,
    0xBBBB_CCCC_DDDD_EEEEUL,
  )
  let w = CtRunnerWorkload::from_shared_pool(
    "silverfire_clean_baseline",
    "Built-in fixed-vs-fixed clean baseline control (must satisfy |t| < 4.500)",
    pool0,
    pool1,
    fn(v : UInt64) -> UInt64 {
      let ch = @sfct.CtChoice::from_bit(v & 1UL)
      let res = @sfct.ct_select_word4(ch, base_a, base_b)
      res.l0 ^ res.l1 ^ res.l2 ^ res.l3
    },
    inner_reps=cfg.inner_reps,
    role=CleanBaseline,
  )
  run_dudect_shared_batch(w, cfg, 0x1111_1111UL, min_samples, timer_step_ticks)
}

///|
/// Built-in Leaky Positive Control (secret-dependent branch/loop).
/// Class 0 executes 1 dependent step; Class 1 executes 48 dependent steps.
/// MUST yield `|t| >= 10.000`, proving the timer & Welch harness catch real timing leaks.
pub fn run_leaky_positive_control(
  cfg : @sfct.CtBatchConfig,
  min_samples? : Int64 = @sfct.ConstantTimeGatePolicy::default_v030().min_samples,
  timer_step_ticks? : UInt64 = 0UL,
) -> @sfct.CtMeasurementReport {
  let pool0 = FixedArray::make(64, (1, 0x1234_5678_9ABC_DEF0UL))
  let pool1 = FixedArray::make(64, (48, 0x1234_5678_9ABC_DEF0UL))
  let w = CtRunnerWorkload::from_shared_pool(
    "silverfire_leaky_positive_control",
    "Built-in secret-dependent branch/loop positive control (must trigger |t| >= 10.000)",
    pool0,
    pool1,
    fn(item : (Int, UInt64)) -> UInt64 {
      let (iters, seed) = item
      let mut x = seed
      for i = 0; i < iters; i = i + 1 {
        x = (x ^ (x >> 13)) * 0xBF58_476D_1CE4_E5B9UL + i.to_uint64()
      }
      x
    },
    inner_reps=if cfg.inner_reps > 16 { 16 } else { cfg.inner_reps },
    role=LeakyPositiveControl,
  )
  run_dudect_shared_batch(w, cfg, 0x2222_2222UL, min_samples, timer_step_ticks)
}

///|
/// Run a complete Silverfire native constant-time verification suite:
/// 1. Optionally pins thread to current CPU core (eliminates heterogeneous core migration jitter),
/// 2. Probes live host hardware, empirical timer quantization step, and aarch64 DIT state,
/// 3. Automatically runs Built-in Clean Baseline Control (`|t| < 4.500`),
/// 4. Automatically runs Built-in Leaky Positive Control (`|t| >= 10.000`),
/// 5. Runs every caller-supplied constant-time candidate workload,
/// 6. Builds `@sfct.ConstantTimeEvidenceReceipt` with real `objdump` gate and runs
///    non-tautological `@sfct.validate_constant_time_receipt` against `expected_tuple`.
pub fn run_dudect_suite(
  cfg : @sfct.CtBatchConfig,
  audit : @sfct.CtAuditMetadata,
  expected_tuple : @sfct.ConstantTimeTuple,
  workloads : Array[CtRunnerWorkload],
  policy? : @sfct.ConstantTimeGatePolicy = @sfct.ConstantTimeGatePolicy::default_v030(),
  profile? : @sfct.CtReceiptProfile? = None,
  required_symbol_families? : Array[(String, Array[String])] = [],
) -> @sfct.CtSuiteReport {
  let mut pinned_cpu = -1
  if cfg.pin_to_current_cpu {
    let cur = current_cpu()
    if cur >= 0 && pin_cpu(cur) {
      pinned_cpu = cur
    }
  }
  let hw = probe_native_hardware(pinned_cpu~)
  let clean_baseline = run_clean_baseline_control(
    cfg,
    min_samples=policy.min_samples,
    timer_step_ticks=hw.timer_tick_step_ticks,
  )
  let leaky_control = run_leaky_positive_control(
    cfg,
    min_samples=policy.min_samples,
    timer_step_ticks=hw.timer_tick_step_ticks,
  )

  let results : Array[@sfct.CtMeasurementReport] = Array(
    capacity=workloads.length(),
  )
  for i = 0; i < workloads.length(); i = i + 1 {
    let w = workloads[i]
    let rep = run_dudect_shared_batch(
      w,
      cfg,
      0x3333_0000UL + (i + 1).to_uint64() * 0x101UL,
      policy.min_samples,
      hw.timer_tick_step_ticks,
    )
    results.push(rep)
  }

  @sfct.build_ct_receipt(
    cfg,
    hw,
    audit,
    expected_tuple,
    clean_baseline,
    leaky_control,
    results,
    policy~,
    profile~,
    required_symbol_families~,
  )
}

///|
/// Re-exported canonical JSON serializer for Silverfire CT receipt writing.
pub fn suite_report_to_json(report : @sfct.CtSuiteReport) -> String {
  @sfct.suite_report_to_json(report)
}
