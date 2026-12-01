// Native C FFI bindings for monotonic timing, aarch64 cntvct_el0 / DIT probing,
// hardware identification, compiler barriers, and atomic receipt file writes.

///|
extern "c" fn ffi_now_ns() -> UInt64 = "ct_stub_now_ns"

///|
extern "c" fn ffi_read_cntvct() -> UInt64 = "ct_stub_read_cntvct"

///|
extern "c" fn ffi_read_cntfrq() -> UInt64 = "ct_stub_read_cntfrq"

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
fn read_cstr_helper(fill : (FixedArray[Byte], Int) -> Int, cap : Int) -> String {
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
pub struct HardwareProbe {
  machine : String
  kernel_release : String
  hostname : String
  cntfrq_hz : UInt64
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
  let cntfrq_hz = ffi_read_cntfrq()
  let hwcap_dit = ffi_has_hwcap_dit() == 1
  let pstate_dit = ffi_read_pstate_dit()
  let cpu_features_raw = read_cstr_helper(ffi_cpuinfo_features, 1024)
  let parsed = split_ascii_words(cpu_features_raw)
  let features : Array[String] = []
  if machine.length() > 0 {
    features.push("arch:" + machine)
  }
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
      tok == "sve2" {
      features.push(tok)
    }
  }
  {
    machine,
    kernel_release,
    hostname,
    cntfrq_hz,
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
