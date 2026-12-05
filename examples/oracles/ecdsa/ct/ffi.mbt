// Native C FFI bindings for monotonic timing, aarch64 cntvct_el0 / x86_64 rdtsc /
// DIT probing, empirical timer resolution measurement, hardware identification,
// compiler barriers, real `objdump -d` disassembly execution, toolchain.lock
// parsing, and atomic receipt file writes.

///|
extern "c" fn ffi_now_ns() -> UInt64 = "ct_stub_now_ns"

///|
extern "c" fn ffi_timer_source_id() -> Int = "ct_stub_timer_source_id"

///|
extern "c" fn ffi_read_cntvct() -> UInt64 = "ct_stub_read_cntvct"

///|
extern "c" fn ffi_read_cntfrq() -> UInt64 = "ct_stub_read_cntfrq"

///|
extern "c" fn ffi_measure_tick_step() -> UInt64 = "ct_stub_measure_tick_step"

///|
extern "c" fn ffi_has_hwcap_dit() -> Int = "ct_stub_has_hwcap_dit"

///|
extern "c" fn ffi_read_pstate_dit() -> Int = "ct_stub_read_pstate_dit"

///|
#borrow(out_buf)
extern "c" fn ffi_uname_machine(out_buf : FixedArray[Byte], cap : Int) -> Int = "ct_stub_uname_machine"

///|
#borrow(out_buf)
extern "c" fn ffi_uname_release(out_buf : FixedArray[Byte], cap : Int) -> Int = "ct_stub_uname_release"

///|
#borrow(out_buf)
extern "c" fn ffi_uname_nodename(out_buf : FixedArray[Byte], cap : Int) -> Int = "ct_stub_uname_nodename"

///|
#borrow(out_buf)
extern "c" fn ffi_cpuinfo_features(out_buf : FixedArray[Byte], cap : Int) -> Int = "ct_stub_cpuinfo_features"

///|
#borrow(out_buf)
extern "c" fn ffi_resolve_self_exe(out_buf : FixedArray[Byte], cap : Int) -> Int = "ct_stub_resolve_self_exe"

///|
#borrow(path)
extern "c" fn ffi_read_file_bytes(path : Bytes, path_len : Int) -> Bytes = "ct_stub_read_file_bytes"

///|
#borrow(path)
extern "c" fn ffi_run_objdump_disasm(path : Bytes, path_len : Int) -> Bytes = "ct_stub_run_objdump_disasm"

///|
extern "c" fn ffi_black_box_u64(v : UInt64) -> UInt64 = "ct_stub_black_box_u64"

///|
extern "c" fn ffi_current_cpu() -> Int = "ct_stub_current_cpu"

///|
extern "c" fn ffi_pin_cpu(cpu_id : Int) -> Int = "ct_stub_pin_cpu"

///|
#borrow(path, data)
extern "c" fn ffi_write_file_atomic(
  path : Bytes,
  path_len : Int,
  data : Bytes,
  data_len : Int,
) -> Int = "ct_stub_write_file_atomic"

///|
#borrow(path)
extern "c" fn ffi_file_exists(path : Bytes, path_len : Int) -> Int = "ct_stub_file_exists"

///|
#borrow(data, out_hex)
extern "c" fn ffi_sha256_bytes(
  data : Bytes,
  data_len : Int,
  out_hex : FixedArray[Byte],
  out_cap : Int,
) -> Int = "ct_stub_sha256_bytes"

///|
#borrow(path, out_hex)
extern "c" fn ffi_sha256_file(
  path : Bytes,
  path_len : Int,
  out_hex : FixedArray[Byte],
  out_cap : Int,
) -> Int = "ct_stub_sha256_file"

///|
#borrow(argv0, out_hex)
extern "c" fn ffi_sha256_self_exe(
  argv0 : Bytes,
  argv0_len : Int,
  out_hex : FixedArray[Byte],
  out_cap : Int,
) -> Int = "ct_stub_sha256_self_exe"

///|
#borrow(secret_bytes)
extern "c" fn ffi_c_vault_alloc_secret(
  secret_bytes : Bytes,
  len : Int,
) -> UInt64 = "ct_stub_c_vault_alloc_secret"

