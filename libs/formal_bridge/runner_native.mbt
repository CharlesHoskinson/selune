///|
/// Native POSIX subprocess & real-disk-hash runner for `hoskinson/formal_bridge`.
/// Executes real Lean 4 (`#print axioms` audited), `clang -O2 -fno-vectorize
/// -fno-slp-vectorize -S -emit-llvm`, Z3, cvc5, and pluggable external backends
/// via `fork()` + `execvp()` (zero shell).
///
/// Strictly fail-closed (`SOL-07`, `SOL-08`, `SOL-09`):
///   - Computes real byte-exact file SHA-256 directly from disk (`sha256_file_host`).
///   - Returns `Unsupported` on any LLVM-IR construct outside the closed subset.
///   - Audits Lean `#print axioms`, reserving `L3` strictly for kernel-only proofs.
///   - Caps all SMT/LLVM-IR and external backends strictly at `L2`.

///|
#borrow(path_buf)
extern "C" fn c_fb_file_is_exec(path_buf : Bytes, path_len : Int) -> Int = "fb_file_is_exec"

///|
#borrow(name_buf, out_buf)
extern "C" fn c_fb_getenv(
  name_buf : Bytes,
  name_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "fb_getenv"

///|
#borrow(path_buf)
extern "C" fn c_fb_dir_is_writable(path_buf : Bytes, path_len : Int) -> Int = "fb_dir_is_writable"

///|
#borrow(path_buf)
extern "C" fn c_fb_file_exists(path_buf : Bytes, path_len : Int) -> Int = "fb_file_exists"

///|
#borrow(path_buf)
extern "C" fn c_fb_mkdir_p(path_buf : Bytes, path_len : Int) -> Int = "fb_mkdir_p"

///|
#borrow(path_buf, data_buf)
extern "C" fn c_fb_write_file(
  path_buf : Bytes,
  path_len : Int,
  data_buf : Bytes,
  data_len : Int,
) -> Int = "fb_write_file"

///|
#borrow(path_buf, out_buf)
extern "C" fn c_fb_read_file(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "fb_read_file"

///|
#borrow(path_buf)
extern "C" fn c_fb_unlink(path_buf : Bytes, path_len : Int) -> Int = "fb_unlink"

///|
#borrow(path_buf)
extern "C" fn c_fb_rmdir(path_buf : Bytes, path_len : Int) -> Int = "fb_rmdir"

///|
extern "C" fn c_fb_getpid() -> Int = "fb_getpid"

///|
extern "C" fn c_fb_exit(code : Int) -> Unit = "fb_exit"

///|
#borrow(buf)
extern "C" fn c_fb_write_stderr(buf : Bytes, len : Int) -> Int = "fb_write_stderr"

///|
#borrow(out_buf)
extern "C" fn c_fb_utc_iso8601(out_buf : FixedArray[Byte], out_cap : Int) -> Int = "fb_utc_iso8601"

///|
#borrow(argv_blob, stdout_buf, stderr_buf, out_meta)
extern "C" fn c_fb_exec_argv(
  argv_blob : Bytes,
  argv_len : Int,
  argc : Int,
  timeout_ms : Int64,
  stdout_buf : FixedArray[Byte],
  stdout_cap : Int,
  stderr_buf : FixedArray[Byte],
  stderr_cap : Int,
  out_meta : FixedArray[Int64],
) -> Int = "fb_exec_argv"

///|
priv struct SubprocOutput {
  exit_code : Int
  stdout : String
  stderr : String
  timed_out : Bool
  exec_errno : Int
}

///|
let temp_seq : Ref[Int] = { val: 0 }

///|
fn next_temp_id() -> Int {
  let id = temp_seq.val + 1
  temp_seq.val = id
  id
}

///|
fn encode_nul_argv(items : Array[String]) -> Bytes {
  let buf : Array[Byte] = []
  for item in items {
    let enc = @utf8.encode(item)
    for b in enc {
      buf.push(b)
    }
    buf.push(b'\x00')
  }
  Bytes::from_array(buf)
}

///|
fn slice_to_bytes(buf : FixedArray[Byte], len : Int) -> Bytes {
  if len <= 0 {
    return Bytes::from_array([])
  }
  let arr : Array[Byte] = Array::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    arr[i] = buf[i]
  }
  Bytes::from_array(arr)
}

///|
fn decode_lossy(buf : FixedArray[Byte], len : Int) -> String {
  if len <= 0 {
    return ""
  }
  let bytes = slice_to_bytes(buf, len)
  @utf8.decode_lossy(bytes[:])
}

///|
fn sanitize_filename_tag(tag : String) -> String {
  let sb = StringBuilder(capacity=tag.length())
  for i = 0; i < tag.length(); i = i + 1 {
    let cu = tag.code_unit_at(i).to_int()
    let ok = (cu >= 48 && cu <= 57) ||
      (cu >= 65 && cu <= 90) ||
      (cu >= 97 && cu <= 122) ||
      cu == 95 ||
      cu == 45
    if ok {
      sb.write_char(Int::unsafe_to_char(cu))
    } else {
      sb.write_char('_')
    }
  }
  let s = sb.to_string()
  if s.length() > 0 { s } else { "job" }
}

///|
fn current_utc_timestamp() -> String {
  let buf = FixedArray::make(32, b'\x00')
  let n = c_fb_utc_iso8601(buf, 32)
  if n > 0 {
    decode_lossy(buf, n)
  } else {
    "1970-01-01T00:00:00Z"
  }
}

///|
fn exec_subproc(argv : Array[String], timeout_ms : Int64) -> Result[SubprocOutput, String] {
  if argv.length() == 0 {
    return Err("empty argv")
  }
  let blob = encode_nul_argv(argv)
  let cap = 262144
  let out_buf = FixedArray::make(cap, b'\x00')
  let err_buf = FixedArray::make(cap, b'\x00')
  let meta = FixedArray::make(5, 0L)
  let rc = c_fb_exec_argv(
    blob,
    blob.length(),
    argv.length(),
    timeout_ms,
    out_buf,
    cap,
    err_buf,
    cap,
    meta,
  )
  if rc != 0 {
    return Err("fb_exec_argv failed with rc=\{rc}")
  }
  Ok({
    exit_code: meta[0].to_int(),
    stdout: decode_lossy(out_buf, meta[1].to_int()),
    stderr: decode_lossy(err_buf, meta[2].to_int()),
    timed_out: meta[3] != 0L,
    exec_errno: meta[4].to_int(),
  })
}

///|
fn write_text_file(path : String, content : String) -> Result[Unit, String] {
  let pb = @utf8.encode(path)
  let db = @utf8.encode(content)
  if c_fb_write_file(pb, pb.length(), db, db.length()) == 0 {
    Ok(())
  } else {
    Err("failed to write file: \{path}")
  }
}

///|
fn write_bytes_file(path : String, data : Bytes) -> Result[Unit, String] {
  let pb = @utf8.encode(path)
  if c_fb_write_file(pb, pb.length(), data, data.length()) == 0 {
    Ok(())
  } else {
    Err("failed to write file: \{path}")
  }
}

///|
fn read_bytes_file(path : String) -> Result[Bytes, String] {
  let pb = @utf8.encode(path)
  let cap = 1048576
  let buf = FixedArray::make(cap, b'\x00')
  let n = c_fb_read_file(pb, pb.length(), buf, cap)
  if n >= 0 {
    Ok(slice_to_bytes(buf, n))
  } else {
    Err("failed to read file: \{path}")
  }
}

///|
fn read_text_file(path : String) -> Result[String, String] {
  match read_bytes_file(path) {
    Ok(bytes) => Ok(@utf8.decode_lossy(bytes[:]))
    Err(e) => Err(e)
  }
}

///|
fn remove_file_best_effort(path : String) -> Unit {
  let pb = @utf8.encode(path)
  let _ = c_fb_unlink(pb, pb.length())
}

///|
pub fn cleanup_empty_work_dir(dir_path : String) -> Unit {
  let pb = @utf8.encode(dir_path)
  let _ = c_fb_rmdir(pb, pb.length())
}

///|
fn ensure_work_dir(dir_path : String) -> Result[Unit, String] {
  let pb = @utf8.encode(dir_path)
  if c_fb_mkdir_p(pb, pb.length()) == 0 {
    Ok(())
  } else {
    Err("failed to create work_dir: \{dir_path}")
  }
}

///|
pub fn is_tool_available(binary : String) -> Bool {
  if binary.length() == 0 {
    return false
  }
  let pb = @utf8.encode(binary)
  c_fb_file_is_exec(pb, pb.length()) != 0
}

///|
fn fb_host_getenv(name : String) -> String {
  let nb = @utf8.encode(name)
  let buf = FixedArray::make(1024, b'\x00')
  let n = c_fb_getenv(nb, nb.length(), buf, 1024)
  if n <= 0 {
    return ""
  }
  let out = Bytes::makei(n, fn(i) { buf[i] })
  @utf8.decode_lossy(out[:])
}

///|
fn fb_dir_is_writable(dir : String) -> Bool {
  if dir.length() == 0 {
    return false
  }
  let pb = @utf8.encode(dir)
  c_fb_dir_is_writable(pb, pb.length()) != 0
}

///|
/// Return the default scratch work directory `${TMPDIR:-/tmp}/<leaf>`.
/// Never hardcodes `/mnt/ai-scratch`, so unpatched replay runs on any host.
pub fn default_work_dir(leaf : String) -> String {
  let tmpdir = fb_host_getenv("TMPDIR")
  if tmpdir.length() > 0 && fb_dir_is_writable(tmpdir) {
    return join_repo_path(tmpdir, leaf)
  }
  "/tmp/" + leaf
}

///|
/// Return default host `ToolPaths` using `${TMPDIR:-/tmp}/selune-formal-work`.
pub fn default_tool_paths_host() -> ToolPaths {
  {
    ..ToolPaths::default(),
    work_dir: default_work_dir("selune-formal-work"),
  }
}

///|
fn resolve_tool_bin(
  configured : String,
  bare_name : String,
  home_subpath : String,
) -> String {
  if is_tool_available(configured) {
    return configured
  }
  if configured == bare_name {
    let home = fb_host_getenv("HOME")
    if home.length() > 0 && home_subpath.length() > 0 {
      let cand = join_repo_path(home, home_subpath)
      if is_tool_available(cand) {
        return cand
      }
    }
    if bare_name == "clang" {
      let clang_cands : Array[String] = [
        "/usr/bin/clang",
        "clang-23",
        "clang-21",
        "clang-20",
        "clang-19",
        "clang-18",
        "clang-17",
        "/usr/bin/clang-17",
      ]
      for cc in clang_cands {
        if is_tool_available(cc) {
          return cc
        }
      }
    }
  }
  configured
}

///|
/// Convert an elan toolchain spec (e.g. `leanprover/lean4:v4.36.0`) into its
/// installed `$HOME/.elan/toolchains/<slug>/bin/lean` path so default `"lean"`
/// invocations honor `spec/lean-toolchain` instead of ambient PATH Lean drift.
fn resolve_pinned_lean_bin(configured : String) -> String {
  if configured == "lean" && fb_host_getenv("ELAN_TOOLCHAIN").length() == 0 {
    let home = fb_host_getenv("HOME")
    if home.length() > 0 {
      match detect_repo_root(".") {
        Ok(root) => {
          let tc_path = join_repo_path(root, "spec/lean-toolchain")
          match read_text_file_host(tc_path) {
            Ok(raw) => {
              let spec = trim_ascii(raw)
              if spec.length() > 0 {
                let slug = spec
                  .replace_all(old="/", new="--")
                  .replace_all(old=":", new="---")
                let cand = join_repo_path(
                  home,
                  ".elan/toolchains/\{slug}/bin/lean",
                )
                if file_exists_host(cand) && is_tool_available(cand) {
                  return cand
                }
              }
            }
            Err(_) => ()
          }
        }
        Err(_) => ()
      }
    }
  }
  resolve_tool_bin(configured, "lean", ".elan/bin/lean")
}

///|
fn resolve_effective_paths(paths : ToolPaths) -> ToolPaths {
  let eff_work_dir = if is_blank_string(paths.work_dir) {
    default_work_dir("selune-formal-work")
  } else {
    paths.work_dir
  }
  {
    lean_bin: resolve_pinned_lean_bin(paths.lean_bin),
    clang_bin: resolve_tool_bin(paths.clang_bin, "clang", ".local/bin/clang"),
    z3_bin: resolve_tool_bin(paths.z3_bin, "z3", ".local/bin/z3"),
    cvc5_bin: resolve_tool_bin(paths.cvc5_bin, "cvc5", ".local/bin/cvc5"),
    cbmc_bin: resolve_tool_bin(paths.cbmc_bin, "cbmc", ".local/bin/cbmc"),
    work_dir: eff_work_dir,
    timeout_ms: paths.timeout_ms,
  }
}

///|
pub fn file_exists_host(path : String) -> Bool {
  if path.length() == 0 {
    return false
  }
  let pb = @utf8.encode(path)
  c_fb_file_exists(pb, pb.length()) != 0
}

///|
/// Read raw bytes of `path` from disk and return its exact FIPS 180-4 SHA-256
/// (byte-for-byte identical to `sha256sum`). Fails closed if file is absent or unreadable.
pub fn sha256_file_host(path : String) -> Result[String, String] {
  if !file_exists_host(path) {
    return Err("file does not exist on disk: \{path}")
  }
  match read_bytes_file(path) {
    Ok(bytes) => Ok(sha256_bytes_hex(bytes))
    Err(e) => Err(e)
  }
}

///|
fn join_repo_path(repo_root : String, rel_path : String) -> String {
  if repo_root.length() == 0 || repo_root == "." {
    rel_path
  } else if repo_root.code_unit_at(repo_root.length() - 1).to_int() == 47 {
    repo_root + rel_path
  } else {
    repo_root + "/" + rel_path
  }
}

///|
fn parent_dir_of(path : String) -> String {
  let mut last_slash = -1
  for i = 0; i < path.length(); i = i + 1 {
    if path.code_unit_at(i).to_int() == 47 {
      last_slash = i
    }
  }
  if last_slash <= 0 {
    ""
  } else {
    substr_range(path, 0, last_slash)
  }
}

///|
/// Auto-detect repository root containing `libs/formal_bridge/moon.mod` from cwd
/// or ancestors of `hint_path`. Fails closed if not found.
pub fn detect_repo_root(hint_path : String) -> Result[String, String] {
  if file_exists_host("libs/formal_bridge/moon.mod") {
    return Ok(".")
  }
  if file_exists_host("moon.mod") && file_exists_host("fixtures/silverfire_ct_kernels.c") {
    return Ok("../..")
  }
  let mut cur = parent_dir_of(hint_path)
  for _step = 0; _step < 10; _step = _step + 1 {
    if cur.length() == 0 {
      break
    }
    if file_exists_host("\{cur}/libs/formal_bridge/moon.mod") {
      return Ok(cur)
    }
    let next = parent_dir_of(cur)
    if next == cur {
      break
    }
    cur = next
  }
  Err("cannot locate repository root containing libs/formal_bridge/moon.mod (pass --repo-root)")
}

///|
/// Real on-disk receipt bundle verifier (`SOL-07` / `CR-01` / `CR-02`).
/// Reads EVERY `target_path` directly from `<repo_root>/<target_path>` on disk
/// and verifies its independent SHA-256 against `rec.target_sha256` (fail-closed).
pub fn verify_receipt_bundle_on_disk(
  json_text : String,
  repo_root : String,
) -> Result[BundleVerifySummary, String] {
  verify_receipt_bundle_with_hashes(json_text, rel_path => {
    sha256_file_host(join_repo_path(repo_root, rel_path))
  })
}

///|
/// Load and parse an independent checked-in `ReleaseManifest` JSON file from disk.
pub fn load_release_manifest_from_disk(
  manifest_path : String,
) -> Result[ReleaseManifest, String] {
  let content = match read_text_file(manifest_path) {
    Ok(s) => s
    Err(e) => return Err("failed to read release manifest `\{manifest_path}`: \{e}")
  }
  parse_release_manifest_json(content)
}

///|
/// Verify a receipt bundle against BOTH real on-disk SHA-256 hashes AND an
/// independent checked-in `ReleaseManifest` (including `production_sources` pins).
pub fn verify_receipt_bundle_on_disk_with_manifest(
  json_text : String,
  manifest : ReleaseManifest,
  repo_root : String,
) -> Result[BundleVerifySummary, String] {
  verify_receipt_bundle_against_manifest(json_text, manifest, rel_path => {
    sha256_file_host(join_repo_path(repo_root, rel_path))
  })
}

///|
/// Atomically refresh ONLY `production_sources[*].expected_sha256` inside a checked-in
/// `release-manifest.json` from live on-disk production files under `repo_root`.
/// Fixture obligation pins, negative controls, and external probes remain untouched.
pub fn refresh_manifest_production_pins_on_disk(
  manifest_path : String,
  repo_root : String,
) -> Result[Array[ManifestProductionSource], String] {
  let content = match read_text_file(manifest_path) {
    Ok(s) => s
    Err(e) =>
      return Err("failed to read release manifest `\{manifest_path}`: \{e}")
  }
  let (refreshed_json, updated) = match refresh_manifest_production_pins_json(
    content,
    rel_path => sha256_file_host(join_repo_path(repo_root, rel_path)),
  ) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  match write_text_file(manifest_path, refreshed_json) {
    Ok(_) => Ok(updated)
    Err(e) =>
      Err("failed to write refreshed manifest `\{manifest_path}`: \{e}")
  }
}

///|
fn is_real_llvm_ct_refutation_summary(summary : String) -> Bool {
  str_contains(summary, "static=[") ||
  str_contains(summary, "smt=[sat") ||
  str_contains(summary, "secret_dependent_branch") ||
  str_contains(summary, "secret_dependent_memory_address") ||
  str_contains(summary, "variable_time_division")
}

///|
/// Full fail-closed verification + LIVE PROOF REPLAY (`SOL-07`, `CAG-34/36`).
/// 1. Verifies JSON schema, real on-disk SHA-256 of every target, honest L2/L3
///    lattice, and exact 1-to-1 independent `ReleaseManifest` pinning.
/// 2. Re-executes Lean 4 (`#print axioms`) and `clang -O2 -fno-vectorize
///    -fno-slp-vectorize -S -emit-llvm` + `Z3`/`cvc5` LIVE on EVERY manifest
///    positive obligation and negative control on disk.
/// 3. Fails closed if ANY live replayed proof verdict, axiom audit, negative
///    refutation, or host external-tool availability disagrees with the receipt
///    or manifest.
pub fn verify_and_replay_bundle(
  json_text : String,
  manifest : ReleaseManifest,
  repo_root : String,
  paths : ToolPaths,
) -> Result[BundleVerifySummary, String] {
  let base = match verify_receipt_bundle_on_disk_with_manifest(
    json_text,
    manifest,
    repo_root,
  ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let effective_paths = resolve_effective_paths(paths)
  let root_check = match parse_json_strict(json_text) {
    Ok(JObj(m)) => m
    _ => return Err("internal error reparsing verified receipt JSON")
  }
  let pos_arr_check = match obj_get_arr(root_check, "positive_proofs") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let pos_map_check = match parse_bundle_entry_map(pos_arr_check, "positive_proofs") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let allow_tool_drift = fb_host_getenv("SELUNE_ALLOW_TOOL_DRIFT") == "1"
  let mut replayed = 0

  // Live replay of every manifest positive obligation
  for i = 0; i < manifest.positive_obligations.length(); i = i + 1 {
    let ob = manifest.positive_obligations[i]
    match ob.lane {
      LeanBvDecide => {
        if ob.max_evidence_level == L3 && is_blank_string(ob.expected_theorem_type) {
          cleanup_empty_work_dir(effective_paths.work_dir)
          return Err(
            "live replay REJECTED `\{ob.obligation_id}`: Lean L3 obligation missing expected_theorem_type in manifest",
          )
        }
        let (rec, lvl, ax_summary) = if !is_blank_string(ob.expected_theorem_type) {
          run_lean_file_with_expected_type_on_disk(
            ob.obligation_id,
            ob.target_path,
            repo_root,
            ob.target_symbol,
            ob.expected_theorem_type,
            ob.required_property,
            effective_paths,
          )
        } else {
          run_lean_file_on_disk(
            ob.obligation_id,
            ob.target_path,
            repo_root,
            ob.target_symbol,
            ob.required_property,
            effective_paths,
          )
        }
        if !rec.status.is_proved() {
          cleanup_empty_work_dir(effective_paths.work_dir)
          return Err(
            "live replay FAILED for positive Lean obligation `\{ob.obligation_id}`: \{rec.status.canonical_tag()} (\{rec.status.detail()})",
          )
        }
        if !allow_tool_drift {
          match pos_map_check.get(ob.obligation_id) {
            Some(recorded) => {
              let rec_ver = extract_semver_token(recorded.receipt.solver_version)
              let live_ver = extract_semver_token(rec.solver_version)
              if rec_ver.length() > 0 && live_ver.length() > 0 && rec_ver != live_ver {
                cleanup_empty_work_dir(effective_paths.work_dir)
                return Err(
                  "live replay REJECTED `\{ob.obligation_id}`: Lean tool version drift (receipt=\{rec_ver}, live=\{live_ver})",
                )
              }
            }
            None => ()
          }
        }
        if rec.target_sha256 != ob.expected_target_sha256 {
          cleanup_empty_work_dir(effective_paths.work_dir)
          return Err(
            "live replay SHA-256 mismatch for `\{ob.obligation_id}`: got `\{rec.target_sha256}`, expected `\{ob.expected_target_sha256}`",
          )
        }
        if ob.require_zero_custom_axioms {
          if lvl != L3 || !is_valid_kernel_only_axioms_audit(ax_summary) {
            cleanup_empty_work_dir(effective_paths.work_dir)
            return Err(
              "live replay axiom audit FAILED for `\{ob.obligation_id}`: level=\{lvl.canonical_name()}, audit=`\{ax_summary}`",
            )
          }
        }
        replayed = replayed + 1
      }
      LlvmCtSmt => {
        let rec = run_llvm_ct_file_verification(
          ob.obligation_id,
          ob.target_path,
          repo_root,
          ob.target_symbol,
          ob.secret_param_indices,
          ob.required_property,
          ob.solver,
          effective_paths,
        )
        if !rec.status.is_proved() {
          cleanup_empty_work_dir(effective_paths.work_dir)
          return Err(
            "live replay FAILED for positive LLVM-IR CT obligation `\{ob.obligation_id}` (\{ob.solver}): \{rec.status.canonical_tag()} (\{rec.status.detail()})",
          )
        }
        if rec.target_sha256 != ob.expected_target_sha256 {
          cleanup_empty_work_dir(effective_paths.work_dir)
          return Err(
            "live replay SHA-256 mismatch for `\{ob.obligation_id}`: got `\{rec.target_sha256}`, expected `\{ob.expected_target_sha256}`",
          )
        }
        replayed = replayed + 1
      }
      _ => {
        cleanup_empty_work_dir(effective_paths.work_dir)
        return Err(
          "live replay unsupported for positive lane `\{ob.lane.canonical_name()}` (`\{ob.obligation_id}`)",
        )
      }
    }
  }

  // Live replay of every manifest negative control (MUST refute live!)
  for i = 0; i < manifest.negative_controls.length(); i = i + 1 {
    let nc = manifest.negative_controls[i]
    match nc.lane {
      LeanBvDecide => {
        let (rec, _, _) = run_lean_file_on_disk(
          nc.obligation_id,
          nc.target_path,
          repo_root,
          nc.target_symbol,
          nc.required_property,
          effective_paths,
        )
        if !(rec.status is Refuted(_)) || is_blank_string(rec.counterexample_summary) {
          cleanup_empty_work_dir(effective_paths.work_dir)
          return Err(
            "live replay FAILED for negative Lean control `\{nc.obligation_id}`: expected Refuted with counterexample, got \{rec.status.canonical_tag()}",
          )
        }
        replayed = replayed + 1
      }
      LlvmCtSmt => {
        let rec = run_llvm_ct_file_verification(
          nc.obligation_id,
          nc.target_path,
          repo_root,
          nc.target_symbol,
          nc.secret_param_indices,
          nc.required_property,
          nc.solver,
          effective_paths,
        )
        if !(rec.status is Refuted(_)) ||
          is_blank_string(rec.counterexample_summary) ||
          !is_real_llvm_ct_refutation_summary(rec.counterexample_summary) {
          cleanup_empty_work_dir(effective_paths.work_dir)
          return Err(
            "live replay FAILED for negative LLVM-IR CT control `\{nc.obligation_id}` (\{nc.solver}): expected Refuted with real LLVM-IR CT analyzer/SMT counterexample, got \{rec.status.canonical_tag()} (\{rec.counterexample_summary})",
          )
        }
        if rec.target_sha256 != nc.expected_target_sha256 {
          cleanup_empty_work_dir(effective_paths.work_dir)
          return Err(
            "live replay SHA-256 mismatch for negative control `\{nc.obligation_id}`: got `\{rec.target_sha256}`, expected `\{nc.expected_target_sha256}`",
          )
        }
        replayed = replayed + 1
      }
      _ => {
        cleanup_empty_work_dir(effective_paths.work_dir)
        return Err(
          "live replay unsupported for negative control lane `\{nc.lane.canonical_name()}`",
        )
      }
    }
  }

  // Live external-tool availability consistency check (defeats forged `tool_probes.available=true`)
  let root = match parse_json_strict(json_text) {
    Ok(JObj(m)) => m
    _ => return Err("internal error reparsing verified receipt JSON")
  }
  let ext_arr = match obj_get_arr(root, "external_backend_probes") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let ext_map = match parse_bundle_entry_map(ext_arr, "external_backend_probes") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  for i = 0; i < manifest.external_probes.length(); i = i + 1 {
    let ep = manifest.external_probes[i]
    let spec = external_tool_spec(ep.lane)
    let bin_name = match ep.lane {
      Cbmc => effective_paths.cbmc_bin
      _ => spec.default_binary
    }
    let live_avail = is_tool_available(bin_name)
    match ext_map.get(ep.obligation_id) {
      Some(entry) =>
        if !live_avail && entry.receipt.status.is_proved() {
          cleanup_empty_work_dir(effective_paths.work_dir)
          return Err(
            "live replay REJECTED `\{ep.obligation_id}`: receipt claims Proved while `\{bin_name}` is absent on host",
          )
        }
      None => ()
    }
  }

  cleanup_empty_work_dir(effective_paths.work_dir)
  Ok({ ..base, replayed_obligations: replayed })
}

///|
pub fn probe_tool_version(
  binary : String,
  args : Array[String],
  timeout_ms : Int64,
) -> Result[String, String] {
  if !is_tool_available(binary) {
    return Err("tool not found or not executable: \{binary}")
  }
  let argv : Array[String] = [binary]
  for a in args {
    argv.push(a)
  }
  match exec_subproc(argv, timeout_ms) {
    Err(e) => Err(e)
    Ok(res) => {
      if res.exec_errno != 0 {
        return Err("exec failed for \{binary} (errno=\{res.exec_errno})")
      }
      if res.timed_out {
        return Err("version probe timed out for \{binary}")
      }
      if res.exit_code != 0 {
        return Err("version probe for \{binary} exited \{res.exit_code}")
      }
      let line = first_non_empty_line(
        if res.stdout.length() > 0 { res.stdout } else { res.stderr },
      )
      if line.length() > 0 {
        Ok(line)
      } else {
        Err("tool \{binary} returned empty version output")
      }
    }
  }
}

///|
/// Some CryptoLine builds implement -help but no version switch. Keep the
/// executable available only after a recognizable, successful help probe.
fn probe_backend_version(
  backend : ImplProofBackend,
  binary : String,
  args : Array[String],
) -> Result[String, String] {
  let version = probe_tool_version(binary, args, 5000L)
  if backend == CryptoLine && version is Err(_) {
    match probe_tool_version(binary, ["-help"], 5000L) {
      Ok("Usage: cv OPTIONS FILE") => return Ok("unknown")
      _ => ()
    }
  }
  version
}

///|
/// Execute a Lean 4 obligation (with mandatory `#print axioms` audit) from generated
/// source via `paths.lean_bin`.
pub fn run_lean_bv_obligation(
  ob : BvObligation,
  paths : ToolPaths,
) -> ImplProofReceipt {
  let paths = resolve_effective_paths(paths)
  let lean_src = emit_lean_bv_file(ob)
  let target_sha256 = sha256_utf8_hex(lean_src)
  let ts = current_utc_timestamp()
  if !is_tool_available(paths.lean_bin) {
    return tool_unavailable_receipt(
      ob.obligation_id,
      LeanBvDecide,
      ob.target_path,
      target_sha256,
      ob.property_kind,
      "Lean 4 binary not available at \{paths.lean_bin}",
      ts,
    )
  }
  let solver_version = match probe_tool_version(paths.lean_bin, ["--version"], 5000L) {
    Ok(v) => v
    Err(e) =>
      return tool_unavailable_receipt(
        ob.obligation_id,
        LeanBvDecide,
        ob.target_path,
        target_sha256,
        ob.property_kind,
        e,
        ts,
      )
  }
  match ensure_work_dir(paths.work_dir) {
    Err(e) =>
      return {
        obligation_id: ob.obligation_id,
        backend: LeanBvDecide,
        status: ToolUnavailable(e),
        target_path: ob.target_path,
        target_sha256,
        solver_version,
        property_kind: ob.property_kind,
        counterexample_summary: "",
        timestamp_utc: ts,
      }
    Ok(_) => ()
  }
  let pid = c_fb_getpid()
  let seq = next_temp_id()
  let tag = sanitize_filename_tag(ob.theorem_name)
  let lean_path = "\{paths.work_dir}/fb_\{pid}_\{seq}_\{tag}.lean"
  match write_text_file(lean_path, lean_src) {
    Err(e) =>
      return {
        obligation_id: ob.obligation_id,
        backend: LeanBvDecide,
        status: ToolUnavailable(e),
        target_path: ob.target_path,
        target_sha256,
        solver_version,
        property_kind: ob.property_kind,
        counterexample_summary: "",
        timestamp_utc: ts,
      }
    Ok(_) => ()
  }
  let exec_res = exec_subproc([paths.lean_bin, lean_path], paths.timeout_ms)
  remove_file_best_effort(lean_path)
  match exec_res {
    Err(e) =>
      {
        obligation_id: ob.obligation_id,
        backend: LeanBvDecide,
        status: ToolUnavailable(e),
        target_path: ob.target_path,
        target_sha256,
        solver_version,
        property_kind: ob.property_kind,
        counterexample_summary: "",
        timestamp_utc: ts,
      }
    Ok(out) => {
      if out.exec_errno != 0 {
        return tool_unavailable_receipt(
          ob.obligation_id,
          LeanBvDecide,
          ob.target_path,
          target_sha256,
          ob.property_kind,
          "failed to exec lean (errno=\{out.exec_errno})",
          ts,
        )
      }
      let (status, ce, _, _) = parse_lean_output_with_axioms(
        out.exit_code,
        out.timed_out,
        out.stdout,
        out.stderr,
        ob.theorem_name,
      )
      {
        obligation_id: ob.obligation_id,
        backend: LeanBvDecide,
        status,
        target_path: ob.target_path,
        target_sha256,
        solver_version,
        property_kind: ob.property_kind,
        counterexample_summary: ce,
        timestamp_utc: ts,
      }
    }
  }
}

///|
/// Execute Lean 4 directly on a REAL on-disk `.lean` file (`<repo_root>/<target_path>`),
/// bind `target_sha256` to the exact disk bytes, and audit `#print axioms <theorem_name>`.
/// Returns `(receipt, achieved_evidence_level, axioms_audit_summary)`:
///   - `L3` ONLY IF `status == Proved` AND axioms ⊆ `{propext, Classical.choice, Quot.sound}`;
///   - `L2` if `_native.bv_decide.ax_*` was used or if refuted/unavailable.
pub fn run_lean_file_on_disk(
  obligation_id : String,
  target_path : String,
  repo_root : String,
  theorem_name : String,
  property_kind : String,
  paths : ToolPaths,
) -> (ImplProofReceipt, EvidenceLevel, String) {
  let paths = resolve_effective_paths(paths)
  let abs_path = join_repo_path(repo_root, target_path)
  let ts = current_utc_timestamp()
  let disk_sha = match sha256_file_host(abs_path) {
    Ok(h) => h
    Err(e) =>
      return (
        {
          obligation_id,
          backend: LeanBvDecide,
          status: Unsupported("target lean file unreadable: \{e}"),
          target_path,
          target_sha256: "",
          solver_version: "",
          property_kind,
          counterexample_summary: e,
          timestamp_utc: ts,
        },
        L2,
        "missing-target-file",
      )
  }
  if !is_tool_available(paths.lean_bin) {
    return (
      tool_unavailable_receipt(
        obligation_id,
        LeanBvDecide,
        target_path,
        disk_sha,
        property_kind,
        "Lean 4 binary not available at \{paths.lean_bin}",
        ts,
      ),
      L2,
      "tool-unavailable",
    )
  }
  let solver_version = match probe_tool_version(paths.lean_bin, ["--version"], 5000L) {
    Ok(v) => v
    Err(e) =>
      return (
        tool_unavailable_receipt(
          obligation_id,
          LeanBvDecide,
          target_path,
          disk_sha,
          property_kind,
          e,
          ts,
        ),
        L2,
        "tool-unavailable",
      )
  }
  match exec_subproc([paths.lean_bin, abs_path], paths.timeout_ms) {
    Err(e) =>
      (
        tool_unavailable_receipt(
          obligation_id,
          LeanBvDecide,
          target_path,
          disk_sha,
          property_kind,
          e,
          ts,
        ),
        L2,
        "exec-error",
      )
    Ok(out) => {
      if out.exec_errno != 0 {
        return (
          tool_unavailable_receipt(
            obligation_id,
            LeanBvDecide,
            target_path,
            disk_sha,
            property_kind,
            "failed to exec lean (errno=\{out.exec_errno})",
            ts,
          ),
          L2,
          "exec-error",
        )
      }
      let (status, ce, level, audit) = parse_lean_output_with_axioms(
        out.exit_code,
        out.timed_out,
        out.stdout,
        out.stderr,
        theorem_name,
      )
      (
        {
          obligation_id,
          backend: LeanBvDecide,
          status,
          target_path,
          target_sha256: disk_sha,
          solver_version,
          property_kind,
          counterexample_summary: ce,
          timestamp_utc: ts,
        },
        level,
        audit.summary,
      )
    }
  }
}

///|
/// Execute Lean 4 kernel exact-type equivalence + `#print axioms` verification
/// on a REAL on-disk `.lean` file against an independent manifest `expected_theorem_type`.
/// Rejects vacuous/weakened theorem bodies (e.g. `theorem foo : True := trivial`)
/// AND `#exit`/shadowing tricks via an injected Lean 4 kernel type-check harness:
///   `theorem __fb_expected_type_check : (<expected_theorem_type>) := @<theorem_name>`
///   `#print axioms __fb_expected_type_check`
pub fn run_lean_file_with_expected_type_on_disk(
  obligation_id : String,
  target_path : String,
  repo_root : String,
  theorem_name : String,
  expected_theorem_type : String,
  property_kind : String,
  paths : ToolPaths,
) -> (ImplProofReceipt, EvidenceLevel, String) {
  let paths = resolve_effective_paths(paths)
  let abs_path = join_repo_path(repo_root, target_path)
  let ts = current_utc_timestamp()
  if is_blank_string(expected_theorem_type) {
    return (
      {
        obligation_id,
        backend: LeanBvDecide,
        status: Unsupported("missing expected_theorem_type for Lean kernel type check"),
        target_path,
        target_sha256: "",
        solver_version: "",
        property_kind,
        counterexample_summary: "missing expected_theorem_type",
        timestamp_utc: ts,
      },
      L2,
      "missing-expected-theorem-type",
    )
  }
  let disk_sha = match sha256_file_host(abs_path) {
    Ok(h) => h
    Err(e) =>
      return (
        {
          obligation_id,
          backend: LeanBvDecide,
          status: Unsupported("target lean file unreadable: \{e}"),
          target_path,
          target_sha256: "",
          solver_version: "",
          property_kind,
          counterexample_summary: e,
          timestamp_utc: ts,
        },
        L2,
        "missing-target-file",
      )
  }
  let fixture_src = match read_text_file(abs_path) {
    Ok(s) => s
    Err(e) =>
      return (
        {
          obligation_id,
          backend: LeanBvDecide,
          status: Unsupported("target lean file unreadable: \{e}"),
          target_path,
          target_sha256: disk_sha,
          solver_version: "",
          property_kind,
          counterexample_summary: e,
          timestamp_utc: ts,
        },
        L2,
        "missing-target-file",
      )
  }
  if !is_tool_available(paths.lean_bin) {
    return (
      tool_unavailable_receipt(
        obligation_id,
        LeanBvDecide,
        target_path,
        disk_sha,
        property_kind,
        "Lean 4 binary not available at \{paths.lean_bin}",
        ts,
      ),
      L2,
      "tool-unavailable",
    )
  }
  let solver_version = match probe_tool_version(paths.lean_bin, ["--version"], 5000L) {
    Ok(v) => v
    Err(e) =>
      return (
        tool_unavailable_receipt(
          obligation_id,
          LeanBvDecide,
          target_path,
          disk_sha,
          property_kind,
          e,
          ts,
        ),
        L2,
        "tool-unavailable",
      )
  }
  match ensure_work_dir(paths.work_dir) {
    Err(e) =>
      return (
        tool_unavailable_receipt(
          obligation_id,
          LeanBvDecide,
          target_path,
          disk_sha,
          property_kind,
          e,
          ts,
        ),
        L2,
        "workdir-error",
      )
    Ok(_) => ()
  }
  let check_sym = "__fb_expected_type_check"
  let harness_src = fixture_src +
    "\n\ntheorem \{check_sym} : (\{expected_theorem_type}) := @\{theorem_name}\n#print axioms \{check_sym}\n"
  let pid = c_fb_getpid()
  let seq = next_temp_id()
  let tag = sanitize_filename_tag(theorem_name)
  let tmp_path = "\{paths.work_dir}/fb_typecheck_\{pid}_\{seq}_\{tag}.lean"
  match write_text_file(tmp_path, harness_src) {
    Err(e) =>
      return (
        tool_unavailable_receipt(
          obligation_id,
          LeanBvDecide,
          target_path,
          disk_sha,
          property_kind,
          e,
          ts,
        ),
        L2,
        "write-error",
      )
    Ok(_) => ()
  }
  let exec_res = exec_subproc([paths.lean_bin, tmp_path], paths.timeout_ms)
  remove_file_best_effort(tmp_path)
  match exec_res {
    Err(e) =>
      (
        tool_unavailable_receipt(
          obligation_id,
          LeanBvDecide,
          target_path,
          disk_sha,
          property_kind,
          e,
          ts,
        ),
        L2,
        "exec-error",
      )
    Ok(out) => {
      if out.exec_errno != 0 {
        return (
          tool_unavailable_receipt(
            obligation_id,
            LeanBvDecide,
            target_path,
            disk_sha,
            property_kind,
            "failed to exec lean (errno=\{out.exec_errno})",
            ts,
          ),
          L2,
          "exec-error",
        )
      }
      let (status, ce, level, audit) = parse_lean_output_with_axioms(
        out.exit_code,
        out.timed_out,
        out.stdout,
        out.stderr,
        check_sym,
      )
      (
        {
          obligation_id,
          backend: LeanBvDecide,
          status,
          target_path,
          target_sha256: disk_sha,
          solver_version,
          property_kind,
          counterexample_summary: ce,
          timestamp_utc: ts,
        },
        level,
        audit.summary,
      )
    }
  }
}

///|
/// Compile an on-disk C file via `clang -O2 -fno-vectorize -fno-slp-vectorize -S -emit-llvm`.
pub fn compile_c_file_to_llvm_ir(
  c_file_path : String,
  tag : String,
  paths : ToolPaths,
) -> Result[(String, String), String] {
  let paths = resolve_effective_paths(paths)
  if !is_tool_available(paths.clang_bin) {
    return Err("clang binary not available at \{paths.clang_bin}")
  }
  if !file_exists_host(c_file_path) {
    return Err("C source file does not exist on disk: \{c_file_path}")
  }
  let clang_ver = match probe_tool_version(paths.clang_bin, ["--version"], 5000L) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match ensure_work_dir(paths.work_dir) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let pid = c_fb_getpid()
  let seq = next_temp_id()
  let clean_tag = sanitize_filename_tag(tag)
  let ll_path = "\{paths.work_dir}/fb_\{pid}_\{seq}_\{clean_tag}.ll"
  let res = exec_subproc(
    [
      paths.clang_bin,
      "-O2",
      "-fno-vectorize",
      "-fno-slp-vectorize",
      "-S",
      "-emit-llvm",
      c_file_path,
      "-o",
      ll_path,
    ],
    paths.timeout_ms,
  )
  match res {
    Err(e) => {
      remove_file_best_effort(ll_path)
      Err(e)
    }
    Ok(out) => {
      if out.timed_out {
        remove_file_best_effort(ll_path)
        return Err("clang -O2 -S -emit-llvm timed out")
      }
      if out.exit_code != 0 || out.exec_errno != 0 {
        remove_file_best_effort(ll_path)
        let diag = first_non_empty_line(
          if out.stderr.length() > 0 { out.stderr } else { out.stdout },
        )
        return Err("clang failed (exit=\{out.exit_code}): \{diag}")
      }
      let ir_res = read_text_file(ll_path)
      remove_file_best_effort(ll_path)
      match ir_res {
        Ok(ir_text) => Ok((ir_text, clang_ver))
        Err(e) => Err(e)
      }
    }
  }
}

///|
/// Compile an in-memory C source string via `clang -O2 -fno-vectorize -fno-slp-vectorize -S -emit-llvm`.
pub fn compile_c_to_llvm_ir(
  c_source : String,
  tag : String,
  paths : ToolPaths,
) -> Result[(String, String), String] {
  let paths = resolve_effective_paths(paths)
  match ensure_work_dir(paths.work_dir) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let pid = c_fb_getpid()
  let seq = next_temp_id()
  let clean_tag = sanitize_filename_tag(tag)
  let c_path = "\{paths.work_dir}/fb_\{pid}_\{seq}_\{clean_tag}.c"
  match write_text_file(c_path, c_source) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let res = compile_c_file_to_llvm_ir(c_path, tag, paths)
  remove_file_best_effort(c_path)
  res
}

///|
fn probe_argv_version(
  prefix : Array[String],
  timeout_ms : Int64,
) -> Result[String, String] {
  if prefix.length() == 0 {
    return Err("empty command prefix")
  }
  if !is_tool_available(prefix[0]) {
    return Err("tool not found or not executable: \{prefix[0]}")
  }
  let argv : Array[String] = []
  for a in prefix {
    argv.push(a)
  }
  argv.push("--version")
  match exec_subproc(argv, timeout_ms) {
    Err(e) => Err(e)
    Ok(res) => {
      if res.timed_out {
        return Err("version probe timed out for \{prefix[0]}")
      }
      if res.exec_errno != 0 {
        return Err("exec failed for \{prefix[0]} (errno=\{res.exec_errno})")
      }
      if res.exit_code != 0 {
        let diag = first_non_empty_line(
          if res.stderr.length() > 0 { res.stderr } else { res.stdout },
        )
        return Err("\{prefix[0]} --version exited \{res.exit_code}: \{diag}")
      }
      let line = first_non_empty_line(
        if res.stdout.length() > 0 { res.stdout } else { res.stderr },
      )
      if line.length() > 0 {
        Ok(line)
      } else {
        Err("tool \{prefix[0]} returned empty version output")
      }
    }
  }
}

///|
/// Resolve a working `rustc` command prefix + display label + version string.
/// Priority:
///   1. `RUSTC` env override (strict: fails closed if set and unavailable),
///   2. `rustc` on `PATH` (or `$HOME/.cargo/bin/rustc`),
///   3. `rustup run 1.99.1 rustc` when available.
fn resolve_rustc_invocation() -> Result[(Array[String], String, String), String] {
  let env_rustc = fb_host_getenv("RUSTC")
  if !is_blank_string(env_rustc) {
    let prefix = [env_rustc]
    return match probe_argv_version(prefix, 5000L) {
      Ok(ver) => Ok((prefix, env_rustc, ver))
      Err(e) => Err("RUSTC env override `\{env_rustc}` unavailable: \{e}")
    }
  }
  let direct_cands : Array[String] = ["rustc"]
  let home = fb_host_getenv("HOME")
  if home.length() > 0 {
    direct_cands.push(join_repo_path(home, ".cargo/bin/rustc"))
  }
  for cand in direct_cands {
    if is_tool_available(cand) {
      let prefix = [cand]
      match probe_argv_version(prefix, 5000L) {
        Ok(ver) => return Ok((prefix, cand, ver))
        Err(_) => ()
      }
    }
  }
  let rustup_cands : Array[String] = ["rustup"]
  if home.length() > 0 {
    rustup_cands.push(join_repo_path(home, ".cargo/bin/rustup"))
  }
  for rbin in rustup_cands {
    if is_tool_available(rbin) {
      let prefix = [rbin, "run", "1.99.1", "rustc"]
      match probe_argv_version(prefix, 5000L) {
        Ok(ver) => return Ok((prefix, "\{rbin} run 1.99.1 rustc", ver))
        Err(_) => ()
      }
    }
  }
  Err("rustc unavailable on PATH, ~/.cargo/bin/rustc, and `rustup run 1.99.1 rustc`")
}

///|
fn fb_rs_is_ident_start(c : Int) -> Bool {
  (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95
}

///|
fn fb_rs_is_ident_char(c : Int) -> Bool {
  fb_rs_is_ident_start(c) || (c >= 48 && c <= 57)
}

///|
fn fb_rs_is_ws(c : Int) -> Bool {
  c == 32 || c == 9 || c == 10 || c == 13
}

///|
fn fb_rs_strip_comments_and_strings(content : String) -> String {
  let n = content.length()
  let sb = StringBuilder(capacity=n)
  let mut i = 0
  while i < n {
    let c = content.code_unit_at(i).to_int()
    if c == 10 {
      sb.write_char('\n')
      i = i + 1
      continue
    }
    // Line comment `//...`
    if c == 47 && i + 1 < n && content.code_unit_at(i + 1).to_int() == 47 {
      while i < n && content.code_unit_at(i).to_int() != 10 {
        sb.write_char(' ')
        i = i + 1
      }
      continue
    }
    // Nested block comment `/* ... */`
    if c == 47 && i + 1 < n && content.code_unit_at(i + 1).to_int() == 42 {
      let mut depth = 1
      sb.write_char(' ')
      sb.write_char(' ')
      i = i + 2
      while i < n && depth > 0 {
        let cc = content.code_unit_at(i).to_int()
        if cc == 47 && i + 1 < n && content.code_unit_at(i + 1).to_int() == 42 {
          depth = depth + 1
          sb.write_char(' ')
          sb.write_char(' ')
          i = i + 2
        } else if cc == 42 && i + 1 < n && content.code_unit_at(i + 1).to_int() == 47 {
          depth = depth - 1
          sb.write_char(' ')
          sb.write_char(' ')
          i = i + 2
        } else {
          sb.write_char(if cc == 10 { '\n' } else { ' ' })
          i = i + 1
        }
      }
      continue
    }
    // Raw string literal: `r"..."`, `r#"..."#`, `br#"..."#`, `cr#"..."#`
    if c == 114 || c == 98 || c == 99 {
      let prev_ok = i == 0 || !fb_rs_is_ident_char(content.code_unit_at(i - 1).to_int())
      if prev_ok {
        let r_pos = if c == 114 {
          i
        } else if i + 1 < n && content.code_unit_at(i + 1).to_int() == 114 {
          i + 1
        } else {
          -1
        }
        if r_pos >= 0 {
          let mut k = r_pos + 1
          let mut hashes = 0
          while k < n && content.code_unit_at(k).to_int() == 35 {
            k = k + 1
            hashes = hashes + 1
          }
          if k < n && content.code_unit_at(k).to_int() == 34 {
            while i <= k {
              sb.write_char(' ')
              i = i + 1
            }
            while i < n {
              let cc = content.code_unit_at(i).to_int()
              if cc == 34 {
                let mut matched = i + hashes < n
                if matched {
                  for h = 1; h <= hashes; h = h + 1 {
                    if content.code_unit_at(i + h).to_int() != 35 {
                      matched = false
                      break
                    }
                  }
                }
                if matched {
                  for _h = 0; _h <= hashes; _h = _h + 1 {
                    sb.write_char(' ')
                  }
                  i = i + 1 + hashes
                  break
                } else {
                  sb.write_char(' ')
                  i = i + 1
                }
              } else {
                sb.write_char(if cc == 10 { '\n' } else { ' ' })
                i = i + 1
              }
            }
            continue
          }
        }
      }
    }
    // Double-quoted string literal `"..."`
    if c == 34 {
      sb.write_char(' ')
      i = i + 1
      while i < n {
        let cc = content.code_unit_at(i).to_int()
        if cc == 92 && i + 1 < n {
          sb.write_char(' ')
          let nxt = content.code_unit_at(i + 1).to_int()
          sb.write_char(if nxt == 10 { '\n' } else { ' ' })
          i = i + 2
        } else if cc == 34 {
          sb.write_char(' ')
          i = i + 1
          break
        } else {
          sb.write_char(if cc == 10 { '\n' } else { ' ' })
          i = i + 1
        }
      }
      continue
    }
    // Char literal `'x'`, `'\n'`, `'\''`, preserving lifetimes `'a`
    if c == 39 {
      if i + 1 < n && content.code_unit_at(i + 1).to_int() == 92 {
        sb.write_char(' ')
        i = i + 1
        while i < n {
          let cc = content.code_unit_at(i).to_int()
          if cc == 92 && i + 1 < n {
            sb.write_char(' ')
            let nxt = content.code_unit_at(i + 1).to_int()
            sb.write_char(if nxt == 10 { '\n' } else { ' ' })
            i = i + 2
          } else if cc == 39 {
            sb.write_char(' ')
            i = i + 1
            break
          } else if cc == 10 {
            sb.write_char('\n')
            i = i + 1
            break
          } else {
            sb.write_char(' ')
            i = i + 1
          }
        }
        continue
      } else if i + 2 < n &&
        content.code_unit_at(i + 1).to_int() != 10 &&
        content.code_unit_at(i + 1).to_int() != 39 &&
        content.code_unit_at(i + 2).to_int() == 39 {
        sb.write_char(' ')
        sb.write_char(' ')
        sb.write_char(' ')
        i = i + 3
        continue
      } else if i + 3 < n &&
        content.code_unit_at(i + 1).to_int() >= 0xD800 &&
        content.code_unit_at(i + 1).to_int() <= 0xDBFF &&
        content.code_unit_at(i + 3).to_int() == 39 {
        sb.write_char(' ')
        sb.write_char(' ')
        sb.write_char(' ')
        sb.write_char(' ')
        i = i + 4
        continue
      }
    }
    sb.write_char(Int::unsafe_to_char(c))
    i = i + 1
  }
  sb.to_string()
}

///|
fn fb_rs_skip_ws(s : String, start : Int, end : Int) -> Int {
  let mut i = start
  while i < end && fb_rs_is_ws(s.code_unit_at(i).to_int()) {
    i = i + 1
  }
  i
}

///|
fn fb_rs_read_ident(s : String, start : Int, end : Int) -> (String, Int) {
  if start >= end || !fb_rs_is_ident_start(s.code_unit_at(start).to_int()) {
    return ("", start)
  }
  let mut i = start + 1
  while i < end && fb_rs_is_ident_char(s.code_unit_at(i).to_int()) {
    i = i + 1
  }
  (substr_range(s, start, i), i)
}

///|
fn fb_rs_read_norm_ident(s : String, start : Int, end : Int) -> (String, Bool, Int) {
  let (w, next_i) = fb_rs_read_ident(s, start, end)
  if w == "r" &&
    next_i + 1 < end &&
    s.code_unit_at(next_i).to_int() == 35 &&
    fb_rs_is_ident_start(s.code_unit_at(next_i + 1).to_int()) {
    let (raw_w, after_raw) = fb_rs_read_ident(s, next_i + 1, end)
    if raw_w.length() > 0 {
      return (raw_w, true, after_raw)
    }
  }
  (w, false, next_i)
}

///|
/// Fail-closed pre-filter ensuring a single hashed `.rs` file cannot pull in unhashed
/// external files or ambient environment values via `include`, `include_str`,
/// `include_bytes`, `env`, `option_env` (including raw `r#...` and uninvoked aliases),
/// `#[path ...]`, or out-of-line `mod <ident>;`. Compiler `dep-info` verification
/// enforces the hard closure guarantee even against macro-synthesized bypasses.
fn check_rust_source_self_contained(rs_source : String) -> Result[Unit, String] {
  let stripped = fb_rs_strip_comments_and_strings(rs_source)
  let n = stripped.length()
  let mut i = 0
  while i < n {
    let c = stripped.code_unit_at(i).to_int()
    // Check outer/inner attributes `#[...]` / `#![...]` for `path` (including `r#path`)
    if c == 35 {
      let mut j = i + 1
      if j < n && stripped.code_unit_at(j).to_int() == 33 {
        j = j + 1
      }
      j = fb_rs_skip_ws(stripped, j, n)
      if j < n && stripped.code_unit_at(j).to_int() == 91 {
        let mut depth = 1
        let mut k = j + 1
        let first_attr = fb_rs_skip_ws(stripped, k, n)
        let (first_w, _, _) = fb_rs_read_norm_ident(stripped, first_attr, n)
        if first_w == "path" {
          return Err("disallowed Rust `#[path ...]` attribute breaks single-file hash binding")
        }
        while k < n && depth > 0 {
          let cc = stripped.code_unit_at(k).to_int()
          if cc == 91 {
            depth = depth + 1
            k = k + 1
          } else if cc == 93 {
            depth = depth - 1
            k = k + 1
          } else if fb_rs_is_ident_start(cc) {
            let (aw, _, next_k) = fb_rs_read_norm_ident(stripped, k, n)
            if aw == "path" {
              let eq_pos = fb_rs_skip_ws(stripped, next_k, n)
              if eq_pos < n && stripped.code_unit_at(eq_pos).to_int() == 61 {
                return Err("disallowed Rust `#[... path = ...]` attribute breaks single-file hash binding")
              }
            }
            k = next_k
          } else {
            k = k + 1
          }
        }
        i = k
        continue
      }
      i = i + 1
      continue
    }
    if fb_rs_is_ident_start(c) {
      let (w, is_raw, next_i) = fb_rs_read_norm_ident(stripped, i, n)
      if w == "include" ||
        w == "include_str" ||
        w == "include_bytes" ||
        w == "env" ||
        w == "option_env" {
        return Err(
          "disallowed Rust external-file/env identifier `\{w}` breaks single-file hash binding",
        )
      } else if !is_raw && w == "mod" {
        let mut j = fb_rs_skip_ws(stripped, next_i, n)
        let (mod_name, _, after_name) = fb_rs_read_norm_ident(stripped, j, n)
        j = fb_rs_skip_ws(stripped, after_name, n)
        if mod_name.length() > 0 && j < n && stripped.code_unit_at(j).to_int() == 59 {
          return Err(
            "disallowed out-of-line Rust module `mod \{mod_name};` breaks single-file hash binding",
          )
        }
      }
      i = next_i
      continue
    }
    i = i + 1
  }
  Ok(())
}

///|
fn fb_dep_unfold_continuations(text : String) -> String {
  let n = text.length()
  let sb = StringBuilder(capacity=n)
  let mut i = 0
  while i < n {
    let c = text.code_unit_at(i).to_int()
    if c == 92 && i + 1 < n {
      let nxt = text.code_unit_at(i + 1).to_int()
      if nxt == 10 {
        sb.write_char(' ')
        i = i + 2
        continue
      } else if nxt == 13 && i + 2 < n && text.code_unit_at(i + 2).to_int() == 10 {
        sb.write_char(' ')
        i = i + 3
        continue
      }
    }
    sb.write_char(Int::unsafe_to_char(c))
    i = i + 1
  }
  sb.to_string()
}

///|
fn fb_dep_find_colon(line : String) -> Int {
  let n = line.length()
  let mut i = 0
  while i < n {
    let c = line.code_unit_at(i).to_int()
    if c == 92 && i + 1 < n {
      i = i + 2
    } else if c == 58 {
      return i
    } else {
      i = i + 1
    }
  }
  -1
}

///|
fn fb_dep_split_tokens(s : String) -> Array[String] {
  let out : Array[String] = []
  let n = s.length()
  let mut i = 0
  while i < n {
    while i < n {
      let c = s.code_unit_at(i).to_int()
      if c == 32 || c == 9 || c == 13 {
        i = i + 1
      } else {
        break
      }
    }
    if i >= n {
      break
    }
    let sb = StringBuilder(capacity=64)
    while i < n {
      let c = s.code_unit_at(i).to_int()
      if c == 32 || c == 9 || c == 13 {
        break
      } else if c == 92 && i + 1 < n {
        let nxt = s.code_unit_at(i + 1).to_int()
        if nxt == 32 || nxt == 58 || nxt == 35 || nxt == 92 {
          sb.write_char(Int::unsafe_to_char(nxt))
          i = i + 2
        } else {
          sb.write_char('\\')
          i = i + 1
        }
      } else if c == 36 && i + 1 < n && s.code_unit_at(i + 1).to_int() == 36 {
        sb.write_char('$')
        i = i + 2
      } else {
        sb.write_char(Int::unsafe_to_char(c))
        i = i + 1
      }
    }
    let tok = sb.to_string()
    if tok.length() > 0 {
      out.push(tok)
    }
  }
  out
}

///|
/// Strictly verify `rustc --emit=llvm-ir,dep-info` dependency closure (`.d` file).
/// Fails closed if:
///   - dep-info is empty or contains any `# env-dep:` / `# ...` directive,
///   - any rule line is malformed or references a target other than the emitted
///     `.ll` / `.d` artifacts or the single pinned `kernel.rs`,
///   - any artifact rule has an empty dep list or depends on any path other than
///     exact `expected_rs_path`,
///   - required `.ll` or `.d` artifact dependency rules are absent.
fn verify_rustc_dep_info(
  dep_text : String,
  expected_rs_path : String,
  expected_ll_path : String,
  expected_d_path : String,
) -> Result[Unit, String] {
  if is_blank_string(dep_text) {
    return Err("rustc dep-info file is empty")
  }
  let unfolded = fb_dep_unfold_continuations(dep_text)
  let lines = split_lines(unfolded)
  let mut saw_ll_rule = false
  let mut saw_d_rule = false
  let mut rule_count = 0
  for raw_line in lines {
    let trimmed = trim_ascii(raw_line)
    if trimmed.length() == 0 {
      continue
    }
    if trimmed.code_unit_at(0).to_int() == 35 {
      if str_contains(trimmed, "env-dep:") {
        return Err(
          "rustc dep-info declares disallowed ambient environment dependency",
        )
      }
      return Err("rustc dep-info contains disallowed comment/directive")
    }
    let colon = fb_dep_find_colon(trimmed)
    if colon < 0 {
      return Err("malformed rustc dep-info line (missing ':'): \{trimmed}")
    }
    let target_toks = fb_dep_split_tokens(substr_range(trimmed, 0, colon))
    if target_toks.length() != 1 {
      return Err("malformed rustc dep-info target in rule: \{trimmed}")
    }
    let target = target_toks[0]
    let deps = fb_dep_split_tokens(substr_range(trimmed, colon + 1, trimmed.length()))
    rule_count = rule_count + 1
    if target == expected_ll_path || target == expected_d_path {
      if deps.length() == 0 {
        return Err("rustc dep-info rule for `\{target}` has empty dependency list")
      }
      for dep in deps {
        if dep != expected_rs_path {
          return Err(
            "rustc dep-info dependency `\{dep}` is outside single hashed source `\{expected_rs_path}`",
          )
        }
      }
      if target == expected_ll_path {
        saw_ll_rule = true
      } else {
        saw_d_rule = true
      }
    } else if target == expected_rs_path {
      for dep in deps {
        if dep != expected_rs_path {
          return Err(
            "rustc dep-info source rule depends on external file `\{dep}`",
          )
        }
      }
    } else {
      return Err(
        "rustc dep-info references unauthorized file/target `\{target}` outside single hashed source `\{expected_rs_path}`",
      )
    }
  }
  if rule_count == 0 || !saw_ll_rule || !saw_d_rule {
    return Err(
      "rustc dep-info missing required artifact dependency rules for `\{expected_ll_path}` and `\{expected_d_path}`",
    )
  }
  Ok(())
}

///|
/// Invoke `rustc --edition=2024 --crate-type=lib --crate-name=fb_ct_kernel --emit=llvm-ir,dep-info`
/// inside a fresh isolated temp directory and enforce compiler-emitted `dep-info` closure
/// (`fb_ct_kernel.d` MUST prove ONLY `<iso_dir>/kernel.rs` was read and zero `# env-dep:` exist).
fn compile_rust_bytes_via_rustc_checked(
  rs_bytes : Bytes,
  tag : String,
  paths : ToolPaths,
) -> Result[(String, String), String] {
  let paths = resolve_effective_paths(paths)
  let (rustc_prefix, _, rustc_ver) = match resolve_rustc_invocation() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let pid = c_fb_getpid()
  let seq = next_temp_id()
  let clean_tag = sanitize_filename_tag(tag)
  let iso_dir = join_repo_path(paths.work_dir, "fb_rs_\{pid}_\{seq}_\{clean_tag}")
  match ensure_work_dir(iso_dir) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let rs_path = join_repo_path(iso_dir, "kernel.rs")
  let ll_path = join_repo_path(iso_dir, "fb_ct_kernel.ll")
  let dep_path = join_repo_path(iso_dir, "fb_ct_kernel.d")
  match write_bytes_file(rs_path, rs_bytes) {
    Err(e) => {
      cleanup_empty_work_dir(iso_dir)
      return Err(e)
    }
    Ok(_) => ()
  }
  let argv : Array[String] = []
  for a in rustc_prefix {
    argv.push(a)
  }
  argv.push("--edition=2024")
  argv.push("--crate-type=lib")
  argv.push("--crate-name=fb_ct_kernel")
  argv.push("--emit=llvm-ir,dep-info")
  argv.push("-C")
  argv.push("opt-level=2")
  argv.push("-C")
  argv.push("target-feature=-avx2,-avx,-sse4.2")
  argv.push(rs_path)
  argv.push("--out-dir")
  argv.push(iso_dir)
  let res = exec_subproc(argv, paths.timeout_ms)
  remove_file_best_effort(rs_path)
  match res {
    Err(e) => {
      remove_file_best_effort(ll_path)
      remove_file_best_effort(dep_path)
      cleanup_empty_work_dir(iso_dir)
      Err(e)
    }
    Ok(out) => {
      if out.timed_out {
        remove_file_best_effort(ll_path)
        remove_file_best_effort(dep_path)
        cleanup_empty_work_dir(iso_dir)
        return Err("rustc --emit=llvm-ir,dep-info timed out")
      }
      if out.exit_code != 0 || out.exec_errno != 0 {
        remove_file_best_effort(ll_path)
        remove_file_best_effort(dep_path)
        cleanup_empty_work_dir(iso_dir)
        let diag = first_non_empty_line(
          if out.stderr.length() > 0 { out.stderr } else { out.stdout },
        )
        return Err("rustc failed (exit=\{out.exit_code}): \{diag}")
      }
      let dep_res = read_text_file(dep_path)
      remove_file_best_effort(dep_path)
      match dep_res {
        Err(e) => {
          remove_file_best_effort(ll_path)
          cleanup_empty_work_dir(iso_dir)
          return Err("rustc dep-info missing or unreadable: \{e}")
        }
        Ok(dep_text) =>
          match verify_rustc_dep_info(dep_text, rs_path, ll_path, dep_path) {
            Err(e) => {
              remove_file_best_effort(ll_path)
              cleanup_empty_work_dir(iso_dir)
              return Err(e)
            }
            Ok(_) => ()
          }
      }
      let ir_res = read_text_file(ll_path)
      remove_file_best_effort(ll_path)
      cleanup_empty_work_dir(iso_dir)
      match ir_res {
        Ok(ir_text) => Ok((ir_text, "\{rustc_ver} (edition=2024)"))
        Err(e) => Err(e)
      }
    }
  }
}

///|
/// Compile exact pinned Rust source bytes inside a fresh isolated temp directory
/// (zero sibling files) via
/// `rustc --edition=2024 --crate-type=lib --emit=llvm-ir,dep-info -C opt-level=2 -C target-feature=-avx2,-avx,-sse4.2`.
/// Runs both the fast source pre-filter AND compiler-enforced `dep-info` closure verification.
fn compile_rust_bytes_to_llvm_ir(
  rs_bytes : Bytes,
  tag : String,
  paths : ToolPaths,
) -> Result[(String, String), String] {
  let rs_text = @utf8.decode_lossy(rs_bytes[:])
  match check_rust_source_self_contained(rs_text) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  compile_rust_bytes_via_rustc_checked(rs_bytes, tag, paths)
}

///|
/// Compile an on-disk Rust file via
/// `rustc --edition=2024 --crate-type=lib --emit=llvm-ir -C opt-level=2 -C target-feature=-avx2,-avx,-sse4.2`.
/// Reads bytes once and compiles inside a fresh isolated temp directory (no sibling files).
/// Respects `RUSTC` env override, `rustc` on PATH, or `rustup run 1.99.1 rustc`.
pub fn compile_rust_file_to_llvm_ir(
  rs_file_path : String,
  tag : String,
  paths : ToolPaths,
) -> Result[(String, String), String] {
  let raw_bytes = match read_bytes_file(rs_file_path) {
    Ok(b) => b
    Err(e) => return Err("Rust source file unreadable: \{e}")
  }
  compile_rust_bytes_to_llvm_ir(raw_bytes, tag, paths)
}

///|
/// Compile an in-memory Rust source string via
/// `rustc --edition=2024 --crate-type=lib --emit=llvm-ir -C opt-level=2 -C target-feature=-avx2,-avx,-sse4.2`.
pub fn compile_rust_to_llvm_ir(
  rs_source : String,
  tag : String,
  paths : ToolPaths,
) -> Result[(String, String), String] {
  compile_rust_bytes_to_llvm_ir(@utf8.encode(rs_source), tag, paths)
}

///|
fn resolve_smt_binary(solver_name : String, paths : ToolPaths) -> String {
  let eff = resolve_effective_paths(paths)
  if solver_name == "cvc5" {
    eff.cvc5_bin
  } else if solver_name == "z3" {
    eff.z3_bin
  } else {
    solver_name
  }
}

///|
fn summarize_ct_violations(violations : Array[CtViolation]) -> String {
  let sb = StringBuilder(capacity=256)
  for i = 0; i < violations.length(); i = i + 1 {
    if i > 0 {
      sb.write_string("; ")
    }
    let v = violations[i]
    sb.write_string("[")
    sb.write_string(v.kind.canonical_name())
    sb.write_string("@")
    sb.write_string(v.block_label)
    sb.write_string("] ")
    sb.write_string(v.detail)
  }
  sb.to_string()
}

///|
fn summarize_unsupported_reasons(reasons : Array[String]) -> String {
  let sb = StringBuilder(capacity=256)
  for i = 0; i < reasons.length(); i = i + 1 {
    if i > 0 {
      sb.write_string("; ")
    }
    sb.write_string(reasons[i])
  }
  sb.to_string()
}

///|
/// Verify constant-time security of `@fn_name` inside `ir_text` using our strictly
/// fail-closed closed-subset LLVM-IR analyzer + live `z3`/`cvc5` `QF_BV` solver.
///
/// Priority order (sound, strictly fail-closed):
///   1. Definite static CT violations (or SMT `sat`) => `Refuted` (with witness),
///   2. Any construct outside closed subset (`unsupported_reasons` non-empty,
///      missing/garbage/empty IR, empty/out-of-range secrets, opaque calls,
///      indirectbr, secret store/aliasing, cyclic phi) => `Unsupported` (NEVER `Proved`),
///   3. `Proved` ONLY IF closed-subset clean AND live SMT solver exits 0 with `unsat`.
pub fn run_llvm_ct_verification(
  obligation_id : String,
  ir_text : String,
  target_path : String,
  fn_name : String,
  secret_param_indices : Array[Int],
  solver_name : String,
  paths : ToolPaths,
) -> ImplProofReceipt {
  let paths = resolve_effective_paths(paths)
  let target_sha256 = sha256_utf8_hex(ir_text)
  let ts = current_utc_timestamp()
  let property_kind = "llvm_ir_relational_ct_kernel_model"
  let solver_bin = resolve_smt_binary(solver_name, paths)
  if !is_tool_available(solver_bin) {
    return tool_unavailable_receipt(
      obligation_id,
      LlvmCtSmt,
      target_path,
      target_sha256,
      property_kind,
      "SMT solver `\{solver_name}` not available at \{solver_bin}",
      ts,
    )
  }
  let solver_version = match probe_tool_version(solver_bin, ["--version"], 5000L) {
    Ok(v) => v
    Err(e) =>
      return tool_unavailable_receipt(
        obligation_id,
        LlvmCtSmt,
        target_path,
        target_sha256,
        property_kind,
        e,
        ts,
      )
  }
  let analysis = analyze_llvm_ir_ct(ir_text, fn_name, secret_param_indices)
  if !analysis.found {
    return {
      obligation_id,
      backend: LlvmCtSmt,
      status: Unsupported(analysis.parse_error),
      target_path,
      target_sha256,
      solver_version,
      property_kind,
      counterexample_summary: analysis.parse_error,
      timestamp_utc: ts,
    }
  }
  let has_static_leaks = analysis.violations.length() > 0
  let has_unsupported = analysis.unsupported_reasons.length() > 0

  // Fail closed immediately as Unsupported whenever no concrete leak is present and IR is outside closed subset
  if !has_static_leaks && has_unsupported {
    let unsup_summary = summarize_unsupported_reasons(analysis.unsupported_reasons)
    return {
      obligation_id,
      backend: LlvmCtSmt,
      status: Unsupported(unsup_summary),
      target_path,
      target_sha256,
      solver_version,
      property_kind,
      counterexample_summary: unsup_summary,
      timestamp_utc: ts,
    }
  }
  if analysis.smt2_query.length() == 0 {
    let static_summary = summarize_ct_violations(analysis.violations)
    return {
      obligation_id,
      backend: LlvmCtSmt,
      status: Refuted("static LLVM-IR CT leaks: \{static_summary}"),
      target_path,
      target_sha256,
      solver_version,
      property_kind,
      counterexample_summary: static_summary,
      timestamp_utc: ts,
    }
  }

  match ensure_work_dir(paths.work_dir) {
    Err(e) =>
      return tool_unavailable_receipt(
        obligation_id,
        LlvmCtSmt,
        target_path,
        target_sha256,
        property_kind,
        e,
        ts,
      )
    Ok(_) => ()
  }
  let pid = c_fb_getpid()
  let seq = next_temp_id()
  let tag = sanitize_filename_tag(fn_name)
  let smt_path = "\{paths.work_dir}/fb_\{pid}_\{seq}_\{tag}.smt2"
  match write_text_file(smt_path, analysis.smt2_query) {
    Err(e) =>
      return tool_unavailable_receipt(
        obligation_id,
        LlvmCtSmt,
        target_path,
        target_sha256,
        property_kind,
        e,
        ts,
      )
    Ok(_) => ()
  }
  let smt_res = exec_subproc([solver_bin, smt_path], paths.timeout_ms)
  remove_file_best_effort(smt_path)
  let (smt_status, smt_ce) = match smt_res {
    Err(e) =>
      return tool_unavailable_receipt(
        obligation_id,
        LlvmCtSmt,
        target_path,
        target_sha256,
        property_kind,
        e,
        ts,
      )
    Ok(out) => {
      if out.exec_errno != 0 {
        return tool_unavailable_receipt(
          obligation_id,
          LlvmCtSmt,
          target_path,
          target_sha256,
          property_kind,
          "failed to exec \{solver_bin} (errno=\{out.exec_errno})",
          ts,
        )
      }
      parse_smt_solver_output(out.exit_code, out.timed_out, out.stdout, out.stderr)
    }
  }

  let mut rich_smt_ce = smt_ce
  match smt_status {
    Refuted(_) => {
      let model_path = "\{paths.work_dir}/fb_\{pid}_\{seq}_\{tag}_model.smt2"
      let model_query = emit_ct_qf_bv_smt2_with_model(analysis.smt2_query)
      match write_text_file(model_path, model_query) {
        Ok(_) => {
          match exec_subproc([solver_bin, model_path], paths.timeout_ms) {
            Ok(mout) => {
              let (_, mce) = parse_smt_solver_output(
                mout.exit_code,
                mout.timed_out,
                mout.stdout,
                mout.stderr,
              )
              if mce.length() > 0 {
                rich_smt_ce = mce
              }
            }
            Err(_) => ()
          }
          remove_file_best_effort(model_path)
        }
        Err(_) => ()
      }
    }
    _ => ()
  }

  let static_summary = if has_static_leaks {
    summarize_ct_violations(analysis.violations)
  } else {
    ""
  }
  match smt_status {
    Proved =>
      if analysis.is_clean() {
        {
          obligation_id,
          backend: LlvmCtSmt,
          status: Proved,
          target_path,
          target_sha256,
          solver_version,
          property_kind,
          counterexample_summary: "",
          timestamp_utc: ts,
        }
      } else if has_static_leaks {
        {
          obligation_id,
          backend: LlvmCtSmt,
          status: Refuted("static LLVM-IR CT leaks: \{static_summary}"),
          target_path,
          target_sha256,
          solver_version,
          property_kind,
          counterexample_summary: static_summary,
          timestamp_utc: ts,
        }
      } else {
        let unsup = summarize_unsupported_reasons(analysis.unsupported_reasons)
        {
          obligation_id,
          backend: LlvmCtSmt,
          status: Unsupported(unsup),
          target_path,
          target_sha256,
          solver_version,
          property_kind,
          counterexample_summary: unsup,
          timestamp_utc: ts,
        }
      }
    Refuted(reason) => {
      let combined_ce = if has_static_leaks {
        "static=[\{static_summary}] | smt=[\{rich_smt_ce}]"
      } else {
        rich_smt_ce
      }
      {
        obligation_id,
        backend: LlvmCtSmt,
        status: Refuted(
          if has_static_leaks {
            "CT violations detected: \{static_summary}"
          } else {
            reason
          },
        ),
        target_path,
        target_sha256,
        solver_version,
        property_kind,
        counterexample_summary: combined_ce,
        timestamp_utc: ts,
      }
    }
    Unsupported(reason) =>
      {
        obligation_id,
        backend: LlvmCtSmt,
        status: Unsupported(reason),
        target_path,
        target_sha256,
        solver_version,
        property_kind,
        counterexample_summary: reason,
        timestamp_utc: ts,
      }
    BudgetExceeded(reason) =>
      {
        obligation_id,
        backend: LlvmCtSmt,
        status: BudgetExceeded(reason),
        target_path,
        target_sha256,
        solver_version,
        property_kind,
        counterexample_summary: static_summary,
        timestamp_utc: ts,
      }
    ToolUnavailable(reason) =>
      tool_unavailable_receipt(
        obligation_id,
        LlvmCtSmt,
        target_path,
        target_sha256,
        property_kind,
        reason,
        ts,
      )
  }
}

///|
/// End-to-end verification of a REAL on-disk C file (`<repo_root>/<target_path>`)
/// through `clang -O2 -fno-vectorize -fno-slp-vectorize -S -emit-llvm` + fail-closed
/// LLVM-IR CT analyzer + live `Z3`/`cvc5`. Binds `target_sha256` to the exact disk file.
pub fn run_c_file_ct_verification(
  obligation_id : String,
  target_path : String,
  repo_root : String,
  fn_name : String,
  secret_param_indices : Array[Int],
  property_kind : String,
  solver_name : String,
  paths : ToolPaths,
) -> ImplProofReceipt {
  let abs_path = join_repo_path(repo_root, target_path)
  let ts = current_utc_timestamp()
  let disk_sha = match sha256_file_host(abs_path) {
    Ok(h) => h
    Err(e) =>
      return {
        obligation_id,
        backend: LlvmCtSmt,
        status: Unsupported("target C file unreadable: \{e}"),
        target_path,
        target_sha256: "",
        solver_version: "",
        property_kind,
        counterexample_summary: e,
        timestamp_utc: ts,
      }
  }
  let solver_bin = resolve_smt_binary(solver_name, paths)
  if !is_tool_available(paths.clang_bin) {
    return tool_unavailable_receipt(
      obligation_id,
      LlvmCtSmt,
      target_path,
      disk_sha,
      property_kind,
      "clang binary not available at \{paths.clang_bin}",
      ts,
    )
  }
  if !is_tool_available(solver_bin) {
    return tool_unavailable_receipt(
      obligation_id,
      LlvmCtSmt,
      target_path,
      disk_sha,
      property_kind,
      "SMT solver `\{solver_name}` not available at \{solver_bin}",
      ts,
    )
  }
  match compile_c_file_to_llvm_ir(abs_path, fn_name, paths) {
    Err(e) =>
      {
        obligation_id,
        backend: LlvmCtSmt,
        status: Unsupported("C to LLVM-IR compilation failed: \{e}"),
        target_path,
        target_sha256: disk_sha,
        solver_version: paths.clang_bin,
        property_kind,
        counterexample_summary: e,
        timestamp_utc: ts,
      }
    Ok((ir_text, clang_ver)) => {
      let ir_receipt = run_llvm_ct_verification(
        obligation_id,
        ir_text,
        target_path,
        fn_name,
        secret_param_indices,
        solver_name,
        paths,
      )
      let combined_ver = if ir_receipt.solver_version.length() > 0 {
        "\{clang_ver} + \{ir_receipt.solver_version}"
      } else {
        ""
      }
      {
        obligation_id: ir_receipt.obligation_id,
        backend: ir_receipt.backend,
        status: ir_receipt.status,
        target_path,
        target_sha256: disk_sha,
        solver_version: combined_ver,
        property_kind,
        counterexample_summary: ir_receipt.counterexample_summary,
        timestamp_utc: ir_receipt.timestamp_utc,
      }
    }
  }
}

///|
/// End-to-end in-memory C -> `clang -O2` -> LLVM-IR CT + `z3`/`cvc5` helper
/// (for self-contained unit tests; production dogfood receipts use `run_c_file_ct_verification`).
pub fn run_c_ct_verification(
  obligation_id : String,
  c_source : String,
  target_path : String,
  fn_name : String,
  secret_param_indices : Array[Int],
  solver_name : String,
  paths : ToolPaths,
) -> ImplProofReceipt {
  let c_sha256 = sha256_utf8_hex(c_source)
  let ts = current_utc_timestamp()
  let property_kind = "llvm_ir_relational_ct_kernel_model"
  let solver_bin = resolve_smt_binary(solver_name, paths)
  if !is_tool_available(paths.clang_bin) {
    return tool_unavailable_receipt(
      obligation_id,
      LlvmCtSmt,
      target_path,
      c_sha256,
      property_kind,
      "clang binary not available at \{paths.clang_bin}",
      ts,
    )
  }
  if !is_tool_available(solver_bin) {
    return tool_unavailable_receipt(
      obligation_id,
      LlvmCtSmt,
      target_path,
      c_sha256,
      property_kind,
      "SMT solver `\{solver_name}` not available at \{solver_bin}",
      ts,
    )
  }
  match compile_c_to_llvm_ir(c_source, fn_name, paths) {
    Err(e) =>
      {
        obligation_id,
        backend: LlvmCtSmt,
        status: Unsupported("C to LLVM-IR compilation failed: \{e}"),
        target_path,
        target_sha256: c_sha256,
        solver_version: paths.clang_bin,
        property_kind,
        counterexample_summary: e,
        timestamp_utc: ts,
      }
    Ok((ir_text, clang_ver)) => {
      let ir_receipt = run_llvm_ct_verification(
        obligation_id,
        ir_text,
        target_path,
        fn_name,
        secret_param_indices,
        solver_name,
        paths,
      )
      let combined_ver = if ir_receipt.solver_version.length() > 0 {
        "\{clang_ver} + \{ir_receipt.solver_version}"
      } else {
        ""
      }
      {
        obligation_id: ir_receipt.obligation_id,
        backend: ir_receipt.backend,
        status: ir_receipt.status,
        target_path,
        target_sha256: c_sha256,
        solver_version: combined_ver,
        property_kind,
        counterexample_summary: ir_receipt.counterexample_summary,
        timestamp_utc: ir_receipt.timestamp_utc,
      }
    }
  }
}

///|
/// End-to-end verification of a REAL on-disk `.ll` LLVM-IR file (`<repo_root>/<target_path>`)
/// directly through our fail-closed LLVM-IR CT analyzer + live `Z3`/`cvc5`.
/// Reads the file ONCE (zero TOCTOU gap) and binds `target_sha256` to those exact bytes.
pub fn run_ll_file_ct_verification(
  obligation_id : String,
  target_path : String,
  repo_root : String,
  fn_name : String,
  secret_param_indices : Array[Int],
  property_kind : String,
  solver_name : String,
  paths : ToolPaths,
) -> ImplProofReceipt {
  let abs_path = join_repo_path(repo_root, target_path)
  let ts = current_utc_timestamp()
  let raw_bytes = match read_bytes_file(abs_path) {
    Ok(b) => b
    Err(e) =>
      return {
        obligation_id,
        backend: LlvmCtSmt,
        status: Unsupported("target LLVM-IR file unreadable: \{e}"),
        target_path,
        target_sha256: "",
        solver_version: "",
        property_kind,
        counterexample_summary: e,
        timestamp_utc: ts,
      }
  }
  let disk_sha = sha256_bytes_hex(raw_bytes)
  let solver_bin = resolve_smt_binary(solver_name, paths)
  if !is_tool_available(solver_bin) {
    return tool_unavailable_receipt(
      obligation_id,
      LlvmCtSmt,
      target_path,
      disk_sha,
      property_kind,
      "SMT solver `\{solver_name}` not available at \{solver_bin}",
      ts,
    )
  }
  let ir_text = @utf8.decode_lossy(raw_bytes[:])
  let ir_receipt = run_llvm_ct_verification(
    obligation_id,
    ir_text,
    target_path,
    fn_name,
    secret_param_indices,
    solver_name,
    paths,
  )
  {
    obligation_id: ir_receipt.obligation_id,
    backend: ir_receipt.backend,
    status: ir_receipt.status,
    target_path,
    target_sha256: disk_sha,
    solver_version: ir_receipt.solver_version,
    property_kind,
    counterexample_summary: ir_receipt.counterexample_summary,
    timestamp_utc: ir_receipt.timestamp_utc,
  }
}

///|
/// End-to-end verification of a REAL on-disk Rust file (`<repo_root>/<target_path>`)
/// through `rustc --edition=2024 --crate-type=lib --emit=llvm-ir -C opt-level=2 -C target-feature=-avx2,-avx,-sse4.2`
/// + fail-closed LLVM-IR CT analyzer + live `Z3`/`cvc5`.
/// Reads the file ONCE (zero TOCTOU gap), rejects external-file includes/modules,
/// compiles those exact bytes inside a fresh isolated temp dir, and binds `target_sha256`.
pub fn run_rust_file_ct_verification(
  obligation_id : String,
  target_path : String,
  repo_root : String,
  fn_name : String,
  secret_param_indices : Array[Int],
  property_kind : String,
  solver_name : String,
  paths : ToolPaths,
) -> ImplProofReceipt {
  let abs_path = join_repo_path(repo_root, target_path)
  let ts = current_utc_timestamp()
  let raw_bytes = match read_bytes_file(abs_path) {
    Ok(b) => b
    Err(e) =>
      return {
        obligation_id,
        backend: LlvmCtSmt,
        status: Unsupported("target Rust file unreadable: \{e}"),
        target_path,
        target_sha256: "",
        solver_version: "",
        property_kind,
        counterexample_summary: e,
        timestamp_utc: ts,
      }
  }
  let disk_sha = sha256_bytes_hex(raw_bytes)
  let rs_text = @utf8.decode_lossy(raw_bytes[:])
  match check_rust_source_self_contained(rs_text) {
    Err(reason) =>
      return {
        obligation_id,
        backend: LlvmCtSmt,
        status: Unsupported(reason),
        target_path,
        target_sha256: disk_sha,
        solver_version: "",
        property_kind,
        counterexample_summary: reason,
        timestamp_utc: ts,
      }
    Ok(_) => ()
  }
  let rustc_display = match resolve_rustc_invocation() {
    Ok((_, disp, _)) => disp
    Err(e) =>
      return tool_unavailable_receipt(
        obligation_id,
        LlvmCtSmt,
        target_path,
        disk_sha,
        property_kind,
        e,
        ts,
      )
  }
  let solver_bin = resolve_smt_binary(solver_name, paths)
  if !is_tool_available(solver_bin) {
    return tool_unavailable_receipt(
      obligation_id,
      LlvmCtSmt,
      target_path,
      disk_sha,
      property_kind,
      "SMT solver `\{solver_name}` not available at \{solver_bin}",
      ts,
    )
  }
  match compile_rust_bytes_to_llvm_ir(raw_bytes, fn_name, paths) {
    Err(e) =>
      {
        obligation_id,
        backend: LlvmCtSmt,
        status: Unsupported("Rust to LLVM-IR compilation failed: \{e}"),
        target_path,
        target_sha256: disk_sha,
        solver_version: rustc_display,
        property_kind,
        counterexample_summary: e,
        timestamp_utc: ts,
      }
    Ok((ir_text, rustc_ver)) => {
      let ir_receipt = run_llvm_ct_verification(
        obligation_id,
        ir_text,
        target_path,
        fn_name,
        secret_param_indices,
        solver_name,
        paths,
      )
      let combined_ver = if ir_receipt.solver_version.length() > 0 {
        "\{rustc_ver} + \{ir_receipt.solver_version}"
      } else {
        ""
      }
      {
        obligation_id: ir_receipt.obligation_id,
        backend: ir_receipt.backend,
        status: ir_receipt.status,
        target_path,
        target_sha256: disk_sha,
        solver_version: combined_ver,
        property_kind,
        counterexample_summary: ir_receipt.counterexample_summary,
        timestamp_utc: ir_receipt.timestamp_utc,
      }
    }
  }
}

///|
/// End-to-end in-memory Rust -> `rustc --edition=2024 --emit=llvm-ir -C opt-level=2` -> LLVM-IR CT
/// + `z3`/`cvc5` helper (for self-contained unit tests; on-disk targets use
/// `run_rust_file_ct_verification` or `run_llvm_ct_file_verification`).
pub fn run_rust_ct_verification(
  obligation_id : String,
  rs_source : String,
  target_path : String,
  fn_name : String,
  secret_param_indices : Array[Int],
  solver_name : String,
  paths : ToolPaths,
) -> ImplProofReceipt {
  let raw_bytes = @utf8.encode(rs_source)
  let rs_sha256 = sha256_bytes_hex(raw_bytes)
  let ts = current_utc_timestamp()
  let property_kind = "llvm_ir_relational_ct_kernel_model"
  match check_rust_source_self_contained(rs_source) {
    Err(reason) =>
      return {
        obligation_id,
        backend: LlvmCtSmt,
        status: Unsupported(reason),
        target_path,
        target_sha256: rs_sha256,
        solver_version: "",
        property_kind,
        counterexample_summary: reason,
        timestamp_utc: ts,
      }
    Ok(_) => ()
  }
  let rustc_display = match resolve_rustc_invocation() {
    Ok((_, disp, _)) => disp
    Err(e) =>
      return tool_unavailable_receipt(
        obligation_id,
        LlvmCtSmt,
        target_path,
        rs_sha256,
        property_kind,
        e,
        ts,
      )
  }
  let solver_bin = resolve_smt_binary(solver_name, paths)
  if !is_tool_available(solver_bin) {
    return tool_unavailable_receipt(
      obligation_id,
      LlvmCtSmt,
      target_path,
      rs_sha256,
      property_kind,
      "SMT solver `\{solver_name}` not available at \{solver_bin}",
      ts,
    )
  }
  match compile_rust_bytes_to_llvm_ir(raw_bytes, fn_name, paths) {
    Err(e) =>
      {
        obligation_id,
        backend: LlvmCtSmt,
        status: Unsupported("Rust to LLVM-IR compilation failed: \{e}"),
        target_path,
        target_sha256: rs_sha256,
        solver_version: rustc_display,
        property_kind,
        counterexample_summary: e,
        timestamp_utc: ts,
      }
    Ok((ir_text, rustc_ver)) => {
      let ir_receipt = run_llvm_ct_verification(
        obligation_id,
        ir_text,
        target_path,
        fn_name,
        secret_param_indices,
        solver_name,
        paths,
      )
      let combined_ver = if ir_receipt.solver_version.length() > 0 {
        "\{rustc_ver} + \{ir_receipt.solver_version}"
      } else {
        ""
      }
      {
        obligation_id: ir_receipt.obligation_id,
        backend: ir_receipt.backend,
        status: ir_receipt.status,
        target_path,
        target_sha256: rs_sha256,
        solver_version: combined_ver,
        property_kind,
        counterexample_summary: ir_receipt.counterexample_summary,
        timestamp_utc: ir_receipt.timestamp_utc,
      }
    }
  }
}

///|
/// Unified on-disk dispatcher for the `llvm_ct_smt` lane supporting:
///   - `.ll` pinned LLVM IR files directly,
///   - `.rs` Rust sources via `rustc --crate-type=lib --emit=llvm-ir -C opt-level=2 -C target-feature=-avx2,-avx,-sse4.2`,
///   - `.c` / `.h` / `.cc` / `.cpp` / `.i` C/C++ sources via `clang -O2 -S -emit-llvm`.
/// Fails closed as `Unsupported` for any unrecognized file extension.
pub fn run_llvm_ct_file_verification(
  obligation_id : String,
  target_path : String,
  repo_root : String,
  fn_name : String,
  secret_param_indices : Array[Int],
  property_kind : String,
  solver_name : String,
  paths : ToolPaths,
) -> ImplProofReceipt {
  if target_path.has_suffix(".ll") {
    run_ll_file_ct_verification(
      obligation_id,
      target_path,
      repo_root,
      fn_name,
      secret_param_indices,
      property_kind,
      solver_name,
      paths,
    )
  } else if target_path.has_suffix(".rs") {
    run_rust_file_ct_verification(
      obligation_id,
      target_path,
      repo_root,
      fn_name,
      secret_param_indices,
      property_kind,
      solver_name,
      paths,
    )
  } else if target_path.has_suffix(".c") ||
    target_path.has_suffix(".h") ||
    target_path.has_suffix(".cc") ||
    target_path.has_suffix(".cpp") ||
    target_path.has_suffix(".i") {
    run_c_file_ct_verification(
      obligation_id,
      target_path,
      repo_root,
      fn_name,
      secret_param_indices,
      property_kind,
      solver_name,
      paths,
    )
  } else {
    let abs_path = join_repo_path(repo_root, target_path)
    let disk_sha = match sha256_file_host(abs_path) {
      Ok(h) => h
      Err(_) => ""
    }
    let reason = "unsupported target extension for llvm_ct_smt (expected .c, .rs, or .ll): \{target_path}"
    {
      obligation_id,
      backend: LlvmCtSmt,
      status: Unsupported(reason),
      target_path,
      target_sha256: disk_sha,
      solver_version: "",
      property_kind,
      counterexample_summary: reason,
      timestamp_utc: current_utc_timestamp(),
    }
  }
}

///|
/// Probe and execute any pluggable external backend (`Cbmc`, `BinsecRel`,
/// `CryptoLine`, `Saw`, `Bitwuzla`) against an on-disk target hash.
pub fn run_external_backend(
  obligation_id : String,
  backend : ImplProofBackend,
  target_path : String,
  target_content : String,
  entry_fn : String,
  extra_args : Array[String],
  paths : ToolPaths,
) -> ImplProofReceipt {
  let spec = external_tool_spec(backend)
  let tool_bin = match backend {
    Cbmc => paths.cbmc_bin
    _ => spec.default_binary
  }
  let target_sha256 = sha256_utf8_hex(target_content)
  let ts = current_utc_timestamp()
  if !is_tool_available(tool_bin) {
    return tool_unavailable_receipt(
      obligation_id,
      backend,
      target_path,
      target_sha256,
      spec.property_kind,
      "external tool `\{tool_bin}` for \{backend.canonical_name()} is not installed on this host",
      ts,
    )
  }
  let solver_version = match probe_backend_version(
    backend,
    tool_bin,
    spec.version_args,
  ) {
    Ok(v) => v
    Err(e) =>
      return tool_unavailable_receipt(
        obligation_id,
        backend,
        target_path,
        target_sha256,
        spec.property_kind,
        e,
        ts,
      )
  }
  let argv = build_external_command(backend, target_path, entry_fn, extra_args)
  if argv.length() > 0 {
    argv[0] = tool_bin
  }
  match exec_subproc(argv, paths.timeout_ms) {
    Err(e) =>
      tool_unavailable_receipt(
        obligation_id,
        backend,
        target_path,
        target_sha256,
        spec.property_kind,
        e,
        ts,
      )
    Ok(out) => {
      if out.exec_errno != 0 {
        return tool_unavailable_receipt(
          obligation_id,
          backend,
          target_path,
          target_sha256,
          spec.property_kind,
          "failed to exec `\{spec.default_binary}` (errno=\{out.exec_errno})",
          ts,
        )
      }
      let (status, ce) = parse_external_backend_output(
        backend,
        out.exit_code,
        out.timed_out,
        out.stdout,
        out.stderr,
      )
      {
        obligation_id,
        backend,
        status,
        target_path,
        target_sha256,
        solver_version,
        property_kind: spec.property_kind,
        counterexample_summary: ce,
        timestamp_utc: ts,
      }
    }
  }
}

///|
pub fn current_utc_timestamp_iso8601() -> String {
  current_utc_timestamp()
}

///|
pub fn write_text_file_host(path : String, content : String) -> Result[Unit, String] {
  let dir = parent_dir_of(path)
  if dir.length() > 0 {
    match ensure_work_dir(dir) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  write_text_file(path, content)
}

///|
pub fn read_text_file_host(path : String) -> Result[String, String] {
  read_text_file(path)
}

///|
pub fn write_stderr_line(msg : String) -> Unit {
  let bytes = @utf8.encode(msg + "\n")
  let _ = c_fb_write_stderr(bytes, bytes.length())
}

///|
pub fn exit_process(code : Int) -> Unit {
  c_fb_exit(code)
}

///|
fn probe_one_tool(
  tool : String,
  backend : ImplProofBackend,
  preferred_bin : String,
  fallback_bin : String,
  version_args : Array[String],
) -> ToolProbeRecord {
  let resolved = if is_tool_available(preferred_bin) {
    preferred_bin
  } else if fallback_bin.length() > 0 && is_tool_available(fallback_bin) {
    fallback_bin
  } else {
    preferred_bin
  }
  if !is_tool_available(resolved) {
    return { tool, backend, binary: resolved, available: false, version: "" }
  }
  match probe_backend_version(backend, resolved, version_args) {
    Ok(ver) => { tool, backend, binary: resolved, available: true, version: ver }
    Err(_) => { tool, backend, binary: resolved, available: false, version: "" }
  }
}

///|
fn probe_rustc_tool() -> ToolProbeRecord {
  match resolve_rustc_invocation() {
    Ok((_, disp, ver)) =>
      { tool: "rustc", backend: LlvmCtSmt, binary: disp, available: true, version: ver }
    Err(_) =>
      { tool: "rustc", backend: LlvmCtSmt, binary: "rustc", available: false, version: "" }
  }
}

///|
pub fn probe_all_host_tools(paths : ToolPaths) -> Array[ToolProbeRecord] {
  let paths = resolve_effective_paths(paths)
  [
    probe_one_tool("lean", LeanBvDecide, paths.lean_bin, "lean", ["--version"]),
    probe_one_tool("clang", LlvmCtSmt, paths.clang_bin, "clang", ["--version"]),
    probe_rustc_tool(),
    probe_one_tool("z3", LlvmCtSmt, paths.z3_bin, "z3", ["--version"]),
    probe_one_tool("cvc5", LlvmCtSmt, paths.cvc5_bin, "cvc5", ["--version"]),
    probe_one_tool("cbmc", Cbmc, paths.cbmc_bin, "cbmc", ["--version"]),
    probe_one_tool("binsec", BinsecRel, "binsec", "", ["-version"]),
    probe_one_tool("cryptoline", CryptoLine, "cv", "", ["-version"]),
    probe_one_tool("saw", Saw, "saw", "", ["--version"]),
    probe_one_tool("bitwuzla", Bitwuzla, "bitwuzla", "", ["--version"]),
  ]
}

///|
/// Execute the full live Silverfire dogfood suite strictly against REAL on-disk
/// files under `libs/formal_bridge/fixtures/`:
///   - 4 kernel-checked Lean 4 `L3` proofs (`#print axioms` audited, zero native axioms)
///   - 10 LLVM-IR relational CT `L2` (`ir_only: true`) proofs (`Z3` + `cvc5`)
///   - 6 real on-disk negative-control mutants (`L2`, all `Refuted` with counterexamples)
///   - 5 fail-closed external backend probes (`L2`, non-upgradable)
pub fn run_silverfire_dogfood_bundle(
  paths : ToolPaths,
  repo_root : String,
) -> ImplReceiptBundle {
  let effective_paths = resolve_effective_paths(paths)
  let probes = probe_all_host_tools(effective_paths)
  let c_fixture = "libs/formal_bridge/fixtures/silverfire_ct_kernels.c"
  let leaky_fixture = "libs/formal_bridge/fixtures/negative_controls/silverfire_ct_leaky_mutant.c"
  let branch_fixture = "libs/formal_bridge/fixtures/negative_controls/silverfire_ct_branch_mutant.c"

  let (r_ct, lvl_ct, ax_ct) = run_lean_file_on_disk(
    "SF-BV-CT-SELECT-U64",
    "libs/formal_bridge/fixtures/lean/silverfire_ct_select_u64.lean",
    repo_root,
    "silverfire_ct_select_u64_sound",
    "bv_functional_soundness",
    effective_paths,
  )
  let (r_adc, lvl_adc, ax_adc) = run_lean_file_on_disk(
    "SF-BV-ADC-U64",
    "libs/formal_bridge/fixtures/lean/silverfire_adc_u64.lean",
    repo_root,
    "silverfire_adc_u64_exact",
    "bv_carry_exactness",
    effective_paths,
  )
  let (r_fe9, lvl_fe9, ax_fe9) = run_lean_file_on_disk(
    "SF-BV-FE9-LIMB29-BOUND",
    "libs/formal_bridge/fixtures/lean/silverfire_fe9_limb29.lean",
    repo_root,
    "silverfire_fe9_limb29_no_overflow",
    "bv_limb_overflow_freedom",
    effective_paths,
  )
  let (r_256, lvl_256, ax_256) = run_lean_file_on_disk(
    "GEN-BV-CT-SELECT-U256",
    "libs/formal_bridge/fixtures/lean/generic_ct_select_u256.lean",
    repo_root,
    "ct_select_bv256_sound",
    "bv_functional_soundness",
    effective_paths,
  )

  let positive_proofs : Array[BundleReceiptEntry] = [
    {
      evidence_level: lvl_ct,
      expected_outcome: "proved",
      upgradable_to_l3: false,
      ir_only: false,
      target_symbol: "silverfire_ct_select_u64_sound",
      solver_name: "lean",
      axioms_audit: ax_ct,
      receipt: r_ct,
    },
    {
      evidence_level: lvl_adc,
      expected_outcome: "proved",
      upgradable_to_l3: false,
      ir_only: false,
      target_symbol: "silverfire_adc_u64_exact",
      solver_name: "lean",
      axioms_audit: ax_adc,
      receipt: r_adc,
    },
    {
      evidence_level: lvl_fe9,
      expected_outcome: "proved",
      upgradable_to_l3: false,
      ir_only: false,
      target_symbol: "silverfire_fe9_limb29_no_overflow",
      solver_name: "lean",
      axioms_audit: ax_fe9,
      receipt: r_fe9,
    },
    {
      evidence_level: lvl_256,
      expected_outcome: "proved",
      upgradable_to_l3: false,
      ir_only: false,
      target_symbol: "ct_select_bv256_sound",
      solver_name: "lean",
      axioms_audit: ax_256,
      receipt: r_256,
    },
    {
      evidence_level: L2,
      expected_outcome: "proved",
      upgradable_to_l3: false,
      ir_only: true,
      target_symbol: "sf_ct_select_u64",
      solver_name: "z3",
      axioms_audit: "",
      receipt: run_c_file_ct_verification(
        "SF-CT-SELECT-U64-Z3",
        c_fixture,
        repo_root,
        "sf_ct_select_u64",
        [0, 1, 2],
        "llvm_ir_relational_ct_kernel_model",
        "z3",
        effective_paths,
      ),
    },
    {
      evidence_level: L2,
      expected_outcome: "proved",
      upgradable_to_l3: false,
      ir_only: true,
      target_symbol: "sf_ct_select_u64",
      solver_name: "cvc5",
      axioms_audit: "",
      receipt: run_c_file_ct_verification(
        "SF-CT-SELECT-U64-CVC5",
        c_fixture,
        repo_root,
        "sf_ct_select_u64",
        [0, 1, 2],
        "llvm_ir_relational_ct_kernel_model",
        "cvc5",
        effective_paths,
      ),
    },
    {
      evidence_level: L2,
      expected_outcome: "proved",
      upgradable_to_l3: false,
      ir_only: true,
      target_symbol: "sf_adc_u64_val",
      solver_name: "z3",
      axioms_audit: "",
      receipt: run_c_file_ct_verification(
        "SF-CT-ADC-U64-Z3",
        c_fixture,
        repo_root,
        "sf_adc_u64_val",
        [0, 1, 2],
        "llvm_ir_relational_ct_kernel_model",
        "z3",
        effective_paths,
      ),
    },
    {
      evidence_level: L2,
      expected_outcome: "proved",
      upgradable_to_l3: false,
      ir_only: true,
      target_symbol: "sf_adc_u64_val",
      solver_name: "cvc5",
      axioms_audit: "",
      receipt: run_c_file_ct_verification(
        "SF-CT-ADC-U64-CVC5",
        c_fixture,
        repo_root,
        "sf_adc_u64_val",
        [0, 1, 2],
        "llvm_ir_relational_ct_kernel_model",
        "cvc5",
        effective_paths,
      ),
    },
    {
      evidence_level: L2,
      expected_outcome: "proved",
      upgradable_to_l3: false,
      ir_only: true,
      target_symbol: "sf_fe9_eq_mask",
      solver_name: "z3",
      axioms_audit: "",
      receipt: run_c_file_ct_verification(
        "SF-CT-FE9-EQ-MASK-Z3",
        c_fixture,
        repo_root,
        "sf_fe9_eq_mask",
        [0, 1],
        "llvm_ir_relational_ct_kernel_model",
        "z3",
        effective_paths,
      ),
    },
    {
      evidence_level: L2,
      expected_outcome: "proved",
      upgradable_to_l3: false,
      ir_only: true,
      target_symbol: "sf_fe9_eq_mask",
      solver_name: "cvc5",
      axioms_audit: "",
      receipt: run_c_file_ct_verification(
        "SF-CT-FE9-EQ-MASK-CVC5",
        c_fixture,
        repo_root,
        "sf_fe9_eq_mask",
        [0, 1],
        "llvm_ir_relational_ct_kernel_model",
        "cvc5",
        effective_paths,
      ),
    },
    {
      evidence_level: L2,
      expected_outcome: "proved",
      upgradable_to_l3: false,
      ir_only: true,
      target_symbol: "sf_fe9_limb29_mul_fold",
      solver_name: "z3",
      axioms_audit: "",
      receipt: run_c_file_ct_verification(
        "SF-CT-FE9-LIMB29-FOLD-Z3",
        c_fixture,
        repo_root,
        "sf_fe9_limb29_mul_fold",
        [0, 1, 2, 3],
        "llvm_ir_relational_ct_kernel_model",
        "z3",
        effective_paths,
      ),
    },
    {
      evidence_level: L2,
      expected_outcome: "proved",
      upgradable_to_l3: false,
      ir_only: true,
      target_symbol: "sf_fe9_limb29_mul_fold",
      solver_name: "cvc5",
      axioms_audit: "",
      receipt: run_c_file_ct_verification(
        "SF-CT-FE9-LIMB29-FOLD-CVC5",
        c_fixture,
        repo_root,
        "sf_fe9_limb29_mul_fold",
        [0, 1, 2, 3],
        "llvm_ir_relational_ct_kernel_model",
        "cvc5",
        effective_paths,
      ),
    },
    {
      evidence_level: L2,
      expected_outcome: "proved",
      upgradable_to_l3: false,
      ir_only: true,
      target_symbol: "sf_branch_on_flag",
      solver_name: "z3",
      axioms_audit: "",
      receipt: run_c_file_ct_verification(
        "SF-CT-PUB-BRANCH-Z3",
        c_fixture,
        repo_root,
        "sf_branch_on_flag",
        [0],
        "llvm_ir_relational_ct_kernel_model",
        "z3",
        effective_paths,
      ),
    },
    {
      evidence_level: L2,
      expected_outcome: "proved",
      upgradable_to_l3: false,
      ir_only: true,
      target_symbol: "sf_branch_on_flag",
      solver_name: "cvc5",
      axioms_audit: "",
      receipt: run_c_file_ct_verification(
        "SF-CT-PUB-BRANCH-CVC5",
        c_fixture,
        repo_root,
        "sf_branch_on_flag",
        [0],
        "llvm_ir_relational_ct_kernel_model",
        "cvc5",
        effective_paths,
      ),
    },
  ]

  let (r_neg_ct, _, ax_neg_ct) = run_lean_file_on_disk(
    "SF-BV-NEG-CT-SELECT-BROKEN-MASK",
    "libs/formal_bridge/fixtures/negative_controls/ct_select_broken_mask.lean",
    repo_root,
    "silverfire_ct_select_broken_mask_neg",
    "bv_negative_control",
    effective_paths,
  )
  let (r_neg_fe9, _, ax_neg_fe9) = run_lean_file_on_disk(
    "SF-BV-NEG-FE9-LIMB31-OVERFLOW",
    "libs/formal_bridge/fixtures/negative_controls/fe9_limb31_overflow.lean",
    repo_root,
    "silverfire_fe9_limb31_overflow_neg",
    "bv_negative_control",
    effective_paths,
  )

  let negative_controls : Array[BundleReceiptEntry] = [
    {
      evidence_level: L2,
      expected_outcome: "disproved",
      upgradable_to_l3: false,
      ir_only: false,
      target_symbol: "silverfire_ct_select_broken_mask_neg",
      solver_name: "lean",
      axioms_audit: ax_neg_ct,
      receipt: r_neg_ct,
    },
    {
      evidence_level: L2,
      expected_outcome: "disproved",
      upgradable_to_l3: false,
      ir_only: false,
      target_symbol: "silverfire_fe9_limb31_overflow_neg",
      solver_name: "lean",
      axioms_audit: ax_neg_fe9,
      receipt: r_neg_fe9,
    },
    {
      evidence_level: L2,
      expected_outcome: "disproved",
      upgradable_to_l3: false,
      ir_only: true,
      target_symbol: "sf_leaky_kernel",
      solver_name: "z3",
      axioms_audit: "",
      receipt: run_c_file_ct_verification(
        "SF-CT-NEG-LEAKY-Z3",
        leaky_fixture,
        repo_root,
        "sf_leaky_kernel",
        [0],
        "llvm_ir_relational_ct_negative_control",
        "z3",
        effective_paths,
      ),
    },
    {
      evidence_level: L2,
      expected_outcome: "disproved",
      upgradable_to_l3: false,
      ir_only: true,
      target_symbol: "sf_leaky_kernel",
      solver_name: "cvc5",
      axioms_audit: "",
      receipt: run_c_file_ct_verification(
        "SF-CT-NEG-LEAKY-CVC5",
        leaky_fixture,
        repo_root,
        "sf_leaky_kernel",
        [0],
        "llvm_ir_relational_ct_negative_control",
        "cvc5",
        effective_paths,
      ),
    },
    {
      evidence_level: L2,
      expected_outcome: "disproved",
      upgradable_to_l3: false,
      ir_only: true,
      target_symbol: "sf_secret_branch_mutant",
      solver_name: "z3",
      axioms_audit: "",
      receipt: run_c_file_ct_verification(
        "SF-CT-NEG-SEC-BRANCH-Z3",
        branch_fixture,
        repo_root,
        "sf_secret_branch_mutant",
        [0, 1],
        "llvm_ir_relational_ct_negative_control",
        "z3",
        effective_paths,
      ),
    },
    {
      evidence_level: L2,
      expected_outcome: "disproved",
      upgradable_to_l3: false,
      ir_only: true,
      target_symbol: "sf_secret_branch_mutant",
      solver_name: "cvc5",
      axioms_audit: "",
      receipt: run_c_file_ct_verification(
        "SF-CT-NEG-SEC-BRANCH-CVC5",
        branch_fixture,
        repo_root,
        "sf_secret_branch_mutant",
        [0, 1],
        "llvm_ir_relational_ct_negative_control",
        "cvc5",
        effective_paths,
      ),
    },
  ]

  let c_fixture_text = match read_text_file(join_repo_path(repo_root, c_fixture)) {
    Ok(s) => s
    Err(_) => ""
  }
  let ext_backends : Array[ImplProofBackend] = [
    Cbmc,
    BinsecRel,
    CryptoLine,
    Saw,
    Bitwuzla,
  ]
  let external_backend_probes : Array[BundleReceiptEntry] = []
  for backend in ext_backends {
    let spec = external_tool_spec(backend)
    let rec = run_external_backend(
      "SF-EXT-PROBE-\{backend.canonical_name()}",
      backend,
      c_fixture,
      c_fixture_text,
      "sf_ct_select_u64",
      [],
      effective_paths,
    )
    external_backend_probes.push({
      evidence_level: L2,
      expected_outcome: "proved",
      upgradable_to_l3: false,
      ir_only: true,
      target_symbol: "sf_ct_select_u64",
      solver_name: spec.default_binary,
      axioms_audit: "",
      receipt: rec,
    })
  }

  let manifest_full = join_repo_path(repo_root, DEFAULT_RELEASE_MANIFEST_PATH)
  let manifest_sha256 = match sha256_file_host(manifest_full) {
    Ok(h) => h
    Err(_) => ""
  }
  let shipped_symbols_covered = compute_shipped_symbols_covered(positive_proofs)

  cleanup_empty_work_dir(effective_paths.work_dir)
  {
    schema_version: RECEIPT_BUNDLE_SCHEMA_V1,
    generated_utc: current_utc_timestamp(),
    manifest_sha256,
    shipped_symbols_covered,
    tool_probes: probes,
    positive_proofs,
    negative_controls,
    external_backend_probes,
  }
}

///|
/// Reproducibly execute every positive obligation, negative control, and external
/// backend probe declared in an arbitrary checked-in `ReleaseManifest`
/// (`selune.formal_bridge.release_manifest.v1`), emitting a canonical
/// `selune.formal_bridge.impl_receipt_bundle.v2` bound to `manifest_sha256`.
pub fn run_manifest_bundle(
  manifest : ReleaseManifest,
  manifest_sha256 : String,
  paths : ToolPaths,
  repo_root : String,
) -> Result[ImplReceiptBundle, String] {
  let effective_paths = resolve_effective_paths(paths)
  let probes = probe_all_host_tools(effective_paths)
  let positive_proofs : Array[BundleReceiptEntry] = []
  let negative_controls : Array[BundleReceiptEntry] = []
  let external_backend_probes : Array[BundleReceiptEntry] = []

  for i = 0; i < manifest.positive_obligations.length(); i = i + 1 {
    let ob = manifest.positive_obligations[i]
    match ob.lane {
      LeanBvDecide => {
        let (rec, raw_lvl, ax_audit) = if !is_blank_string(ob.expected_theorem_type) {
          run_lean_file_with_expected_type_on_disk(
            ob.obligation_id,
            ob.target_path,
            repo_root,
            ob.target_symbol,
            ob.expected_theorem_type,
            ob.required_property,
            effective_paths,
          )
        } else {
          run_lean_file_on_disk(
            ob.obligation_id,
            ob.target_path,
            repo_root,
            ob.target_symbol,
            ob.required_property,
            effective_paths,
          )
        }
        let capped_lvl = match (ob.max_evidence_level, raw_lvl) {
          (L2, L3) => L2
          (_, lvl) => lvl
        }
        positive_proofs.push({
          evidence_level: capped_lvl,
          expected_outcome: "proved",
          upgradable_to_l3: false,
          ir_only: false,
          target_symbol: ob.target_symbol,
          solver_name: ob.solver,
          axioms_audit: ax_audit,
          receipt: rec,
        })
      }
      LlvmCtSmt => {
        let rec = run_c_file_ct_verification(
          ob.obligation_id,
          ob.target_path,
          repo_root,
          ob.target_symbol,
          ob.secret_param_indices,
          ob.required_property,
          ob.solver,
          effective_paths,
        )
        positive_proofs.push({
          evidence_level: L2,
          expected_outcome: "proved",
          upgradable_to_l3: false,
          ir_only: true,
          target_symbol: ob.target_symbol,
          solver_name: ob.solver,
          axioms_audit: "",
          receipt: rec,
        })
      }
      _ => {
        cleanup_empty_work_dir(effective_paths.work_dir)
        return Err(
          "run_manifest_bundle: unsupported positive lane `\{ob.lane.canonical_name()}` for `\{ob.obligation_id}`",
        )
      }
    }
  }

  for i = 0; i < manifest.negative_controls.length(); i = i + 1 {
    let nc = manifest.negative_controls[i]
    let expected_norm = match nc.expected_status {
      "refuted" | "counterexample" => "disproved"
      "tool_unavailable" => "tool-error"
      "budget_exceeded" => "timeout"
      other => other
    }
    match nc.lane {
      LeanBvDecide => {
        let (rec, _, ax_audit) = run_lean_file_on_disk(
          nc.obligation_id,
          nc.target_path,
          repo_root,
          nc.target_symbol,
          nc.required_property,
          effective_paths,
        )
        negative_controls.push({
          evidence_level: L2,
          expected_outcome: expected_norm,
          upgradable_to_l3: false,
          ir_only: false,
          target_symbol: nc.target_symbol,
          solver_name: nc.solver,
          axioms_audit: ax_audit,
          receipt: rec,
        })
      }
      LlvmCtSmt => {
        let rec = run_c_file_ct_verification(
          nc.obligation_id,
          nc.target_path,
          repo_root,
          nc.target_symbol,
          nc.secret_param_indices,
          nc.required_property,
          nc.solver,
          effective_paths,
        )
        negative_controls.push({
          evidence_level: L2,
          expected_outcome: expected_norm,
          upgradable_to_l3: false,
          ir_only: true,
          target_symbol: nc.target_symbol,
          solver_name: nc.solver,
          axioms_audit: "",
          receipt: rec,
        })
      }
      _ => {
        cleanup_empty_work_dir(effective_paths.work_dir)
        return Err(
          "run_manifest_bundle: unsupported negative control lane `\{nc.lane.canonical_name()}` for `\{nc.obligation_id}`",
        )
      }
    }
  }

  for i = 0; i < manifest.external_probes.length(); i = i + 1 {
    let ep = manifest.external_probes[i]
    let spec = external_tool_spec(ep.lane)
    let abs_target = join_repo_path(repo_root, ep.target_path)
    let target_text = match read_text_file(abs_target) {
      Ok(s) => s
      Err(e) => {
        cleanup_empty_work_dir(effective_paths.work_dir)
        return Err(
          "run_manifest_bundle: failed to read external probe target `\{ep.target_path}`: \{e}",
        )
      }
    }
    let mut entry_fn = ""
    for j = 0; j < manifest.positive_obligations.length(); j = j + 1 {
      let ob = manifest.positive_obligations[j]
      if ob.lane == LlvmCtSmt && ob.target_path == ep.target_path {
        entry_fn = ob.target_symbol
        break
      }
    }
    let rec0 = run_external_backend(
      ep.obligation_id,
      ep.lane,
      abs_target,
      target_text,
      entry_fn,
      [],
      effective_paths,
    )
    let rec = { ..rec0, target_path: ep.target_path }
    external_backend_probes.push({
      evidence_level: L2,
      expected_outcome: "proved",
      upgradable_to_l3: false,
      ir_only: true,
      target_symbol: if entry_fn.length() > 0 { entry_fn } else { ep.obligation_id },
      solver_name: spec.default_binary,
      axioms_audit: "",
      receipt: rec,
    })
  }

  let shipped_symbols_covered = compute_shipped_symbols_covered(positive_proofs)
  cleanup_empty_work_dir(effective_paths.work_dir)
  Ok({
    schema_version: RECEIPT_BUNDLE_SCHEMA_V1,
    generated_utc: current_utc_timestamp(),
    manifest_sha256,
    shipped_symbols_covered,
    tool_probes: probes,
    positive_proofs,
    negative_controls,
    external_backend_probes,
  })
}

///|
/// Detect `module <Name>` from a Quint `.qnt` source file; falls back to
/// `fallback_module` if not found.
fn detect_quint_module_name_host(
  path : String,
  fallback_module : String,
) -> String {
  match read_text_file(path) {
    Err(_) => fallback_module
    Ok(content) => {
      for raw_line in content.split("\n") {
        let line = raw_line.trim().to_owned()
        if line.has_prefix("module ") {
          let rest = line[7:].trim().to_owned()
          let sb = StringBuilder()
          for i = 0; i < rest.length(); i = i + 1 {
            let cu = rest.code_unit_at(i).to_int()
            let ok = (cu >= 48 && cu <= 57) ||
              (cu >= 65 && cu <= 90) ||
              (cu >= 97 && cu <= 122) ||
              cu == 95
            if ok {
              sb.write_char(Int::unsafe_to_char(cu))
            } else {
              break
            }
          }
          let name = sb.to_string()
          if name.length() > 0 {
            return name
          }
        }
      }
      fallback_module
    }
  }
}

///|
fn run_one_quint_step_host(
  phase : QuintStepPhase,
  target_name : String,
  argv : Array[String],
  timeout_ms : Int64,
) -> QuintStepOutcome {
  match exec_subproc(argv, timeout_ms) {
    Ok(out) =>
      if out.exec_errno != 0 {
        {
          phase,
          target_name,
          exit_code: 127,
          stdout: out.stdout,
          stderr: "exec failed (errno=" +
          out.exec_errno.to_string() +
          "): " +
          out.stderr,
          timed_out: false,
        }
      } else {
        {
          phase,
          target_name,
          exit_code: out.exit_code,
          stdout: out.stdout,
          stderr: out.stderr,
          timed_out: out.timed_out,
        }
      }
    Err(msg) =>
      {
        phase,
        target_name,
        exit_code: 127,
        stdout: "",
        stderr: "error: " + msg,
        timed_out: false,
      }
  }
}

///|
/// Execute all required phases of a unified `QuintPluginConfig` (`typecheck`,
/// `invariants`, `witnesses`, `mutants`) against the real Quint CLI binary
/// (`W2-03` / `Q04-09`), binding EVERY configured item to its exact subprocess
/// `exit_code` and diagnostic output.
pub fn execute_quint_plugin_live(
  cfg : QuintPluginConfig,
  req : BackendRequest,
) -> QuintPhaseOutcome {
  let started_at = current_utc_timestamp()
  let timeout_ms : Int64 = if req.limits.timeout_s > 0 {
    req.limits.timeout_s.to_int64() * 1000L
  } else {
    60000L
  }
  let tc_step = run_one_quint_step_host(
    PhaseTypecheck,
    cfg.model_path,
    build_quint_typecheck_argv(cfg),
    timeout_ms,
  )
  let inv_steps : Array[QuintStepOutcome] = []
  let wit_steps : Array[QuintStepOutcome] = []
  let mut_steps : Array[QuintStepOutcome] = []
  let run_invs = match cfg.mode {
    QuintSimulation | QuintUnifiedAll | QuintMutantRefutation => true
    QuintWitnessReachability => false
  }
  let run_wits = match cfg.mode {
    QuintWitnessReachability => true
    QuintUnifiedAll => cfg.reachability_witnesses.length() > 0
    QuintSimulation | QuintMutantRefutation => false
  }
  let run_muts = match cfg.mode {
    QuintMutantRefutation => true
    QuintUnifiedAll => cfg.mutant_paths.length() > 0
    QuintSimulation | QuintWitnessReachability => false
  }
  if classify_quint_step(tc_step) == StepPassed {
    if run_invs {
      for inv in cfg.invariants {
        inv_steps.push(
          run_one_quint_step_host(
            PhaseInvariant,
            inv,
            build_quint_simulation_argv(cfg, inv),
            timeout_ms,
          ),
        )
      }
    }
    if run_wits {
      for wit in cfg.reachability_witnesses {
        wit_steps.push(
          run_one_quint_step_host(
            PhaseWitness,
            wit,
            build_quint_witness_argv(cfg, wit),
            timeout_ms,
          ),
        )
      }
    }
    if run_muts {
      for mp in cfg.mutant_paths {
        let mtc = run_one_quint_step_host(
          PhaseTypecheck,
          mp,
          build_quint_typecheck_argv(cfg, target_path=mp),
          timeout_ms,
        )
        if classify_quint_step(mtc) != StepPassed {
          mut_steps.push({
            phase: PhaseMutant,
            target_name: mp,
            exit_code: if mtc.exit_code != 0 { mtc.exit_code } else { 1 },
            stdout: mtc.stdout,
            stderr: "error: mutant typecheck failed: " + mtc.stderr,
            timed_out: mtc.timed_out,
          })
          continue
        }
        let mut_mod = detect_quint_module_name_host(mp, cfg.main_module)
        let mut final_step : QuintStepOutcome? = None
        for inv in cfg.invariants {
          let st = run_one_quint_step_host(
            PhaseMutant,
            mp,
            build_quint_mutant_argv(cfg, mp, mut_mod, inv),
            timeout_ms,
          )
          final_step = Some(st)
          match classify_quint_step(st) {
            StepPassed | StepToolError(_) | StepTimeout => break
            _ => ()
          }
        }
        match final_step {
          Some(s) => mut_steps.push(s)
          None =>
            mut_steps.push({
              phase: PhaseMutant,
              target_name: mp,
              exit_code: 1,
              stdout: "",
              stderr: "error: no invariants configured for mutant " + mp,
              timed_out: false,
            })
        }
      }
    }
  }
  let finished_at = current_utc_timestamp()
  QuintPhaseOutcome::from_steps(
    typecheck_step=Some(tc_step),
    invariant_steps=inv_steps,
    witness_steps=wit_steps,
    mutant_steps=mut_steps,
    started_at~,
    finished_at~,
    host="native-host",
  )
}

///|
/// Construct a live native `QuintBackendPlugin` backed by `execute_quint_plugin_live` (`W2-03`).
pub fn QuintBackendPlugin::new_live(
  tool_id~ : String,
  config~ : QuintPluginConfig,
  declared_max? : LatticeLevel = LatticeLevel::TierL1,
  plugin_version? : String = "1.0.0",
) -> QuintBackendPlugin {
  QuintBackendPlugin::new(
    tool_id~,
    config~,
    declared_max~,
    plugin_version~,
    executor=execute_quint_plugin_live,
  )
}

///|
fn fb_path_parent_dir(path : String) -> String {
  let trimmed = path.trim().to_owned()
  if trimmed.length() == 0 {
    return "."
  }
  let mut end = trimmed.length()
  while end > 1 && trimmed.code_unit_at(end - 1).to_int() == 0x2F {
    end = end - 1
  }
  let mut last_slash = -1
  for i = 0; i < end; i = i + 1 {
    if trimmed.code_unit_at(i).to_int() == 0x2F {
      last_slash = i
    }
  }
  if last_slash < 0 {
    "."
  } else if last_slash == 0 {
    "/"
  } else {
    let sb = StringBuilder(capacity=last_slash)
    for i = 0; i < last_slash; i = i + 1 {
      sb.write_char(Int::unsafe_to_char(trimmed.code_unit_at(i).to_int()))
    }
    sb.to_string()
  }
}

///|
fn fb_parse_porcelain_dirty_paths(stdout : String) -> Array[String] {
  let raw : Array[String] = []
  let line_sb = StringBuilder()
  let flush = fn() {
    let s = line_sb.to_string()
    line_sb.reset()
    let mut len = s.length()
    while len > 0 && s.code_unit_at(len - 1).to_int() == 0x0D {
      len = len - 1
    }
    if len == 0 {
      return
    }
    let path_sb = StringBuilder()
    let start = if len >= 4 { 3 } else { 0 }
    for i = start; i < len; i = i + 1 {
      path_sb.write_char(Int::unsafe_to_char(s.code_unit_at(i).to_int()))
    }
    let p = path_sb.to_string().trim().to_owned()
    if p.length() > 0 {
      raw.push(p)
    }
  }
  for i = 0; i < stdout.length(); i = i + 1 {
    let cu = stdout.code_unit_at(i).to_int()
    if cu == 0x0A {
      flush()
    } else {
      line_sb.write_char(Int::unsafe_to_char(cu))
    }
  }
  flush()
  sort_strings_utf8_fb(raw, dedup=true)
}

///|
fn fb_canonical_existing_path_host(path : String) -> Result[String, String] {
  let trimmed = path.trim().to_owned()
  if trimmed.length() == 0 {
    return Err("path must be non-empty")
  }
  match exec_subproc(["realpath", "-e", "--", trimmed], 5000L) {
    Ok(out) =>
      if out.exit_code == 0 {
        let p = out.stdout.trim().to_owned()
        if p.length() > 0 {
          Ok(p)
        } else {
          Err("realpath returned empty path for '" + trimmed + "'")
        }
      } else {
        Err(
          "path does not exist or cannot be canonicalized '" +
          trimmed +
          "': " +
          out.stderr.trim().to_owned(),
        )
      }
    Err(e) => Err("realpath failed for '" + trimmed + "': " + e)
  }
}

///|
fn fb_resolve_canonical_git_root_host(
  path : String,
  label : String,
) -> Result[String, String] {
  let canon = match fb_canonical_existing_path_host(path) {
    Ok(p) => p
    Err(e) =>
      return Err(
        "input-outside-git-repo: " + label + " '" + path + "': " + e,
      )
  }
  let cand_dirs : Array[String] = []
  let is_dir = match exec_subproc(["test", "-d", canon], 5000L) {
    Ok(out) => out.exit_code == 0
    Err(_) => false
  }
  if is_dir {
    cand_dirs.push(canon)
  } else {
    let parent = fb_path_parent_dir(canon)
    cand_dirs.push(parent)
  }
  let mut last_err = ""
  for dir in cand_dirs {
    match exec_subproc(["git", "-C", dir, "rev-parse", "--show-toplevel"], 10000L) {
      Ok(out) =>
        if out.exit_code == 0 {
          let r = out.stdout.trim().to_owned()
          if r.length() > 0 {
            match fb_canonical_existing_path_host(r) {
              Ok(cr) => return Ok(cr)
              Err(_) => return Ok(r)
            }
          }
        } else {
          last_err = out.stderr.trim().to_owned()
        }
      Err(e) => last_err = e
    }
  }
  Err(
    "input-outside-git-repo: " +
    label +
    " '" +
    path +
    "' is outside any git repository: " +
    last_err,
  )
}

///|
/// Resolve live git `HEAD^{tree}` and `git status --porcelain` from `path_hint`
/// (`W2-17`). Fails closed if `path_hint` is not inside a valid git checkout or
/// if `HEAD^{tree}` is missing/all-zero.
pub fn resolve_live_git_workspace_host(
  path_hint : String,
) -> Result[LiveGitWorkspaceState, String] {
  let target_hint = if path_hint.trim().to_owned().length() == 0 {
    "."
  } else {
    path_hint
  }
  let repo_root = match fb_resolve_canonical_git_root_host(target_hint, "workspace") {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let tree_out = match
    exec_subproc(
      ["git", "-C", repo_root, "rev-parse", "--verify", "--quiet", "HEAD^{tree}"],
      10000L,
    ) {
    Ok(o) => o
    Err(e) => return Err("git rev-parse HEAD^{tree} failed: " + e)
  }
  if tree_out.exit_code != 0 {
    return Err(
      "cannot resolve live git HEAD^{tree} in '" +
      repo_root +
      "': " +
      tree_out.stderr.trim().to_owned(),
    )
  }
  let tree_oid = tree_out.stdout.trim().to_owned()
  if !is_valid_git_tree_sha(tree_oid) {
    return Err(
      "git rev-parse HEAD^{tree} returned invalid or placeholder tree OID '" +
      tree_oid +
      "'",
    )
  }
  let st_out = match
    exec_subproc(["git", "-C", repo_root, "status", "--porcelain"], 10000L) {
    Ok(o) => o
    Err(e) => return Err("git status --porcelain failed: " + e)
  }
  if st_out.exit_code != 0 {
    return Err(
      "git status --porcelain failed in '" +
      repo_root +
      "': " +
      st_out.stderr.trim().to_owned(),
    )
  }
  let dirty_paths = fb_parse_porcelain_dirty_paths(st_out.stdout)
  Ok({
    repo_root,
    tree_oid,
    dirty_count: dirty_paths.length(),
    dirty_paths,
  })
}

///|
/// Independently resolve the canonical git top-level checkout root of `--model`,
/// EVERY `--mutant`, and optional `--repo` (`W2-17`).
/// Fails closed if any input is outside a git repository (`input-outside-git-repo`),
/// if any mutant belongs to a different checkout (`cross-repo-input-rejected`), or
/// if `--repo` resolves to a different checkout (`unrelated-repo-root`).
pub fn resolve_and_validate_prove_all_git_workspace_host(
  model_path : String,
  mutant_paths : Array[String],
  repo_hint? : String = "",
) -> Result[LiveGitWorkspaceState, String] {
  let model_root = match fb_resolve_canonical_git_root_host(model_path, "--model") {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  for mp in mutant_paths {
    let mut_root = match fb_resolve_canonical_git_root_host(mp, "--mutant") {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    if mut_root != model_root {
      return Err(
        "cross-repo-input-rejected: --mutant '" +
        mp +
        "' resolves to git root '" +
        mut_root +
        "' != --model git root '" +
        model_root +
        "'",
      )
    }
  }
  let trimmed_repo = repo_hint.trim().to_owned()
  if trimmed_repo.length() > 0 {
    let explicit_repo_root = match
      fb_resolve_canonical_git_root_host(trimmed_repo, "--repo") {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    if explicit_repo_root != model_root {
      return Err(
        "unrelated-repo-root (cross-repo-input-rejected): --repo '" +
        trimmed_repo +
        "' resolves to git root '" +
        explicit_repo_root +
        "' != --model git root '" +
        model_root +
        "'",
      )
    }
  }
  resolve_live_git_workspace_host(model_root)
}