///|
#borrow(digest32, order_be32)
extern "c" fn ffi_c_vault_derive_rfc6979_and_free(
  secret_handle : UInt64,
  digest32 : Bytes,
  order_be32 : Bytes,
) -> UInt64 = "ct_stub_c_vault_derive_rfc6979_and_free"

///|
extern "c" fn ffi_c_vault_free_secret(secret_handle : UInt64) -> Int = "ct_stub_c_vault_free_secret"

///|
#borrow(secret_bytes)
extern "c" fn ffi_ecdsa_vault_alloc_secret(
  secret_bytes : Bytes,
  len : Int,
) -> UInt64 = "ct_stub_ecdsa_vault_alloc_secret"

///|
#borrow(r_be32, digest32)
extern "c" fn ffi_ecdsa_vault_sign_s_rfc6979_ct(
  curve_id : Int,
  d_handle : UInt64,
  r_be32 : Bytes,
  digest32 : Bytes,
  normalize_low_s : Int,
) -> UInt64 = "ct_stub_ecdsa_vault_sign_s_rfc6979_ct"

///|
extern "c" fn ffi_sfj_vault_ct_available() -> Int = "ct_stub_sfj_vault_ct_available"

///|
#borrow(digest32)
extern "c" fn ffi_ecdsa_vault_sign_attempt_rfc6979_ct(
  curve_id : Int,
  d_handle : UInt64,
  digest32 : Bytes,
  normalize_low_s : Int,
) -> UInt64 = "ct_stub_ecdsa_vault_sign_attempt_rfc6979_ct"

///|
#borrow(digest32, out_r32)
extern "c" fn ffi_ecdsa_vault_derive_r_rfc6979(
  curve_id : Int,
  d_handle : UInt64,
  digest32 : Bytes,
  out_r32 : FixedArray[Byte],
) -> Int = "ct_stub_ecdsa_vault_derive_r_rfc6979"

///|
#borrow(secret_bytes, out_tok_gen)
extern "c" fn ffi_ecdsa_vault_handle_alloc(
  curve_id : Int,
  secret_bytes : Bytes,
  len : Int,
  out_tok_gen : FixedArray[UInt64],
) -> Int = "ct_stub_ecdsa_vault_handle_alloc"

///|
extern "c" fn ffi_ecdsa_vault_handle_free(
  curve_id : Int,
  d_token : UInt64,
  d_gen : UInt64,
) -> Int = "ct_stub_ecdsa_vault_handle_free"

///|
extern "c" fn ffi_set_force_sw_fallback(force : Int) -> Int = "ct_stub_set_force_sw_fallback"

///|
#borrow(digest32, out_k_tok_gen, out_k_le4)
extern "c" fn ffi_ecdsa_vault_fallback_begin_k(
  curve_id : Int,
  d_token : UInt64,
  d_gen : UInt64,
  digest32 : Bytes,
  out_k_tok_gen : FixedArray[UInt64],
  out_k_le4 : FixedArray[UInt64],
) -> Int = "ct_stub_ecdsa_vault_fallback_begin_k"

///|
#borrow(r_be32, digest32)
extern "c" fn ffi_ecdsa_vault_fallback_finish_sign(
  curve_id : Int,
  d_token : UInt64,
  d_gen : UInt64,
  k_token : UInt64,
  k_gen : UInt64,
  r_be32 : Bytes,
  digest32 : Bytes,
  normalize_low_s : Int,
) -> UInt64 = "ct_stub_ecdsa_vault_fallback_finish_sign"

///|
extern "c" fn ffi_ecdsa_vault_fallback_abort(
  curve_id : Int,
  k_token : UInt64,
  k_gen : UInt64,
) -> Unit = "ct_stub_ecdsa_vault_fallback_abort"

///|
#borrow(digest32)
extern "c" fn ffi_ecdsa_vault_sign_attempt_fallback_ct(
  curve_id : Int,
  d_token : UInt64,
  d_gen : UInt64,
  digest32 : Bytes,
  normalize_low_s : Int,
) -> UInt64 = "ct_stub_ecdsa_vault_sign_attempt_fallback_ct"

///|
extern "c" fn ffi_ecdsa_vault_free_secret(secret_handle : UInt64) -> Int = "ct_stub_ecdsa_vault_free_secret"

///|
#borrow(digest32, order_be32, out_k32)
extern "c" fn ffi_c_vault_derive_rfc6979_bytes(
  secret_handle : UInt64,
  digest32 : Bytes,
  order_be32 : Bytes,
  out_k32 : FixedArray[Byte],
) -> Int = "ct_stub_c_vault_derive_rfc6979_bytes"

///|
pub fn c_vault_alloc_secret(secret_bytes : Bytes) -> UInt64 {
  ffi_c_vault_alloc_secret(secret_bytes, secret_bytes.length())
}

///|
pub fn c_vault_derive_rfc6979_and_free(
  secret_handle : UInt64,
  digest32 : Bytes,
  order_be32 : Bytes,
) -> UInt64 {
  ffi_c_vault_derive_rfc6979_and_free(secret_handle, digest32, order_be32)
}

///|
pub fn c_vault_free_secret(secret_handle : UInt64) -> Bool {
  ffi_c_vault_free_secret(secret_handle) == 0
}

///|
pub fn ecdsa_vault_alloc_secret(secret_bytes : Bytes) -> UInt64 {
  ffi_ecdsa_vault_alloc_secret(secret_bytes, secret_bytes.length())
}

///|
pub fn ecdsa_vault_sign_s_rfc6979_ct(
  curve_id : Int,
  d_handle : UInt64,
  r_be32 : Bytes,
  digest32 : Bytes,
  normalize_low_s : Bool,
) -> UInt64 {
  ffi_ecdsa_vault_sign_s_rfc6979_ct(
    curve_id,
    d_handle,
    r_be32,
    digest32,
    if normalize_low_s { 1 } else { 0 },
  )
}

///|
pub fn sfj_vault_ct_available() -> Bool {
  ffi_sfj_vault_ct_available() == 1
}

///|
pub fn ecdsa_vault_sign_attempt_rfc6979_ct(
  curve_id : Int,
  d_handle : UInt64,
  digest32 : Bytes,
  normalize_low_s : Bool,
) -> UInt64 {
  ffi_ecdsa_vault_sign_attempt_rfc6979_ct(
    curve_id,
    d_handle,
    digest32,
    if normalize_low_s { 1 } else { 0 },
  )
}

///|
pub fn ecdsa_vault_derive_r_rfc6979(
  curve_id : Int,
  d_handle : UInt64,
  digest32 : Bytes,
) -> Bytes {
  let out = FixedArray::make(32, b'\x00')
  if ffi_ecdsa_vault_derive_r_rfc6979(curve_id, d_handle, digest32, out) != 0 {
    abort("ct_stub_ecdsa_vault_derive_r_rfc6979 failed during CT harness setup")
  }
  Bytes::from_array(out)
}

///|
pub fn ecdsa_vault_handle_alloc(
  curve_id : Int,
  secret_bytes : Bytes,
) -> (UInt64, UInt64) {
  let out = FixedArray::make(2, 0UL)
  if ffi_ecdsa_vault_handle_alloc(
      curve_id,
      secret_bytes,
      secret_bytes.length(),
      out,
    ) !=
    0 {
    return (0UL, 0UL)
  }
  (out[0], out[1])
}

///|
pub fn ecdsa_vault_handle_free(
  curve_id : Int,
  d_token : UInt64,
  d_gen : UInt64,
) -> Bool {
  ffi_ecdsa_vault_handle_free(curve_id, d_token, d_gen) == 0
}

///|
pub fn set_force_sw_fallback(force : Bool) -> Bool {
  ffi_set_force_sw_fallback(if force { 1 } else { 0 }) == 1
}

///|
pub fn ecdsa_vault_sign_attempt_fallback_ct(
  curve_id : Int,
  d_token : UInt64,
  d_gen : UInt64,
  digest32 : Bytes,
  normalize_low_s : Bool,
) -> UInt64 {
  // Exact production guarded fallback route matching libs/crypto_ecdsa/sign.mbt:
  // 1. Disable native hardware acceleration + verify BACKEND_UNAVAILABLE probe +
  //    mbcrypto_vault_handle_derive_rfc6979_k + read k limbs once.
  // 2. Pure-MoonBit CT [k]G (@curve.scalar_mul_base_ct_{secp256k1,p256} + to_affine_ct)
  //    -> r_be32 (immediately zeroing local k limbs).
  // 3. Bound single-use mbcrypto_vault_handle_sign_scalar_ct with native hardware
  //    acceleration STILL disabled (executing pure C11 CT sf_vault_scalar_mul_base_ct_sw
  //    inside mbcrypto.c to verify r == ([k]G).x mod n), wipe/free k, restore accel.
  let k_tok_gen = FixedArray::make(2, 0UL)
  let k_limbs = FixedArray::make(4, 0UL)
  if ffi_ecdsa_vault_fallback_begin_k(
      curve_id, d_token, d_gen, digest32, k_tok_gen, k_limbs,
    ) !=
    0 {
    k_limbs[0] = 0UL
    k_limbs[1] = 0UL
    k_limbs[2] = 0UL
    k_limbs[3] = 0UL
    return 0UL
  }
  let k_tok = k_tok_gen[0]
  let k_gen = k_tok_gen[1]
  let k_u = @core.U256::from_limbs(
    k_limbs[0],
    k_limbs[1],
    k_limbs[2],
    k_limbs[3],
  )
  k_limbs[0] = 0UL
  k_limbs[1] = 0UL
  k_limbs[2] = 0UL
  k_limbs[3] = 0UL

  let r_be32_opt : Bytes? = if curve_id == 1 {
    match @field.NonZeroScalarSecp256k1::from_u256_checked(k_u) {
      Err(_) => None
      Ok(k_nz) => {
        let k_sec = @field.SecretScalarSecp256k1::from_nonzero(k_nz)
        let big_r = @curve.scalar_mul_base_ct_secp256k1(k_sec)
        let r_aff_opt = big_r.to_affine_ct()
        let r_pt = r_aff_opt.unwrap_or(@curve.generator_secp256k1())
        let r_fn = @field.FnSecp256k1::ct_select(
          r_aff_opt.is_some_choice(),
          @field.fp_to_fn_secp256k1(r_pt.x()),
          @field.FnSecp256k1::zero(),
        )
        match r_fn.to_nonzero() {
          Some(r_nz) => Some(r_nz.to_be_bytes())
          None => None
        }
      }
    }
  } else {
    match @field.NonZeroScalarP256::from_u256_checked(k_u) {
      Err(_) => None
      Ok(k_nz) => {
        let k_sec = @field.SecretScalarP256::from_nonzero(k_nz)
        let big_r = @curve.scalar_mul_base_ct_p256(k_sec)
        let r_aff_opt = big_r.to_affine_ct()
        let r_pt = r_aff_opt.unwrap_or(@curve.generator_p256())
        let r_fn = @field.FnP256::ct_select(
          r_aff_opt.is_some_choice(),
          @field.fp_to_fn_p256(r_pt.x()),
          @field.FnP256::zero(),
        )
        match r_fn.to_nonzero() {
          Some(r_nz) => Some(r_nz.to_be_bytes())
          None => None
        }
      }
    }
  }
  match r_be32_opt {
    None => {
      ffi_ecdsa_vault_fallback_abort(curve_id, k_tok, k_gen)
      0UL
    }
    Some(r_be32) =>
      ffi_ecdsa_vault_fallback_finish_sign(
        curve_id,
        d_token,
        d_gen,
        k_tok,
        k_gen,
        r_be32,
        digest32,
        if normalize_low_s { 1 } else { 0 },
      )
  }
}

///|
pub fn ecdsa_vault_sign_attempt_fallback_c11_ct(
  curve_id : Int,
  d_token : UInt64,
  d_gen : UInt64,
  digest32 : Bytes,
  normalize_low_s : Bool,
) -> UInt64 {
  ffi_ecdsa_vault_sign_attempt_fallback_ct(
    curve_id,
    d_token,
    d_gen,
    digest32,
    if normalize_low_s { 1 } else { 0 },
  )
}

///|
pub fn ecdsa_vault_free_secret(secret_handle : UInt64) -> Bool {
  ffi_ecdsa_vault_free_secret(secret_handle) == 0
}

///|
pub fn c_vault_derive_rfc6979_bytes(
  secret_handle : UInt64,
  digest32 : Bytes,
  order_be32 : Bytes,
) -> Bytes? {
  let out = FixedArray::make(32, b'\x00')
  if ffi_c_vault_derive_rfc6979_bytes(secret_handle, digest32, order_be32, out) !=
    0 {
    return None
  }
  let arr : Array[Byte] = Array(capacity=32)
  for i = 0; i < 32; i = i + 1 {
    arr.push(out[i])
  }
  Some(Bytes::from_array(arr))
}

///|
fn read_cstr_helper(fill : (FixedArray[Byte], Int) -> Int, cap : Int) -> String {
  if cap <= 0 {
    return ""
  }
  let buf = FixedArray::make(cap, b'\x00')
  let raw_n = fill(buf, cap)
  if raw_n <= 0 {
    return ""
  }
  let n = if raw_n > buf.length() { buf.length() } else { raw_n }
  let out : Array[Byte] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    out.push(buf[i])
  }
  @utf8.decode_lossy(Bytes::from_array(out))
}

///|
pub struct HardwareProbe {
  machine : String
  kernel_release : String
  hostname : String
  timer_source : String
  cntfrq_hz : UInt64
  timer_tick_step_ticks : UInt64
  effective_timer_freq_hz : UInt64
  timer_step_ns_milli : Int64
  hwcap_dit : Bool
  pstate_dit : Int
  cpu_features_raw : String
  cpu_features : Array[String]
  current_cpu : Int
}

///|
fn split_ascii_words(s : String) -> Array[String] {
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
pub fn probe_hardware() -> HardwareProbe {
  let machine = read_cstr_helper(ffi_uname_machine, 128)
  let kernel_release = read_cstr_helper(ffi_uname_release, 256)
  let hostname = read_cstr_helper(ffi_uname_nodename, 128)
  let timer_source = match ffi_timer_source_id() {
    1 => "aarch64:cntvct_el0"
    2 => "x86_64:rdtsc"
    _ => "posix:clock_monotonic_raw"
  }
  let cntfrq_hz = ffi_read_cntfrq()
  let timer_tick_step_ticks = ffi_measure_tick_step()
  let effective_timer_freq_hz = if cntfrq_hz > 0UL && timer_tick_step_ticks > 0UL {
    cntfrq_hz / timer_tick_step_ticks
  } else {
    cntfrq_hz
  }
  let timer_step_ns_milli : Int64 = if effective_timer_freq_hz > 0UL {
    (1_000_000_000_000UL / effective_timer_freq_hz).reinterpret_as_int64()
  } else {
    0L
  }
  let hwcap_dit = ffi_has_hwcap_dit() == 1
  let pstate_dit = ffi_read_pstate_dit()
  let cpu_features_raw = read_cstr_helper(ffi_cpuinfo_features, 1024)
  let parsed = split_ascii_words(cpu_features_raw)
  let features : Array[String] = []
  if machine.length() > 0 {
    features.push("arch:" + machine)
  }
  features.push("timer:" + timer_source)
  features.push("timer_step_ticks:" + timer_tick_step_ticks.to_string())
  features.push("timer_eff_hz:" + effective_timer_freq_hz.to_string())
  features.push(if hwcap_dit { "hwcap_dit:1" } else { "hwcap_dit:0" })
  let dit_state = if pstate_dit == 1 {
    "pstate_dit:1"
  } else if pstate_dit == 0 {
    "pstate_dit:0"
  } else {
    "pstate_dit:unsupported"
  }
  features.push(dit_state)
  // Include key hardware crypto/timing ISA flags detected on host.
  for tok in parsed {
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
    machine,
    kernel_release,
    hostname,
    timer_source,
    cntfrq_hz,
    timer_tick_step_ticks,
    effective_timer_freq_hz,
    timer_step_ns_milli,
    hwcap_dit,
    pstate_dit,
    cpu_features_raw,
    cpu_features: features,
    current_cpu: ffi_current_cpu(),
  }
}

///|
pub fn now_ns() -> UInt64 {
  ffi_now_ns()
}

///|
pub fn read_cntvct() -> UInt64 {
  ffi_read_cntvct()
}

///|
pub fn black_box_u64(v : UInt64) -> UInt64 {
  ffi_black_box_u64(v)
}

///|
pub fn pin_cpu(cpu_id : Int) -> Bool {
  ffi_pin_cpu(cpu_id) == 0
}

///|
pub fn write_text_file_atomic(path : String, content : String) -> Bool {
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
pub fn file_exists_regular(path : String) -> Bool {
  let path_bytes = @utf8.encode(path)
  ffi_file_exists(path_bytes, path_bytes.length()) == 1
}

///|
pub fn read_text_file(path : String) -> String? {
  let path_bytes = @utf8.encode(path)
  let raw = ffi_read_file_bytes(path_bytes, path_bytes.length())
  if raw.length() == 0 {
    return None
  }
  Some(@utf8.decode_lossy(raw))
}

///|
pub fn resolve_self_exe_path(argv0 : String) -> String {
  let resolved = read_cstr_helper(ffi_resolve_self_exe, 1024)
  if resolved.length() > 0 {
    resolved
  } else {
    argv0
  }
}

///|
fn hex64_buf_to_string(buf : FixedArray[Byte], n : Int) -> String? {
  if n != 64 {
    return None
  }
  let out : Array[Byte] = Array(capacity=64)
  for i = 0; i < 64; i = i + 1 {
    out.push(buf[i])
  }
  Some(@utf8.decode_lossy(Bytes::from_array(out)))
}

///|
pub fn sha256_bytes_hex(data : Bytes) -> String? {
  let out_hex = FixedArray::make(64, b'\x00')
  let n = ffi_sha256_bytes(data, data.length(), out_hex, 64)
  hex64_buf_to_string(out_hex, n)
}

///|
pub fn sha256_file_hex(path : String) -> String? {
  let path_bytes = @utf8.encode(path)
  let out_hex = FixedArray::make(64, b'\x00')
  let n = ffi_sha256_file(path_bytes, path_bytes.length(), out_hex, 64)
  hex64_buf_to_string(out_hex, n)
}

///|
/// Compute the SHA-256 digest of the currently executing binary from
/// `/proc/self/exe` on Linux (fallback to `argv0` on non-Linux).
/// Returns `(prefixed_digest, raw_hex64)`.
pub fn compute_self_binary_digest(
  argv0 : String,
) -> Result[(String, String), String] {
  let argv0_bytes = @utf8.encode(argv0)
  let out_hex = FixedArray::make(64, b'\x00')
  let n = ffi_sha256_self_exe(argv0_bytes, argv0_bytes.length(), out_hex, 64)
  match hex64_buf_to_string(out_hex, n) {
    Some(hex) => Ok(("sha256:" + hex, hex))
    None => Err("failed to SHA-256 hash self executable (/proc/self/exe)")
  }
}

///|
/// Resolve the exact target native binary path (either caller-supplied
/// `--target-binary` or resolved `/proc/self/exe`) and compute its live SHA-256.
/// Returns `(exact_binary_path, "sha256:<hex>", raw_hex64)`.
pub fn resolve_and_hash_target_binary(
  explicit_target_binary : String,
  argv0 : String,
) -> Result[(String, String, String), String] {
  if explicit_target_binary.length() > 0 {
    match sha256_file_hex(explicit_target_binary) {
      Some(hex) => Ok((explicit_target_binary, "sha256:" + hex, hex))
      None =>
        Err(
          "failed to SHA-256 hash --target-binary: " + explicit_target_binary,
        )
    }
  } else {
    let self_path = resolve_self_exe_path(argv0)
    match compute_self_binary_digest(argv0) {
      Ok((digest, hex)) => Ok((self_path, digest, hex))
      Err(msg) => Err(msg)
    }
  }
}

///|
/// Actually execute `objdump -d` on `binary_path`, verify its live SHA-256,
/// and parse all compiled CT symbols through `@sfct.parse_objdump_disassembly`.
/// Never fabricates a clean result on failure: returns `ObjdumpScanResult::not_run`.
pub fn execute_real_objdump_scan(
  binary_path : String,
) -> @sfct.ObjdumpScanResult {
  if binary_path.length() == 0 {
    return @sfct.ObjdumpScanResult::not_run("empty target binary path")
  }
  let live_sha256 = match sha256_file_hex(binary_path) {
    Some(h) => h
    None =>
      return @sfct.ObjdumpScanResult::not_run(
        "could not hash target binary prior to objdump: " + binary_path,
      )
  }
  let path_bytes = @utf8.encode(binary_path)
  let disasm_bytes = ffi_run_objdump_disasm(path_bytes, path_bytes.length())
  if disasm_bytes.length() == 0 {
    return @sfct.ObjdumpScanResult::not_run(
      "objdump -d execution failed or returned empty output for: " + binary_path,
    )
  }
  let disasm = @utf8.decode_lossy(disasm_bytes)
  @sfct.parse_objdump_disassembly(
    disasm,
    binary_path,
    live_sha256,
    tool_name="objdump -d",
  )
}

///|
/// Canonical sorted list of production cryptographic source files covered by
/// the Selune ECDSA native CT evidence gate (`CR-06c`).
pub fn canonical_crypto_source_files() -> Array[String] {
  [
    "libs/crypto_codec/ecdsa_sig.mbt",
    "libs/crypto_codec/hmac.mbt",
    "libs/crypto_codec/sha256.mbt",
    "libs/crypto_codec/transcript.mbt",
    "libs/crypto_core/ct.mbt",
    "libs/crypto_core/ct_evidence.mbt",
    "libs/crypto_core/limbs.mbt",
    "libs/crypto_core/u256.mbt",
    "libs/crypto_curve/fast_p256.mbt",
    "libs/crypto_curve/fast_secp256k1.mbt",
    "libs/crypto_curve/p256.mbt",
    "libs/crypto_curve/secp256k1.mbt",
    "libs/crypto_custody/custody_fs_stub.c",
    "libs/crypto_custody/file_sink_native.mbt",
    "libs/crypto_custody/isolation.mbt",
    "libs/crypto_custody/journal.mbt",
    "libs/crypto_custody/provider.mbt",
    "libs/crypto_custody/sha256_internal.mbt",
    "libs/crypto_ecdsa/rfc6979.mbt",
    "libs/crypto_ecdsa/sign.mbt",
    "libs/crypto_ecdsa/target_posture_native.mbt",
    "libs/crypto_ecdsa/verify.mbt",
    "libs/crypto_ffi/crypto_ffi.mbt",
    "libs/crypto_ffi/csrc/mbcrypto.c",
    "libs/crypto_ffi/csrc/mbcrypto.h",
    "libs/crypto_ffi/mbcrypto_stub.c",
    "libs/crypto_ffi/scoped_view.mbt",
    "libs/crypto_ffi/secret_arena.mbt",
    "libs/crypto_field/fe9.mbt",
    "libs/crypto_field/mont.mbt",
    "libs/crypto_field/p256.mbt",
    "libs/crypto_field/params.mbt",
    "libs/crypto_field/secp256k1.mbt",
    "libs/crypto_jasmin/csrc/aarch64/p256_field.h",
    "libs/crypto_jasmin/csrc/aarch64/p256_field_ct.c",
    "libs/crypto_jasmin/csrc/aarch64/p256_point_ct.c",
    "libs/crypto_jasmin/csrc/aarch64/secp256k1_field.h",
    "libs/crypto_jasmin/csrc/aarch64/secp256k1_field_ct.c",
    "libs/crypto_jasmin/csrc/aarch64/secp256k1_point_ct.c",
    "libs/crypto_jasmin/csrc/sf_jasmin_abi.h",
    "libs/crypto_jasmin/csrc/sf_jasmin_ct_bridge.c",
    "libs/crypto_jasmin/csrc/sf_jasmin_dispatch.c",
    "libs/crypto_jasmin/gen/JASMIN-MANIFEST.json",
    "libs/crypto_jasmin/gen/x86_64/p256_point_ct.s",
    "libs/crypto_jasmin/gen/x86_64/secp256k1_point_ct.s",
    "libs/crypto_types/contracts.mbt",
  ]
}

///|
fn join_repo_path(root : String, rel : String) -> String {
  if root.length() == 0 || root == "." {
    rel
  } else if root.has_suffix("/") {
    root + rel
  } else {
    root + "/" + rel
  }
}

///|
/// Resolve the repository root deterministically: uses explicit `--repo-root`
/// if provided, otherwise checks `.` then `../../../..` (matching `moon.work`).
pub fn resolve_repo_root(explicit_root : String) -> Result[String, String] {
  let probe_rel = "libs/crypto_core/ct.mbt"
  if explicit_root.length() > 0 {
    if file_exists_regular(join_repo_path(explicit_root, probe_rel)) {
      return Ok(explicit_root)
    }
    return Err(
      "explicit --repo-root does not contain canonical crypto sources: " +
      explicit_root,
    )
  }
  let candidates : Array[String] = [".", "../../../.."]
  for cand in candidates {
    if file_exists_regular(join_repo_path(cand, probe_rel)) {
      return Ok(cand)
    }
  }
  Err(
    "could not locate canonical crypto sources in `.` or `../../../..`; pass --repo-root <dir>",
  )
}

///|
fn extract_quoted_toml_value(line : String, key_prefix : String) -> String? {
  if !line.has_prefix(key_prefix) {
    return None
  }
  let mut in_quote = false
  let sb = StringBuilder(capacity=48)
  for c in line {
    if c == '"' {
      if in_quote {
        return Some(sb.to_string())
      } else {
        in_quote = true
      }
    } else if in_quote {
      sb.write_char(c)
    }
  }
  None
}

///|
/// Read the authentic pinned toolchain version directly from `<repo_root>/toolchain.lock`
/// (including `moonc`, `clang`, and the exact SHA-256 digest of `toolchain.lock`).
/// Never falls back to placeholder `"moonbit-native-dev"`.
pub fn read_pinned_toolchain_version(
  repo_root : String,
) -> Result[String, String] {
  let lock_path = join_repo_path(repo_root, "toolchain.lock")
  let lock_text = match read_text_file(lock_path) {
    Some(s) => s
    None => return Err("missing or unreadable toolchain.lock at " + lock_path)
  }
  let lock_hex = match sha256_file_hex(lock_path) {
    Some(h) => h
    None => return Err("failed to hash toolchain.lock at " + lock_path)
  }
  let mut moonc_ver = ""
  let mut clang_ver = ""
  let sb = StringBuilder(capacity=128)
  for c in lock_text {
    if c == '\n' {
      let line = sb.to_string()
      sb.reset()
      match extract_quoted_toml_value(line, "moonc = ") {
        Some(v) => moonc_ver = v
        None => ()
      }
      match extract_quoted_toml_value(line, "clang = ") {
        Some(v) => clang_ver = v
        None => ()
      }
    } else if c != '\r' {
      sb.write_char(c)
    }
  }
  let tail = sb.to_string()
  if tail.length() > 0 {
    match extract_quoted_toml_value(tail, "moonc = ") {
      Some(v) => moonc_ver = v
      None => ()
    }
    match extract_quoted_toml_value(tail, "clang = ") {
      Some(v) => clang_ver = v
      None => ()
    }
  }
  if moonc_ver.length() == 0 {
    return Err("toolchain.lock missing `moonc = \"...\"` entry")
  }
  let ver = if clang_ver.length() > 0 {
    "moonc=" + moonc_ver + ";clang=" + clang_ver + ";tc:sha256:" + lock_hex
  } else {
    "moonc=" + moonc_ver + ";tc:sha256:" + lock_hex
  }
  Ok(ver)
}

///|
/// Deterministically compute `source_digest` directly from the canonical
/// on-disk production crypto source files (`sha256sum` manifest format).
/// Fails closed if ANY file is missing or unreadable.
pub fn compute_canonical_source_digest(
  repo_root : String,
) -> Result[(String, Array[String]), String] {
  let files = canonical_crypto_source_files()
  let manifest = StringBuilder(capacity=4096)
  for rel in files {
    let full_path = join_repo_path(repo_root, rel)
    match sha256_file_hex(full_path) {
      Some(file_hex) => {
        manifest.write_string(file_hex)
        manifest.write_string("  ")
        manifest.write_string(rel)
        manifest.write_char('\n')
      }
      None =>
        return Err(
          "missing or unreadable canonical crypto source file: " + full_path,
        )
    }
  }
  let manifest_bytes = @utf8.encode(manifest.to_string())
  match sha256_bytes_hex(manifest_bytes) {
    Some(root_hex) => Ok(("sha256:" + root_hex, files))
    None => Err("failed to hash canonical source manifest")
  }
}

///|
/// Compute live SHA-256 hex digest of `libs/crypto_ffi/csrc/mbcrypto.c` (`B6.6`).
/// Fails closed if the C source file is missing or unreadable.
pub fn compute_mbcrypto_c_sha256(repo_root : String) -> Result[String, String] {
  let full_path = join_repo_path(repo_root, "libs/crypto_ffi/csrc/mbcrypto.c")
  match sha256_file_hex(full_path) {
    Some(hex) => Ok(hex)
    None => Err("missing or unreadable libs/crypto_ffi/csrc/mbcrypto.c at " + full_path)
  }
}
