///|
/// Native-only trap-hardened integration, fault-injection, FD-conservation,
/// multi-core parity (`W in {1,2,4,8,16} x chunk in {1,8,16,32}`), and real
/// wall-clock Sha256 scaling test suite against `selune_mcw.exe`.

///|
extern "c" fn wb_sfmt_install_eintr_trap() -> Int = "sfmt_install_eintr_trap"

///|
extern "c" fn wb_sfmt_eintr_trap_hits() -> Int = "sfmt_eintr_trap_hits"

///|
extern "c" fn wb_sfmt_getpid() -> Int = "sfmt_getpid"

///|
extern "c" fn wb_sfmt_count_open_fds() -> Int = "sfmt_count_open_fds"

///|
extern "c" fn wb_sfmt_pid_is_alive(pid : Int) -> Int = "sfmt_pid_is_alive"

///|
extern "c" fn wb_sfmt_signal_pidfd(pidfd : Int, sig : Int) -> Int = "sfmt_signal_pidfd"

///|
extern "c" fn wb_sfmt_raise_self_signal(sig : Int) -> Int = "sfmt_raise_self_signal"

///|
#borrow(bin_path, out_fd, out_pid, out_pidfd)
extern "c" fn wb_sfmt_spawn_worker_fd_test_inject_errno(
  exec_fd : Int,
  bin_path : Bytes,
  bin_len : Int,
  worker_id : Int,
  pgid_hint : Int,
  sim_clone3_errno : Int,
  out_fd : FixedArray[Int],
  out_pid : FixedArray[Int],
  out_pidfd : FixedArray[Int],
) -> Int = "sfmt_spawn_worker_fd_test_inject_errno"

///|
#borrow(out)
extern "c" fn wb_sfmt_getenv_worker_bin(out : FixedArray[Byte], cap : Int) -> Int = "sfmt_getenv_worker_bin"

///|
#borrow(bin_path, out_fd, out_pid, out_pidfd)
extern "c" fn wb_sfmt_spawn_worker(
  bin_path : Bytes,
  bin_len : Int,
  worker_id : Int,
  pgid_hint : Int,
  out_fd : FixedArray[Int],
  out_pid : FixedArray[Int],
  out_pidfd : FixedArray[Int],
) -> Int = "sfmt_spawn_worker"

///|
#borrow(path)
extern "c" fn wb_libc_access(path : Bytes, mode : Int) -> Int = "access"

///|
#borrow(cmd)
extern "c" fn wb_libc_system(cmd : Bytes) -> Int = "system"

///|
let wb_resolved_worker_bin_cache : Ref[String] = { val: "" }

///|
fn wb_cstr(s : String) -> Bytes {
  let raw = @crypto_codec.utf8_encode_strict(s) catch { _ => b"" }
  Bytes::makei(raw.length() + 1, fn(i) {
    if i < raw.length() { raw[i] } else { b'\x00' }
  })
}

///|
fn wb_is_exec(path : String) -> Bool {
  path.length() > 1 &&
  path.has_prefix("/") &&
  wb_libc_access(wb_cstr(path), 1) == 0
}

///|
fn wb_file_exists(path : String) -> Bool {
  path.length() > 0 && wb_libc_access(wb_cstr(path), 0) == 0
}

///|
fn wb_shell_single_quote(s : String) -> String {
  let sb = StringBuilder()
  sb.write_char('\'')
  for ch in s {
    if ch == '\'' {
      sb.write_string("'\\''")
    } else {
      sb.write_char(ch)
    }
  }
  sb.write_char('\'')
  sb.to_string()
}

///|
fn resolve_worker_bin() -> String {
  if wb_is_exec(wb_resolved_worker_bin_cache.val) {
    return wb_resolved_worker_bin_cache.val
  }
  let buf : FixedArray[Byte] = FixedArray::make(1024, b'\x00')
  let n = wb_sfmt_getenv_worker_bin(buf, 1024)
  if n > 0 {
    let raw = fixed_slice_to_bytes(buf, n)
    let s = @crypto_codec.utf8_decode_strict(raw) catch { _ => "" }
    if wb_is_exec(s) {
      wb_resolved_worker_bin_cache.val = s
      return s
    }
  }
  let cwd = match @env.current_dir() {
    Some(d) if d.length() > 0 => d
    _ => "."
  }
  let env_vars = @env.get_env_vars()
  let tmp_base = match env_vars.get("TMPDIR") {
    Some(t) if t.length() > 0 && t.has_prefix("/") && wb_file_exists(t) => t
    _ => "/tmp"
  }
  let rel_release = "/_build/native/release/build/hoskinson/silverfire_mt/cmd/selune_mcw/selune_mcw.exe"
  let rel_debug = "/_build/native/debug/build/hoskinson/silverfire_mt/cmd/selune_mcw/selune_mcw.exe"
  let fallback_target = tmp_base + "/selune-mcw-wbtest-build"
  let fallback_exe = fallback_target +
    "/native/release/build/hoskinson/silverfire_mt/cmd/selune_mcw/selune_mcw.exe"
  let candidates : Array[String] = [
    cwd + rel_release,
    cwd + rel_debug,
    cwd + "/libs/silverfire_mt" + rel_release,
    cwd + "/libs/silverfire_mt" + rel_debug,
    fallback_exe,
  ]
  for cand in candidates {
    if wb_is_exec(cand) {
      wb_resolved_worker_bin_cache.val = cand
      return cand
    }
  }
  // Fresh checkout (e.g. CI running `moon test --target native` before `moon build`):
  // build `cmd/selune_mcw` into an isolated `--target-dir` outside `_build`.
  let pkg_root = if wb_file_exists(cwd + "/cmd/selune_mcw/moon.pkg") {
    cwd
  } else if wb_file_exists(cwd + "/libs/silverfire_mt/cmd/selune_mcw/moon.pkg") {
    cwd + "/libs/silverfire_mt"
  } else {
    cwd
  }
  let moon_bin = match env_vars.get("HOME") {
    Some(h) if h.length() > 0 && wb_is_exec(h + "/.moon/bin/moon") =>
      h + "/.moon/bin/moon"
    _ => "moon"
  }
  let cmd = "cd " +
    wb_shell_single_quote(pkg_root) +
    " && " +
    wb_shell_single_quote(moon_bin) +
    " build --release --target native --target-dir " +
    wb_shell_single_quote(fallback_target) +
    " cmd/selune_mcw >/dev/null 2>&1"
  ignore(wb_libc_system(wb_cstr(cmd)))
  if wb_is_exec(fallback_exe) {
    wb_resolved_worker_bin_cache.val = fallback_exe
    return fallback_exe
  }
  abort(
    "selune_mcw.exe not found under " +
    pkg_root +
    " and on-demand build to " +
    fallback_exe +
    " failed",
  )
}

///|
fn make_deterministic_items(count : Int, base_len : Int) -> Array[Bytes] {
  let items : Array[Bytes] = Array(capacity=count)
  for i = 0; i < count; i = i + 1 {
    let len = base_len + (i % 17)
    let arr : FixedArray[Byte] = FixedArray::make(len, b'\x00')
    for j = 0; j < len; j = j + 1 {
      arr[j] = ((i * 31 + j * 17 + 7) & 0xFF).to_byte()
    }
    items.push(Bytes::from_array(arr))
  }
  items
}

///|
fn make_uniform_items(count : Int, item_len : Int) -> Array[Bytes] {
  let items : Array[Bytes] = Array(capacity=count)
  for i = 0; i < count; i = i + 1 {
    let arr : FixedArray[Byte] = FixedArray::make(item_len, b'\x00')
    for j = 0; j < item_len; j = j + 1 {
      arr[j] = ((i * 131 + j * 13 + 3) & 0xFF).to_byte()
    }
    items.push(Bytes::from_array(arr))
  }
  items
}

///|
test "Trap 1 & Trap 6: 50 open/run/close lifecycles under allocator churn with exact /proc/self/fd parity" {
  let worker_bin = resolve_worker_bin()
  let items = make_deterministic_items(32, 256)
  let expected = match run_batch_serial(Sha256, items) {
    Ok(r) => r
    Err(_) => fail("serial reference failed")
  }
  let fd_before = wb_sfmt_count_open_fds()
  assert_true(fd_before > 0)

  for round = 0; round < 50; round = round + 1 {
    // Induce MoonBit heap churn before spawning to verify zero RC/heap hazards.
    let churn : Array[Bytes] = Array(capacity=16)
    for k = 0; k < 16; k = k + 1 {
      churn.push(Bytes::make(1024, ((round + k) & 0xFF).to_byte()))
    }
    ignore(churn.length())

    let pool = match
      MtPool::open({
        workers: 4,
        chunk_size: 8,
        deadline_ms: 15000,
        worker_bin,
      }) {
      Ok(p) => p
      Err(e) => fail("round \{round} open failed: \{e}")
    }
    let pids = pool.worker_pids()
    assert_eq(pids.length(), 4)
    let r = match pool.run_batch(Sha256, items) {
      Ok(rec) => rec
      Err(e) => fail("round \{round} run_batch failed: \{e}")
    }
    assert_eq(r.canonical_digest, expected.canonical_digest)
    assert_eq(r.first_error_slot, -1)
    assert_eq(r.verdicts.length(), 32)
    pool.close()
    assert_false(pool.is_open())
    for i = 0; i < pids.length(); i = i + 1 {
      assert_eq(wb_sfmt_pid_is_alive(pids[i]), 0)
    }
  }

  let fd_after = wb_sfmt_count_open_fds()
  assert_eq(fd_after, fd_before)
}

///|
test "Trap 2: handshake build_digest and table_digest mismatch refused fail-closed with zero leaks" {
  let worker_bin = resolve_worker_bin()
  let fd_before = wb_sfmt_count_open_fds()
  let bad_digest = Bytes::make(32, b'\xAA')
  let cfg : MtBatchConfig = {
    workers: 2,
    chunk_size: 8,
    deadline_ms: 10000,
    worker_bin,
  }
  let real_build_digest = match sfmt_file_sha256(worker_bin) {
    Ok(d) => d
    Err(e) => fail("sfmt_file_sha256 failed: \{e}")
  }
  match
    open_pool_with_expected_digests(cfg, bad_digest, sfmt_table_digest()) {
    Err(HandshakeMismatch(_)) => ()
    Ok(p) => {
      p.close()
      fail("expected HandshakeMismatch on build_digest")
    }
    Err(e) => fail("unexpected error on build_digest mismatch: \{e}")
  }
  match
    open_pool_with_expected_digests(cfg, real_build_digest, bad_digest) {
    Err(HandshakeMismatch(_)) => ()
    Ok(p) => {
      p.close()
      fail("expected HandshakeMismatch on table_digest")
    }
    Err(e) => fail("unexpected error on table_digest mismatch: \{e}")
  }
  assert_eq(wb_sfmt_count_open_fds(), fd_before)
}

///|
test "Trap 3: deadline exceeded and cancel kill worker group with confirmed waitpid quiescence" {
  let worker_bin = resolve_worker_bin()
  let fd_before = wb_sfmt_count_open_fds()

  // Part A: tight 1ms deadline on heavy Sha256 batch -> DeadlineExceeded + zero live worker PIDs.
  let heavy = make_uniform_items(1024, 16384) // 16 MiB total
  let pool = match
    MtPool::open({
      workers: 4,
      chunk_size: 16,
      deadline_ms: 15000,
      worker_bin,
    }) {
    Ok(p) => p
    Err(e) => fail("open failed: \{e}")
  }
  let pids = pool.worker_pids()
  assert_eq(pids.length(), 4)
  match pool.run_batch(Sha256, heavy, deadline_ms=1) {
    Err(DeadlineExceeded(_)) => ()
    Ok(_) => fail("expected DeadlineExceeded for 1ms deadline on 8 MiB batch")
    Err(e) => fail("expected DeadlineExceeded, got \{e}")
  }
  assert_false(pool.is_open())
  for i = 0; i < pids.length(); i = i + 1 {
    assert_eq(wb_sfmt_pid_is_alive(pids[i]), 0)
  }

  // Part B: cancel() kills process group and guarantees quiescence before returning Cancelled.
  let pool2 = match
    MtPool::open({
      workers: 2,
      chunk_size: 8,
      deadline_ms: 15000,
      worker_bin,
    }) {
    Ok(p) => p
    Err(e) => fail("open pool2 failed: \{e}")
  }
  let pids2 = pool2.worker_pids()
  pool2.cancel()
  assert_false(pool2.is_open())
  for i = 0; i < pids2.length(); i = i + 1 {
    assert_eq(wb_sfmt_pid_is_alive(pids2[i]), 0)
  }
  match pool2.run_batch(Sha256, [b"a"]) {
    Err(Cancelled) => ()
    _ => fail("expected Cancelled after pool.cancel()")
  }
  assert_eq(wb_sfmt_count_open_fds(), fd_before)
}

///|
test "Trap 4 (native): SIGUSR1 EINTR delivery during active pool operations completes cleanly" {
  let worker_bin = resolve_worker_bin()
  let fd_before = wb_sfmt_count_open_fds()
  assert_eq(wb_sfmt_install_eintr_trap(), 0)
  let _ = wb_sfmt_getpid()

  let pool = match
    MtPool::open({
      workers: 4,
      chunk_size: 8,
      deadline_ms: 15000,
      worker_bin,
    }) {
    Ok(p) => p
    Err(e) => fail("open failed: \{e}")
  }
  let items = make_deterministic_items(64, 512)
  let expected = match run_batch_serial(Sha256, items) {
    Ok(r) => r
    Err(_) => fail("serial failed")
  }
  for k = 0; k < 5; k = k + 1 {
    let _ = wb_sfmt_raise_self_signal(10) // SIGUSR1 via tgkill (zero numeric-PID kill)
    let r = match pool.run_batch(Sha256, items) {
      Ok(rec) => rec
      Err(e) => fail("batch \{k} failed under SIGUSR1: \{e}")
    }
    assert_eq(r.canonical_digest, expected.canonical_digest)
  }
  assert_true(wb_sfmt_eintr_trap_hits() >= 5)
  pool.close()
  assert_eq(wb_sfmt_count_open_fds(), fd_before)
}

///|
test "Trap 5: SIGKILL live worker yields deterministic WorkerLost and clean pool teardown" {
  let worker_bin = resolve_worker_bin()
  let fd_before = wb_sfmt_count_open_fds()
  let pool = match
    MtPool::open({
      workers: 4,
      chunk_size: 8,
      deadline_ms: 15000,
      worker_bin,
    }) {
    Ok(p) => p
    Err(e) => fail("open failed: \{e}")
  }
  let items = make_deterministic_items(64, 256)
  // First batch succeeds on live pool.
  match pool.run_batch(Sha256, items) {
    Ok(_) => ()
    Err(e) => fail("warm batch failed: \{e}")
  }
  let pids = pool.worker_pids()
  assert_eq(pids.length(), 4)
  // Kill worker 1 strictly via its owned pidfd with SIGKILL (9) (SFC-031).
  assert_eq(wb_sfmt_signal_pidfd(pool.pidfds[1], 9), 0)
  // Next batch MUST fail with typed WorkerLost (never fake crypto rejection, never hang).
  match pool.run_batch(Sha256, items) {
    Err(WorkerLost(_, _, _)) => ()
    Ok(_) => fail("expected WorkerLost after SIGKILL")
    Err(e) => fail("expected WorkerLost, got \{e}")
  }
  assert_false(pool.is_open())
  for i = 0; i < pids.length(); i = i + 1 {
    assert_eq(wb_sfmt_pid_is_alive(pids[i]), 0)
  }
  assert_eq(wb_sfmt_count_open_fds(), fd_before)
}

///|
test "Multicore parity: W in {1,2,4,8,16} x chunk in {1,8,16,32} bit-identical to serial" {
  let worker_bin = resolve_worker_bin()
  let fd_before = wb_sfmt_count_open_fds()
  let sha_items = make_deterministic_items(97, 300)
  let sha_ref = match run_batch_serial(Sha256, sha_items) {
    Ok(r) => r
    Err(_) => fail("serial sha ref failed")
  }
  let stub_items = make_deterministic_items(35, 64)
  let stub_ref = match run_batch_serial(EcdsaSecp256k1Cip49, stub_items) {
    Ok(r) => r
    Err(_) => fail("serial stub ref failed")
  }

  let ws : Array[Int] = [1, 2, 4, 8, 16]
  let chunks : Array[Int] = [1, 8, 16, 32]
  for wi = 0; wi < ws.length(); wi = wi + 1 {
    let w = ws[wi]
    for ci = 0; ci < chunks.length(); ci = ci + 1 {
      let cs = chunks[ci]
      let pool = match
        MtPool::open({
          workers: w,
          chunk_size: cs,
          deadline_ms: 30000,
          worker_bin,
        }) {
        Ok(p) => p
        Err(e) => fail("open W=\{w} chunk=\{cs} failed: \{e}")
      }
      let r_sha = match pool.run_batch(Sha256, sha_items) {
        Ok(r) => r
        Err(e) => fail("run sha W=\{w} chunk=\{cs} failed: \{e}")
      }
      assert_eq(r_sha.workers_used, w)
      assert_eq(r_sha.chunk_size, cs)
      assert_eq(r_sha.first_error_slot, sha_ref.first_error_slot)
      assert_eq(r_sha.canonical_digest, sha_ref.canonical_digest)
      assert_eq(r_sha.verdicts, sha_ref.verdicts)

      let r_stub = match pool.run_batch(EcdsaSecp256k1Cip49, stub_items) {
        Ok(r) => r
        Err(e) => fail("run stub W=\{w} chunk=\{cs} failed: \{e}")
      }
      assert_eq(r_stub.first_error_slot, stub_ref.first_error_slot)
      assert_eq(r_stub.canonical_digest, stub_ref.canonical_digest)
      assert_eq(r_stub.verdicts, stub_ref.verdicts)
      pool.close()
    }
  }
  assert_eq(wb_sfmt_count_open_fds(), fd_before)
}

///|
test "Multicore wall-clock Sha256 scaling proof: 2000 x 4 KiB blocks across W=1,2,4,8,16" {
  let worker_bin = resolve_worker_bin()
  let fd_before = wb_sfmt_count_open_fds()
  let items = make_uniform_items(2000, 4096)

  let t0_ser = monotonic_ms()
  let ref_rec = match run_batch_serial(Sha256, items) {
    Ok(r) => r
    Err(_) => fail("serial scaling ref failed")
  }
  let ser_ms = monotonic_ms() - t0_ser

  let ws : Array[Int] = [1, 2, 4, 8, 16]
  let mut w1_ms = 0L
  let mut w2_ms = 0L
  let mut w4_ms = 0L
  let mut w8_ms = 0L
  let mut w16_ms = 0L

  for wi = 0; wi < ws.length(); wi = wi + 1 {
    let w = ws[wi]
    let pool = match
      MtPool::open({
        workers: w,
        chunk_size: 16,
        deadline_ms: 60000,
        worker_bin,
      }) {
      Ok(p) => p
      Err(e) => fail("scaling open W=\{w} failed: \{e}")
    }
    // Warm up one tiny batch so pool is warm.
    let _ = match pool.run_batch(Sha256, [b"warmup"]) {
      Ok(_) => ()
      Err(e) => fail("warmup W=\{w} failed: \{e}")
    }
    let t0 = monotonic_ms()
    let rec = match pool.run_batch(Sha256, items) {
      Ok(r) => r
      Err(e) => fail("scaling run W=\{w} failed: \{e}")
    }
    let dt = monotonic_ms() - t0
    assert_eq(rec.canonical_digest, ref_rec.canonical_digest)
    assert_eq(rec.first_error_slot, -1)
    assert_eq(rec.item_count, 2000)
    if w == 1 {
      w1_ms = dt
    } else if w == 2 {
      w2_ms = dt
    } else if w == 4 {
      w4_ms = dt
    } else if w == 8 {
      w8_ms = dt
    } else if w == 16 {
      w16_ms = dt
    }
    let eff_dt = if dt <= 0L { 1L } else { dt }
    let eff_ser = if ser_ms <= 0L { 1L } else { ser_ms }
    let speedup_x100 = eff_ser * 100L / eff_dt
    println(
      "SFMT_SHA256_SCALE items=2000 size=4096B W=\{w} ms=\{dt} serial_ms=\{ser_ms} speedup_x100=\{speedup_x100}",
    )
    pool.close()
  }

  // Real parallel speedup sanity bar (best multicore configuration must clearly beat W=1).
  let base_ms = if w1_ms > ser_ms { w1_ms } else { ser_ms }
  let mut best_par = w2_ms
  if w4_ms < best_par { best_par = w4_ms }
  if w8_ms < best_par { best_par = w8_ms }
  if w16_ms < best_par { best_par = w16_ms }
  if base_ms >= 20L {
    assert_true(best_par < base_ms)
  }
  assert_eq(wb_sfmt_count_open_fds(), fd_before)
}

///|
test "All 6 live opcodes + 4-epoch Conway SMT final_root parity across W=1,2,4,8,16 via selune_mcw" {
  let worker_bin = resolve_worker_bin()
  let fd_before = wb_sfmt_count_open_fds()

  let k1_pub = hex_lit("0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798")
  let k1_dig = hex_lit("af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf")
  let k1_sig64 = hex_lit("58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d65013a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57")
  let k1_der = hex_lit("3044022058db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d650102203a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57")
  let p256_pub = hex_lit("0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6")
  let p256_dig = hex_lit("9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08")
  let p256_der = hex_lit("3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083")
  let ed_seed = @crypto_exec.derive_ed25519_seed("sfmt-native-ed25519-parity")
  let ed_pk = @crypto_exec.ed25519_public_key_from_seed(ed_seed).unwrap()
  let ed_msg = b"native-worker-ed25519"
  let ed_sig = @crypto_exec.ed25519_sign(ed_seed, ed_msg).unwrap()

  let ed_items : Array[Bytes] = Array::make(32, encode_verify_triple_item(ed_pk, ed_msg, ed_sig))
  let cip49_items : Array[Bytes] = Array::make(32, encode_verify_triple_item(k1_pub, k1_dig, k1_sig64))
  let k1der_items : Array[Bytes] = Array::make(32, encode_verify_triple_item(k1_pub, k1_dig, k1_der))
  let p256_items : Array[Bytes] = Array::make(32, encode_verify_triple_item(p256_pub, p256_dig, p256_der))
  let conway_items = @cardano_ledger.make_conway_precheck_benchmark_items(32, 25, 11UL)

  let ed_ref = run_batch_serial(Ed25519Verify, ed_items).unwrap()
  let cip49_ref = run_batch_serial(EcdsaSecp256k1Cip49, cip49_items).unwrap()
  let k1der_ref = run_batch_serial(EcdsaSecp256k1Der, k1der_items).unwrap()
  let p256_ref = run_batch_serial(EcdsaP256Der, p256_items).unwrap()
  let cw_ref = run_batch_serial(ConwayUtxoPrecheck, conway_items).unwrap()

  assert_eq(ed_ref.first_error_slot, -1)
  assert_eq(cip49_ref.first_error_slot, -1)
  assert_eq(k1der_ref.first_error_slot, -1)
  assert_eq(p256_ref.first_error_slot, -1)
  assert_eq(cw_ref.first_error_slot, -1)

  let (serial_trace, serial_digests) = @cardano_ledger.run_canonical_multi_epoch_trace_multicore(
    1,
    4,
    @cardano_ledger.in_process_chunk_runner(1, 4),
  ).unwrap()

  let ws : Array[Int] = [1, 2, 4, 8, 16]
  for wi = 0; wi < ws.length(); wi = wi + 1 {
    let w = ws[wi]
    let pool = MtPool::open({
      workers: w,
      chunk_size: 8,
      deadline_ms: 30000,
      worker_bin,
    }).unwrap()
    assert_eq(pool.run_batch(Ed25519Verify, ed_items).unwrap().canonical_digest, ed_ref.canonical_digest)
    assert_eq(pool.run_batch(EcdsaSecp256k1Cip49, cip49_items).unwrap().canonical_digest, cip49_ref.canonical_digest)
    assert_eq(pool.run_batch(EcdsaSecp256k1Der, k1der_items).unwrap().canonical_digest, k1der_ref.canonical_digest)
    assert_eq(pool.run_batch(EcdsaP256Der, p256_items).unwrap().canonical_digest, p256_ref.canonical_digest)
    assert_eq(pool.run_batch(ConwayUtxoPrecheck, conway_items).unwrap().canonical_digest, cw_ref.canonical_digest)

    // Full 4-epoch Cardano Conway trace routed through real selune_mcw workers!
    let runner = @cardano_ledger.ConwayChunkRunner::new(fn(_cs, items) {
      match pool.run_batch(ConwayUtxoPrecheck, items) {
        Ok(rec) => Ok(rec.verdicts.map(fn(v) { v.payload }))
        Err(e) => Err("\{e}")
      }
    })
    let (mc_trace, mc_digests) = @cardano_ledger.run_canonical_multi_epoch_trace_multicore(
      w,
      4,
      runner,
    ).unwrap()
    assert_eq(mc_trace.final_root, serial_trace.final_root)
    assert_eq(mc_digests, serial_digests)
    pool.close()
  }
  assert_eq(wb_sfmt_count_open_fds(), fd_before)
}

///|
test "R1 (D2-06): ready-then-dead worker during handshake returns WorkerLost fail-closed with zero leaks" {
  let worker_bin = resolve_worker_bin()
  let fd_before = wb_sfmt_count_open_fds()
  let bin_bytes = @crypto_codec.utf8_encode_strict(worker_bin) catch {
    _ => fail("worker_bin UTF-8 failed")
  }
  let build_dig = sfmt_file_sha256(worker_bin).unwrap()
  let table_dig = verify_public_tables_and_digest().unwrap()

  let fds : FixedArray[Int] = [-1, -1]
  let pids : FixedArray[Int] = [-1, -1]
  let pidfds : FixedArray[Int] = [-1, -1]
  let out_fd : FixedArray[Int] = [0]
  let out_pid : FixedArray[Int] = [0]
  let out_pidfd : FixedArray[Int] = [-1]
  assert_eq(wb_sfmt_spawn_worker(bin_bytes, bin_bytes.length(), 0, 0, out_fd, out_pid, out_pidfd), 0)
  fds[0] = out_fd[0]
  pids[0] = out_pid[0]
  pidfds[0] = out_pidfd[0]
  let pgid = pids[0]
  assert_eq(wb_sfmt_spawn_worker(bin_bytes, bin_bytes.length(), 1, pgid, out_fd, out_pid, out_pidfd), 0)
  fds[1] = out_fd[0]
  pids[1] = out_pid[0]
  pidfds[1] = out_pidfd[0]

  // Wait for worker 0 to queue READY on fds[0], then kill worker 0 and wait
  // until POLLHUP is pending alongside the queued READY frame.
  let f0 : FixedArray[Int] = [fds[0]]
  let w0 : FixedArray[Int] = [1]
  let r0 : FixedArray[Int] = [0]
  let dl1 = ffi_sfmt_monotonic_ms() + 5000L
  assert_true(ffi_sfmt_poll_fds(f0, w0, r0, 1, dl1) > 0)
  assert_eq(wb_sfmt_signal_pidfd(pidfds[0], 9), 0) // SIGKILL worker 0 via pidfd after READY
  let dl2 = ffi_sfmt_monotonic_ms() + 5000L
  let mut saw_hup = false
  while !saw_hup && ffi_sfmt_monotonic_ms() < dl2 {
    let prc = ffi_sfmt_poll_fds(f0, w0, r0, 1, dl2)
    if prc > 0 && (r0[0] & 4) != 0 {
      saw_hup = true
    }
  }
  assert_true(saw_hup)

  // Handshake MUST detect dead worker 0 and return WorkerLost(0, 0, 0), never Ok.
  match run_ready_handshake_on_fds(fds, pids, pidfds, 2, pgid, 8, 5000, build_dig, table_dig) {
    Err(WorkerLost(0, 0, 0)) => ()
    Ok(p) => {
      p.close()
      fail("ready-then-dead worker must never yield Ok(pool)")
    }
    Err(e) => fail("expected WorkerLost(0, 0, 0), got \{e}")
  }
  assert_eq(wb_sfmt_pid_is_alive(pids[0]), 0)
  assert_eq(wb_sfmt_pid_is_alive(pids[1]), 0)
  assert_eq(wb_sfmt_count_open_fds(), fd_before)
}

///|
test "R1 (D2-10): epoch-0 worker MSG_ERROR is forwarded as ProtocolError rather than dropped" {
  let worker_bin = resolve_worker_bin()
  let fd_before = wb_sfmt_count_open_fds()
  let pool = MtPool::open({
    workers: 2,
    chunk_size: 8,
    deadline_ms: 10000,
    worker_bin,
  }).unwrap()
  let pids = pool.worker_pids()
  assert_eq(pids.length(), 2)

  // Inject a malformed 32-byte header directly to worker 0 so selune_mcw emits
  // MSG_ERROR with epoch=0UL ("malformed_request_frame").
  let bad_hdr = Bytes::make(SFMT_HEADER_BYTES, b'\xEE')
  let mut off = 0
  while off < bad_hdr.length() {
    let n = ffi_sfmt_nb_write(
      pool.fds[0],
      bad_hdr,
      bad_hdr.length(),
      off,
      bad_hdr.length() - off,
    )
    assert_true(n >= 0)
    off = off + n
  }
  // Wait briefly until worker 0 has written its epoch-0 MSG_ERROR back.
  let f0 : FixedArray[Int] = [pool.fds[0]]
  let w0 : FixedArray[Int] = [1]
  let r0 : FixedArray[Int] = [0]
  assert_true(ffi_sfmt_poll_fds(f0, w0, r0, 1, ffi_sfmt_monotonic_ms() + 5000L) > 0)

  match pool.run_batch(Sha256, [b"a", b"b", b"c", b"d"]) {
    Err(ProtocolError(msg)) =>
      assert_true(msg.contains("ERROR frame") && msg.contains("epoch=0"))
    Ok(_) => fail("expected ProtocolError on worker epoch-0 MSG_ERROR")
    Err(e) => fail("expected ProtocolError, got \{e}")
  }
  assert_false(pool.is_open())
  for i = 0; i < pids.length(); i = i + 1 {
    assert_eq(wb_sfmt_pid_is_alive(pids[i]), 0)
  }
  assert_eq(wb_sfmt_count_open_fds(), fd_before)
}

///|
test "R1 (CR-08 + D2-08 + D2-13 + SOL-06): strict poll deadline, reap guards, KAT self-check, live exe SHA-256" {
  let worker_bin = resolve_worker_bin()
  let fd_before = wb_sfmt_count_open_fds()

  // CR-08: sfmt_poll_fds MUST reject abs_deadline_ms <= 0 with -EINVAL (-22).
  let fds : FixedArray[Int] = [0]
  let mask : FixedArray[Int] = [1]
  let rev : FixedArray[Int] = [0]
  assert_true(ffi_sfmt_poll_fds(fds, mask, rev, 1, 0L) < 0)
  assert_true(ffi_sfmt_poll_fds(fds, mask, rev, 1, -1L) < 0)

  // D2-08 & R1-09: sfmt_kill_and_reap_pidfds_tracked MUST reject count <= 0 or count > 64.
  let bad_pidfds : FixedArray[Int] = FixedArray::make(65, -1)
  let bad_disp : FixedArray[Int] = FixedArray::make(65, 0)
  assert_true(
    ffi_sfmt_kill_and_reap_pidfds_tracked(
      bad_pidfds,
      0,
      10,
      SFMT_REAP_FLAG_ALLOW_SIGKILL,
      bad_disp,
    ) <
    0,
  )
  assert_true(
    ffi_sfmt_kill_and_reap_pidfds_tracked(
      bad_pidfds,
      65,
      10,
      SFMT_REAP_FLAG_ALLOW_SIGKILL,
      bad_disp,
    ) <
    0,
  )

  // D2-13: positive + negative public-table KATs succeed deterministically.
  let tdig = verify_public_tables_and_digest().unwrap()
  assert_eq(tdig.length(), 32)
  assert_eq(tdig, sfmt_table_digest())

  // SOL-06: live executable SHA-256 hashes real bytes and rejects missing/relative paths.
  let bdig = sfmt_file_sha256(worker_bin).unwrap()
  assert_eq(bdig.length(), 32)
  match sfmt_file_sha256("relative/path") {
    Err(InvalidConfig(_)) => ()
    _ => fail("relative path must be rejected")
  }
  match sfmt_file_sha256("/nonexistent/selune_mcw_missing") {
    Err(SpawnFailed(_)) => ()
    _ => fail("missing executable must fail closed")
  }

  // Real 2-worker pool close reports exact reaped PID count (last_reap_rc == 2).
  let pool = MtPool::open({
    workers: 2,
    chunk_size: 8,
    deadline_ms: 10000,
    worker_bin,
  }).unwrap()
  pool.close()
  assert_eq(pool.last_reap_rc(), 2)
  assert_eq(wb_sfmt_count_open_fds(), fd_before)
}

///|
test "Finding #20: parent-computed FD SHA-256 pin rejects mismatched digest and self-attestation wrapper spoof" {
  let worker_bin = resolve_worker_bin()
  let fd_before = wb_sfmt_count_open_fds()
  let real_digest = sfmt_file_sha256(worker_bin).unwrap()
  assert_eq(real_digest.length(), 32)

  // 1. Matching operator pin opens and verifies cleanly via FD-pinned exec.
  let ok_pool = MtPool::open_pinned(
    { workers: 2, chunk_size: 4, deadline_ms: 10000, worker_bin },
    real_digest,
  ).unwrap()
  let rec = ok_pool.run_batch(Sha256, [b"abc"]).unwrap()
  assert_eq(rec.first_error_slot, -1)
  ok_pool.close()
  assert_eq(ok_pool.last_reap_rc(), 2)

  // 2. Wrong operator pin fails closed BEFORE spawning with HandshakeMismatch.
  let wrong_digest = Bytes::make(32, b'\x55')
  match
    MtPool::open_pinned(
      { workers: 2, chunk_size: 4, deadline_ms: 10000, worker_bin },
      wrong_digest,
    ) {
    Err(HandshakeMismatch(_)) => ()
    Ok(p) => {
      p.close()
      fail("expected HandshakeMismatch for wrong pin")
    }
    Err(e) => fail("unexpected error for wrong pin: \{e}")
  }

  // 3. Self-attestation spoof control: a wrapper script that execs real selune_mcw
  //    would emit `real_digest` in READY, but parent hashes the wrapper's opened FD
  //    directly and rejects BEFORE spawn!
  let spoof_path = "/tmp/sfmt_f20_spoof_wrapper_" +
    wb_sfmt_getpid().to_string() +
    ".sh"
  let mk_cmd = "printf '#!/bin/sh\\nexec %s \"$@\"\\n' " +
    wb_shell_single_quote(worker_bin) +
    " > " +
    wb_shell_single_quote(spoof_path) +
    " && chmod 700 " +
    wb_shell_single_quote(spoof_path)
  assert_eq(wb_libc_system(wb_cstr(mk_cmd)), 0)
  match
    MtPool::open_pinned(
      { workers: 2, chunk_size: 4, deadline_ms: 10000, worker_bin: spoof_path },
      real_digest,
    ) {
    Err(HandshakeMismatch(_)) => ()
    Ok(p) => {
      p.close()
      let _ = wb_libc_system(wb_cstr("rm -f " + wb_shell_single_quote(spoof_path)))
      fail("spoof wrapper must be rejected by parent FD SHA-256 verification")
    }
    Err(e) => {
      let _ = wb_libc_system(wb_cstr("rm -f " + wb_shell_single_quote(spoof_path)))
      fail("expected HandshakeMismatch for spoof wrapper, got \{e}")
    }
  }
  let _ = wb_libc_system(wb_cstr("rm -f " + wb_shell_single_quote(spoof_path)))
  assert_eq(wb_sfmt_count_open_fds(), fd_before)
}

///|
test "Serial W=1 batch enforces deadline_ms and cancel identically to parallel pools" {
  let fd_before = wb_sfmt_count_open_fds()

  // 1. Tight per-call deadline_ms=1 on heavy Sha256 serial batch -> DeadlineExceeded + pool closed.
  let heavy = make_uniform_items(1024, 16384) // 16 MiB total
  let pool1 = match
    MtPool::open({
      workers: 1,
      chunk_size: 16,
      deadline_ms: 15000,
      worker_bin: "",
    }) {
    Ok(p) => p
    Err(e) => fail("serial open failed: \{e}")
  }
  assert_eq(pool1.worker_pids().length(), 0)
  match pool1.run_batch(Sha256, heavy, deadline_ms=1) {
    Err(DeadlineExceeded(elapsed)) => assert_true(elapsed >= 1)
    Ok(_) => fail("expected DeadlineExceeded on W=1 heavy batch with deadline_ms=1")
    Err(e) => fail("expected DeadlineExceeded on W=1, got \{e}")
  }
  assert_false(pool1.is_open())

  // 2. Pool-configured deadline_ms=1 inherited on serial batch -> DeadlineExceeded.
  let pool2 = match
    MtPool::open({
      workers: 1,
      chunk_size: 16,
      deadline_ms: 1,
      worker_bin: "",
    }) {
    Ok(p) => p
    Err(e) => fail("serial open pool2 failed: \{e}")
  }
  match pool2.run_batch(Sha256, heavy) {
    Err(DeadlineExceeded(elapsed)) => assert_true(elapsed >= 1)
    Ok(_) => fail("expected DeadlineExceeded on W=1 inherited deadline_ms=1")
    Err(e) => fail("expected DeadlineExceeded on W=1 inherited deadline, got \{e}")
  }
  assert_false(pool2.is_open())

  // 3. Cancelled serial pool rejects both non-empty and empty batches with Cancelled.
  let pool3 = match
    MtPool::open({
      workers: 1,
      chunk_size: 8,
      deadline_ms: 15000,
      worker_bin: "",
    }) {
    Ok(p) => p
    Err(e) => fail("serial open pool3 failed: \{e}")
  }
  pool3.cancel()
  assert_false(pool3.is_open())
  match pool3.run_batch(Sha256, [b"abc"]) {
    Err(Cancelled) => ()
    Ok(_) => fail("expected Cancelled on W=1 non-empty batch, got Ok")
    Err(e) => fail("expected Cancelled on W=1 non-empty batch, got \{e}")
  }
  match pool3.run_batch(Sha256, []) {
    Err(Cancelled) => ()
    Ok(_) => fail("expected Cancelled on W=1 empty batch, got Ok")
    Err(e) => fail("expected Cancelled on W=1 empty batch, got \{e}")
  }
  assert_eq(wb_sfmt_count_open_fds(), fd_before)
}

///|
test "native A8/E2: parallel pool FullReverify and SpotCheckEvery match serial receipt on ECDSA + SHA-256" {
  let fd_before = wb_sfmt_count_open_fds()
  let bin = resolve_worker_bin()
  let pool = match
    MtPool::open({
      workers: 2,
      chunk_size: 4,
      deadline_ms: 15000,
      worker_bin: bin,
    }) {
    Ok(p) => p
    Err(e) => fail("failed to open native pool for A8/E2 test: \{e}")
  }
  pool.set_verify_ok_policy(FullReverify)
  assert_eq(pool.verify_ok_policy(), FullReverify)

  let sha_items : Array[Bytes] = []
  for i = 0; i < 12; i = i + 1 {
    sha_items.push(Bytes::make(32, (i + 1).to_byte()))
  }
  let serial_sha = run_batch_serial(Sha256, sha_items).unwrap()
  let full_sha = pool.run_batch(Sha256, sha_items).unwrap()
  assert_eq(full_sha.canonical_digest, serial_sha.canonical_digest)
  assert_eq(full_sha.first_error_slot, -1)

  let spot_sha = pool.run_batch(
    Sha256,
    sha_items,
    verify_ok_policy=SpotCheckEvery(2),
  ).unwrap()
  assert_eq(spot_sha.canonical_digest, serial_sha.canonical_digest)

  // Invalid SpotCheckEvery(0) fails closed
  match pool.run_batch(Sha256, sha_items, verify_ok_policy=SpotCheckEvery(0)) {
    Err(InvalidConfig(_)) => ()
    Ok(_) => fail("expected InvalidConfig for SpotCheckEvery(0), got Ok")
    Err(e) => fail("expected InvalidConfig for SpotCheckEvery(0), got \{e}")
  }

  pool.close()
  assert_eq(wb_sfmt_count_open_fds(), fd_before)
}

///|
test "native R9: BIP-340 Schnorr & ECDSA W-invariance (W=1,2,4,8,16), exact localization, buffer reuse & worker-loss" {
  let fd_before = wb_sfmt_count_open_fds()
  let bin = resolve_worker_bin()
  let base_bip340 = wb_bip340_valid_items()

  // Build 160-item all-valid BIP-340 batch, 1-bad-sig batch, and mixed malformed+bad batch.
  let bip_valid : Array[Bytes] = Array(capacity=160)
  for i = 0; i < 160; i = i + 1 {
    bip_valid.push(base_bip340[i % base_bip340.length()])
  }
  let bad_tv0 = encode_verify_triple_item(
    hex_lit("f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9"),
    flip_first_byte(
      hex_lit("0000000000000000000000000000000000000000000000000000000000000000"),
    ),
    hex_lit(
      "e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca821525f66a4a85ea8b71e482a74f382d2ce5ebeee8fdb2172f477df4900d310536c0",
    ),
  )
  let bip_one_bad : Array[Bytes] = Array(capacity=160)
  for i = 0; i < 160; i = i + 1 {
    bip_one_bad.push(
      if i == 77 { bad_tv0 } else { base_bip340[i % base_bip340.length()] },
    )
  }
  let tv05_offcurve = encode_verify_triple_item(
    hex_lit("eefdea4cdb677750a420fee807eacf21eb9898ae79b9768766e4faa04a2d4a34"),
    hex_lit("243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89"),
    hex_lit(
      "6cff5c3ba86c69ea4b7376f31a9bcb4f74c1976089b2d9963da2e5543e17776969e89b4c5564d00349106b8497785dd7d1d713a8ae82b32fa79d5f7fc407d39b",
    ),
  )
  let s_zero_bip = encode_verify_triple_item(
    hex_lit("f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9"),
    hex_lit("0000000000000000000000000000000000000000000000000000000000000000"),
    hex_lit(
      "e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca82150000000000000000000000000000000000000000000000000000000000000000",
    ),
  )
  let bip_mixed : Array[Bytes] = Array(capacity=96)
  for i = 0; i < 96; i = i + 1 {
    if i == 5 {
      bip_mixed.push(tv05_offcurve)
    } else if i == 23 {
      bip_mixed.push(bad_tv0)
    } else if i == 41 {
      bip_mixed.push(s_zero_bip)
    } else if i == 67 {
      bip_mixed.push(b"\x00\x01")
    } else if i == 95 {
      bip_mixed.push(bad_tv0)
    } else {
      bip_mixed.push(base_bip340[i % base_bip340.length()])
    }
  }

  // Serial references computed via run_batch_serial AND verified item-by-item
  // for BOTH default exact Bip340SchnorrVerify (7U) AND opt-in probabilistic
  // Bip340SchnorrBatchProbabilistic (8U).
  let ref_valid = run_batch_serial(Bip340SchnorrVerify, bip_valid).unwrap()
  assert_eq(ref_valid.first_error_slot, -1)
  let ref_one_bad = run_batch_serial(Bip340SchnorrVerify, bip_one_bad).unwrap()
  assert_eq(ref_one_bad.first_error_slot, 77)
  let ref_mixed = run_batch_serial(Bip340SchnorrVerify, bip_mixed).unwrap()
  assert_eq(ref_mixed.first_error_slot, 5)
  for i = 0; i < bip_mixed.length(); i = i + 1 {
    let (ec, ep) = eval_op_item(Bip340SchnorrVerify, bip_mixed[i])
    assert_eq(ref_mixed.verdicts[i].code, ec)
    assert_eq(ref_mixed.verdicts[i].payload, ep)
  }

  let ref_prob_valid = run_batch_serial(Bip340SchnorrBatchProbabilistic, bip_valid).unwrap()
  assert_eq(ref_prob_valid.first_error_slot, -1)
  assert_eq(ref_prob_valid.verdicts, ref_valid.verdicts)
  assert_true(ref_prob_valid.canonical_digest != ref_valid.canonical_digest)
  let ref_prob_one_bad = run_batch_serial(
    Bip340SchnorrBatchProbabilistic,
    bip_one_bad,
  ).unwrap()
  assert_eq(ref_prob_one_bad.first_error_slot, 77)
  assert_eq(ref_prob_one_bad.verdicts, ref_one_bad.verdicts)
  let ref_prob_mixed = run_batch_serial(
    Bip340SchnorrBatchProbabilistic,
    bip_mixed,
  ).unwrap()
  assert_eq(ref_prob_mixed.first_error_slot, 5)
  assert_eq(ref_prob_mixed.verdicts, ref_mixed.verdicts)

  // ECDSA mixed chunks (k1 CIP-49 + P-256 DER with s=0, bad sig, malformed).
  let k1_pub = hex_lit(
    "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
  )
  let k1_dig = hex_lit(
    "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
  )
  let k1_sig64 = hex_lit(
    "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d65013a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  let k1_s_zero = hex_lit(
    "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d65010000000000000000000000000000000000000000000000000000000000000000",
  )
  let ecdsa_k1_mix : Array[Bytes] = Array(capacity=140)
  for i = 0; i < 140; i = i + 1 {
    if i == 19 {
      ecdsa_k1_mix.push(encode_verify_triple_item(k1_pub, k1_dig, k1_s_zero))
    } else if i == 73 {
      ecdsa_k1_mix.push(
        encode_verify_triple_item(k1_pub, flip_first_byte(k1_dig), k1_sig64),
      )
    } else if i == 129 {
      ecdsa_k1_mix.push(encode_verify_triple_item(b"\x02\x00", k1_dig, k1_sig64))
    } else {
      ecdsa_k1_mix.push(encode_verify_triple_item(k1_pub, k1_dig, k1_sig64))
    }
  }
  let ref_k1 = run_batch_serial(EcdsaSecp256k1Cip49, ecdsa_k1_mix).unwrap()
  assert_eq(ref_k1.first_error_slot, 19)

  // Sweep W = 1, 2, 4, 8, 16 with auto-default chunk_size=0 (64 ECDSA / 128 Schnorr)
  // and verify 100% W-invariant canonical digests + exact per-slot verdicts + buffer reuse!
  for w in [1, 2, 4, 8, 16] {
    let pool = MtPool::open(
      MtBatchConfig::default(workers=w, chunk_size=0, deadline_ms=30000, worker_bin=bin),
    ).unwrap()

    let r1 = pool.run_batch(Bip340SchnorrVerify, bip_valid).unwrap()
    assert_eq(
      r1.chunk_size,
      adaptive_auto_chunk_size(Bip340SchnorrVerify, bip_valid.length(), w),
    )
    assert_eq(r1.first_error_slot, -1)
    assert_eq(r1.canonical_digest, ref_valid.canonical_digest)
    assert_eq(r1.verdicts, ref_valid.verdicts)

    let r2 = pool.run_batch(Bip340SchnorrVerify, bip_one_bad).unwrap()
    assert_eq(r2.first_error_slot, 77)
    assert_eq(r2.canonical_digest, ref_one_bad.canonical_digest)
    assert_eq(r2.verdicts, ref_one_bad.verdicts)

    let r3 = pool.run_batch(Bip340SchnorrVerify, bip_mixed).unwrap()
    assert_eq(r3.first_error_slot, 5)
    assert_eq(r3.canonical_digest, ref_mixed.canonical_digest)
    assert_eq(r3.verdicts, ref_mixed.verdicts)

    let r4 = pool.run_batch(EcdsaSecp256k1Cip49, ecdsa_k1_mix).unwrap()
    assert_eq(
      r4.chunk_size,
      adaptive_auto_chunk_size(EcdsaSecp256k1Cip49, ecdsa_k1_mix.length(), w),
    )
    assert_eq(r4.first_error_slot, 19)
    assert_eq(r4.canonical_digest, ref_k1.canonical_digest)
    assert_eq(r4.verdicts, ref_k1.verdicts)

    // FullReverify policy on exact BIP-340 on same persistent pool (buffer reuse).
    let r5 = pool.run_batch(
      Bip340SchnorrVerify,
      bip_one_bad,
      verify_ok_policy=FullReverify,
    ).unwrap()
    assert_eq(r5.canonical_digest, ref_one_bad.canonical_digest)

    // Opt-in probabilistic 128-bit batch BIP-340 across W=1..16 (all-valid + fallback + W-invariance).
    let rp1 = pool.run_batch(Bip340SchnorrBatchProbabilistic, bip_valid).unwrap()
    assert_eq(
      rp1.chunk_size,
      adaptive_auto_chunk_size(
        Bip340SchnorrBatchProbabilistic,
        bip_valid.length(),
        w,
      ),
    )
    assert_eq(rp1.first_error_slot, -1)
    assert_eq(rp1.canonical_digest, ref_prob_valid.canonical_digest)
    assert_eq(rp1.verdicts, ref_valid.verdicts)

    let rp2 = pool.run_batch(Bip340SchnorrBatchProbabilistic, bip_one_bad).unwrap()
    assert_eq(rp2.first_error_slot, 77)
    assert_eq(rp2.canonical_digest, ref_prob_one_bad.canonical_digest)
    assert_eq(rp2.verdicts, ref_one_bad.verdicts)

    let rp3 = pool.run_batch(Bip340SchnorrBatchProbabilistic, bip_mixed).unwrap()
    assert_eq(rp3.first_error_slot, 5)
    assert_eq(rp3.canonical_digest, ref_prob_mixed.canonical_digest)
    assert_eq(rp3.verdicts, ref_mixed.verdicts)

    let rp4 = pool.run_batch(
      Bip340SchnorrBatchProbabilistic,
      bip_one_bad,
      verify_ok_policy=FullReverify,
    ).unwrap()
    assert_eq(rp4.canonical_digest, ref_prob_one_bad.canonical_digest)

    pool.close()
  }

  // Worker-loss handling on Bip340SchnorrVerify: SIGKILL worker 0 -> fail-closed WorkerLost.
  let pool_kill = MtPool::open({
    workers: 4,
    chunk_size: 16,
    deadline_ms: 10000,
    worker_bin: bin,
  }).unwrap()
  let pids = pool_kill.worker_pids()
  assert_eq(pids.length(), 4)
  let _ = wb_sfmt_signal_pidfd(pool_kill.pidfds[0], 9)
  let kill_res = pool_kill.run_batch(Bip340SchnorrVerify, bip_valid)
  match kill_res {
    Err(WorkerLost(_, _, _)) => ()
    Ok(_) => fail("expected WorkerLost after killing BIP-340 worker, got Ok")
    Err(e) => fail("expected WorkerLost after killing BIP-340 worker, got \{e}")
  }
  assert_false(pool_kill.is_open())
  assert_true(pool_kill.last_reap_rc() >= 0)
  pool_kill.close()
  assert_eq(wb_sfmt_count_open_fds(), fd_before)
}

///|
test "V032-H-032/033/034: owned-FD gate, public-table scope record, adaptive chunking & exact vs probabilistic scheduling parity" {
  let fd_before = wb_sfmt_count_open_fds()
  let bin = resolve_worker_bin()

  // V032-H-033: Public table identity record distinguishes 8-KAT attestation from raw 192 KiB image.
  let rec = compute_public_table_identity_record().unwrap()
  assert_eq(rec.attestation_scope, "8-kat-self-check-non-raw-table-image")
  assert_false(rec.covers_raw_table_image)
  assert_eq(rec.kat_count, 8)
  assert_eq(rec.v3_wire_digest, verify_public_tables_and_digest().unwrap())
  assert_eq(
    @crypto_codec.bytes_to_hex(rec.v3_wire_digest),
    "aa6136bdb71780b929b5fb09c986d51adabd2d8150a8aac9d8aa8329c570d974",
  )
  assert_eq(rec.v4_extended_kat_digest.length(), 32)
  assert_true(rec.v4_extended_kat_digest != rec.v3_wire_digest)

  // V032-H-032 negative control: invalid / non-owned FD rejected fail-closed at startup.
  let bad_fds : FixedArray[Int] = [-1]
  let bad_pids : FixedArray[Int] = [-1]
  let bad_pidfds : FixedArray[Int] = [-1]
  let build_dig = sfmt_file_sha256(bin).unwrap()
  match
    run_ready_handshake_on_fds(
      bad_fds,
      bad_pids,
      bad_pidfds,
      1,
      0,
      16,
      5000,
      build_dig,
      rec.v3_wire_digest,
    ) {
    Err(SpawnFailed(_)) => ()
    Ok(_) => fail("expected SpawnFailed on invalid liveness FD, got Ok")
    Err(e) => fail("expected SpawnFailed on invalid liveness FD, got \{e}")
  }

  // V032-H-034: adaptive chunking formula bounds + exact (7U) vs probabilistic (8U) scheduling parity.
  assert_eq(adaptive_auto_chunk_size(Bip340SchnorrVerify, 4096, 24), 43)
  assert_eq(adaptive_auto_chunk_size(EcdsaSecp256k1Cip49, 1000, 24), 16)
  assert_eq(adaptive_auto_chunk_size(Bip340SchnorrVerify, 8192, 1), 128)
  assert_eq(adaptive_auto_chunk_size(ConwayUtxoPrecheck, 4000, 16), 16)

  let base = wb_bip340_valid_items()
  // Grouped fixture (repeated key/vector) + distinct-vector cycling fixture.
  let grouped : Array[Bytes] = Array(capacity=192)
  let distinct : Array[Bytes] = Array(capacity=192)
  for i = 0; i < 192; i = i + 1 {
    grouped.push(base[0])
    distinct.push(base[i % base.length()])
  }
  let ref_grp_exact = run_batch_serial(Bip340SchnorrVerify, grouped).unwrap()
  let ref_grp_prob = run_batch_serial(Bip340SchnorrBatchProbabilistic, grouped).unwrap()
  let ref_dst_exact = run_batch_serial(Bip340SchnorrVerify, distinct).unwrap()
  let ref_dst_prob = run_batch_serial(Bip340SchnorrBatchProbabilistic, distinct).unwrap()
  assert_true(ref_grp_exact.canonical_digest != ref_grp_prob.canonical_digest)
  assert_true(ref_dst_exact.canonical_digest != ref_dst_prob.canonical_digest)

  for w in [1, 2, 4] {
    let pool = MtPool::open(
      MtBatchConfig::default(workers=w, chunk_size=0, deadline_ms=30000, worker_bin=bin),
    ).unwrap()
    let ge = pool.run_batch(Bip340SchnorrVerify, grouped).unwrap()
    let gp = pool.run_batch(Bip340SchnorrBatchProbabilistic, grouped).unwrap()
    let de = pool.run_batch(Bip340SchnorrVerify, distinct).unwrap()
    let dp = pool.run_batch(Bip340SchnorrBatchProbabilistic, distinct).unwrap()
    assert_eq(ge.canonical_digest, ref_grp_exact.canonical_digest)
    assert_eq(gp.canonical_digest, ref_grp_prob.canonical_digest)
    assert_eq(de.canonical_digest, ref_dst_exact.canonical_digest)
    assert_eq(dp.canonical_digest, ref_dst_prob.canonical_digest)
    assert_eq(ge.verdicts, gp.verdicts)
    assert_eq(de.verdicts, dp.verdicts)
    pool.close()
  }

  // Epoch saturation fails closed without wrapping.
  let sat_pool = MtPool::open(
    MtBatchConfig::default(workers=1, chunk_size=16, deadline_ms=5000, worker_bin=bin),
  ).unwrap()
  sat_pool.epoch = 0xFFFF_FFFF_FFFF_FFFFUL
  match sat_pool.run_batch(Sha256, [b"abc"]) {
    Err(ProtocolError(_)) => ()
    Ok(_) => fail("expected ProtocolError on saturated epoch, got Ok")
    Err(e) => fail("expected ProtocolError on saturated epoch, got \{e}")
  }
  assert_false(sat_pool.is_open())
  assert_eq(wb_sfmt_count_open_fds(), fd_before)
}

///|
/// R1-09 & B-06 & R1-28: Linux `pidfd` stable process identity distinguishes
/// `CONFIRMED_EXITED`, `RETRYABLE_STILL_RUNNING` (quarantines with retained `pidfd`,
/// safe retry via `pidfd_send_signal`, refuses `run_batch` while quarantined), and
/// `OWNERSHIP_LOST` (closes `pidfd`, never re-signals numeric PID, refuses pool reuse,
/// and NEVER permanently blocks future `MtPool::open`); live native frame decoder
/// enforces `start_slot + item_count <= INT32_MAX` and `op_kind == 0` on control frames.
test "R1-09 & B-06 & R1-28: Linux pidfd 3-state reap (CONFIRMED/RETRYABLE/OWNERSHIP_LOST), non-blocking startup, and C11 overflow/control-op header bounds" {
  let fd_before = wb_sfmt_count_open_fds()
  let bin = resolve_worker_bin()

  // 1. Live C11 wire-header bounds check in `decode_header_from_fixed` + `decode_header` (`B-06`, `R1-28`).
  let bad_ready = FixedArray::make(SFMT_HEADER_BYTES, b'\x00')
  write_header_into(bad_ready, MSG_READY, 0UL, 0U, 0, 0, 71) // READY payload_len must be 72!
  match decode_header_from_fixed(bad_ready, SFMT_HEADER_BYTES) {
    Err(ProtocolError(_)) => ()
    Ok(_) => fail("expected C11 header check to reject READY payload_len=71")
    Err(e) => fail("expected ProtocolError on READY payload_len=71, got \{e}")
  }
  // B-06: Nonzero op_kind on MSG_READY (1), MSG_SHUTDOWN (4), and MSG_ERROR (5) MUST fail closed!
  for ctrl_mt in [MSG_READY, MSG_SHUTDOWN, MSG_ERROR] {
    let ctrl_hdr = FixedArray::make(SFMT_HEADER_BYTES, b'\x00')
    let plen = if ctrl_mt == MSG_READY { SFMT_READY_PAYLOAD_BYTES } else { 0 }
    write_header_into(ctrl_hdr, ctrl_mt, 0UL, 1U, 0, 0, plen)
    match decode_header_from_fixed(ctrl_hdr, SFMT_HEADER_BYTES) {
      Err(ProtocolError(_)) => ()
      _ => fail("expected C11 header check to reject nonzero op_kind on msg_type=\{ctrl_mt}")
    }
    match decode_header(Bytes::from_array(ctrl_hdr)) {
      Err(ProtocolError(_)) => ()
      _ => fail("expected decode_header to reject nonzero op_kind on msg_type=\{ctrl_mt}")
    }
  }
  // B-06: start_slot + item_count > INT32_MAX overflow MUST fail closed!
  let ovf_hdr = FixedArray::make(SFMT_HEADER_BYTES, b'\x00')
  write_header_into(ovf_hdr, MSG_CHUNK_REQ, 1UL, 1U, 0x7FFF_FFF0, 0x10, 16)
  match decode_header_from_fixed(ovf_hdr, SFMT_HEADER_BYTES) {
    Err(ProtocolError(_)) => ()
    _ => fail("expected C11 header check to reject start_slot + item_count > INT32_MAX")
  }
  match decode_header(Bytes::from_array(ovf_hdr)) {
    Err(ProtocolError(_)) => ()
    _ => fail("expected decode_header to reject start_slot + item_count > INT32_MAX")
  }
  let bad_op = FixedArray::make(SFMT_HEADER_BYTES, b'\x00')
  write_header_into(bad_op, MSG_CHUNK_REQ, 1UL, 99U, 0, 1, 16) // invalid op_kind=99
  match decode_header_from_fixed(bad_op, SFMT_HEADER_BYTES) {
    Err(ProtocolError(_)) => ()
    Ok(_) => fail("expected C11 header check to reject invalid op_kind=99")
    Err(e) => fail("expected ProtocolError on invalid op_kind=99, got \{e}")
  }
  let good_req = FixedArray::make(SFMT_HEADER_BYTES, b'\x00')
  write_header_into(good_req, MSG_CHUNK_REQ, 1UL, 1U, 0x7FFF_FFF0, 0x0F, 16)
  match decode_header_from_fixed(good_req, SFMT_HEADER_BYTES) {
    Ok(h) => {
      assert_eq(h.msg_type, MSG_CHUNK_REQ)
      assert_eq(h.op_kind, 1U)
      assert_eq(h.payload_len, 16)
    }
    Err(e) => fail("expected valid CHUNK_REQ header to pass live C11 check, got \{e}")
  }

  // 2. R1-09: `RETRYABLE_STILL_RUNNING` -> pool quarantines with retained stable `pidfd`
  //    (refusing `run_batch`), then safe `pidfd` retry with SIGKILL confirms `CONFIRMED_EXITED`!
  let pool = MtPool::open(
    MtBatchConfig::default(workers=2, chunk_size=16, deadline_ms=10000, worker_bin=bin),
  ).unwrap()
  let real_pids = pool.worker_pids()
  assert_eq(real_pids.length(), 2)
  assert_true(pool.pidfds[0] >= 0 && pool.pidfds[1] >= 0)
  let real_pid0 = pool.pids[0]
  let real_pid1 = pool.pids[1]
  // Pause worker 1 via pidfd_send_signal SIGSTOP (19) so a graceful-only teardown (`flags=0`)
  // cleanly observes CONFIRMED_EXITED on worker 0 and RETRYABLE_STILL_RUNNING on worker 1!
  assert_eq(wb_sfmt_signal_pidfd(pool.pidfds[1], 19), 0)
  teardown_and_reap_with_flags(pool, 5, 0)
  assert_true(pool.is_quarantined())
  assert_false(pool.has_ownership_lost())
  assert_false(pool.is_open())
  assert_eq(pool.pidfds[0], -1) // worker 0 confirmed exited & pidfd closed
  assert_true(pool.pidfds[1] >= 0) // worker 1 stable pidfd retained for safe retry
  assert_eq(wb_sfmt_pid_is_alive(real_pid0), 0)
  assert_eq(pool.worker_pids().length(), 1)
  assert_eq(pool.worker_pids()[0], real_pid1)
  // Quarantined pool MUST refuse any batch execution!
  // Note: `run_batch` triggers `teardown_and_reap` before returning Err(ProtocolError("...quarantined...")),
  // so verify refusal AND clean pidfd SIGKILL convergence right here!
  match pool.run_batch(Sha256, [b"quarantined"]) {
    Err(ProtocolError(msg)) => assert_true(msg.contains("quarantined"))
    Ok(_) => fail("expected quarantined pool to refuse run_batch")
    Err(e) => fail("expected ProtocolError from quarantined pool, got \{e}")
  }
  // Because `run_batch` ran `teardown_and_reap(self, 20)` with SIGKILL over the retained pidfd,
  // worker 1 is now CONFIRMED_EXITED, pidfd is closed, and quarantine cleared cleanly!
  assert_false(pool.is_quarantined())
  assert_false(pool.has_ownership_lost())
  assert_false(pool.is_open())
  assert_eq(pool.pidfds[1], -1)
  assert_eq(wb_sfmt_pid_is_alive(real_pid1), 0)

  // 3. R1-09: `OWNERSHIP_LOST` disposition on pool teardown closes invalid pidfd,
  //    NEVER signals numeric PIDs, marks `ownership_lost`, and refuses `run_batch`!
  let pool_lost = MtPool::open(
    MtBatchConfig::default(workers=2, chunk_size=16, deadline_ms=10000, worker_bin=bin),
  ).unwrap()
  let real_pfd1 = pool_lost.pidfds[1]
  // Swap slot 1 to an unowned/invalid fd (`99999` -> `EBADF` -> `OWNERSHIP_LOST`),
  // while keeping `real_pfd1` to reap cleanly right after.
  pool_lost.pidfds[1] = 99999
  match pool_lost.retry_reap_and_retire(20) {
    Err(ProtocolError(msg)) => assert_true(msg.contains("OWNERSHIP_LOST"))
    Ok(_) => fail("expected OWNERSHIP_LOST error on invalid pidfd")
    Err(e) => fail("expected ProtocolError(OWNERSHIP_LOST), got \{e}")
  }
  assert_true(pool_lost.has_ownership_lost())
  assert_false(pool_lost.is_quarantined())
  assert_false(pool_lost.is_open())
  assert_eq(pool_lost.pidfds[0], -1)
  assert_eq(pool_lost.pidfds[1], -1)
  match pool_lost.run_batch(Sha256, [b"after-ownership-lost"]) {
    Err(ProtocolError(msg)) => assert_true(msg.contains("OWNERSHIP_LOST"))
    Ok(_) => fail("expected ownership-lost pool to refuse run_batch")
    Err(e) => fail("expected ProtocolError(OWNERSHIP_LOST) from run_batch, got \{e}")
  }
  // Cleanly reap saved real_pfd1 via pidfd API so zero child or FD leaks!
  let clean_arr : FixedArray[Int] = [real_pfd1]
  let clean_disp : FixedArray[Int] = [0]
  assert_eq(
    ffi_sfmt_kill_and_reap_pidfds_tracked(
      clean_arr,
      1,
      20,
      SFMT_REAP_FLAG_ALLOW_SIGKILL,
      clean_disp,
    ),
    1,
  )
  assert_eq(clean_disp[0], SFMT_REAP_CONFIRMED_EXITED)

  // 4. R1-09: Startup failure hitting `OWNERSHIP_LOST` propagates explicit error for
  //    THAT startup attempt, increments `startup_ownership_lost_count`, leaves
  //    `startup_quarantined_pidfds` EMPTY, and NEVER permanently deadlocks `MtPool::open`!
  let lost_before = startup_ownership_lost_count.val
  let s_fds : FixedArray[Int] = [-1]
  let s_pids : FixedArray[Int] = [2147483640]
  let s_pidfds : FixedArray[Int] = [99999]
  let prop_err = reap_startup_or_propagate(
    s_fds,
    s_pids,
    s_pidfds,
    1,
    10,
    HandshakeMismatch("simulated_handshake_fail"),
  )
  match prop_err {
    SpawnFailed(msg) => assert_true(msg.contains("OWNERSHIP_LOST"))
    other => fail("expected SpawnFailed propagating OWNERSHIP_LOST, got \{other}")
  }
  assert_eq(startup_ownership_lost_count.val, lost_before + 1)
  assert_eq(startup_quarantined_pidfds.length(), 0)
  // Opening a fresh pool MUST succeed immediately (no permanent startup wedge on OWNERSHIP_LOST)!
  let pool_after = MtPool::open(
    MtBatchConfig::default(workers=2, chunk_size=16, deadline_ms=10000, worker_bin=bin),
  ).unwrap()
  let ok_res = pool_after.run_batch(Sha256, [b"hello", b"world"]).unwrap()
  assert_eq(ok_res.item_count, 2)
  assert_eq(ok_res.route, IsolatedClone3)
  assert_eq(ok_res.route_marker(), "route=isolated_clone3")
  pool_after.close()
  assert_eq(wb_sfmt_count_open_fds(), fd_before)
}

///|
test "SFC-016/SFC-031/SFC-038: typed clone3 ENOSYS/EPERM/EINVAL refusals and explicit route=serial marker" {
  let worker_bin = resolve_worker_bin()
  let fd_before = wb_sfmt_count_open_fds()
  let bin_bytes = @crypto_codec.utf8_encode_strict(worker_bin) catch {
    _ => fail("worker_bin UTF-8 failed")
  }
  let exec_fd = ffi_sfmt_open_exec_fd(bin_bytes, bin_bytes.length())
  assert_true(exec_fd >= 0)

  let out_fd : FixedArray[Int] = [-1]
  let out_pid : FixedArray[Int] = [-1]
  let out_pidfd : FixedArray[Int] = [-1]

  // 1. Simulated clone3 ENOSYS (38) -> distinct SyscallUnavailable typed error, zero leaked FDs.
  let rc_enosys = wb_sfmt_spawn_worker_fd_test_inject_errno(
    exec_fd, bin_bytes, bin_bytes.length(), 0, 0, 38, out_fd, out_pid, out_pidfd,
  )
  assert_eq(rc_enosys, -38)
  let cls_enosys = ffi_sfmt_last_spawn_failure_class()
  assert_eq(cls_enosys, SFMT_SPAWN_FAIL_CLONE3_ENOSYS)
  match classify_clone3_spawn_error(rc_enosys, cls_enosys, "sim_enosys") {
    WorkerRouteUnavailable(SyscallUnavailable, -38, _) => ()
    other => fail("expected WorkerRouteUnavailable(SyscallUnavailable), got \{other}")
  }

  // 2. Simulated clone3 EPERM (1) -> distinct PolicyDenied typed error.
  let rc_eperm = wb_sfmt_spawn_worker_fd_test_inject_errno(
    exec_fd, bin_bytes, bin_bytes.length(), 0, 0, 1, out_fd, out_pid, out_pidfd,
  )
  assert_eq(rc_eperm, -1)
  let cls_eperm = ffi_sfmt_last_spawn_failure_class()
  assert_eq(cls_eperm, SFMT_SPAWN_FAIL_CLONE3_EPERM)
  match classify_clone3_spawn_error(rc_eperm, cls_eperm, "sim_eperm") {
    WorkerRouteUnavailable(PolicyDenied, -1, _) => ()
    other => fail("expected WorkerRouteUnavailable(PolicyDenied), got \{other}")
  }

  // 3. Simulated clone3 EINVAL (22) -> distinct UnsupportedAbi typed error.
  let rc_einval = wb_sfmt_spawn_worker_fd_test_inject_errno(
    exec_fd, bin_bytes, bin_bytes.length(), 0, 0, 22, out_fd, out_pid, out_pidfd,
  )
  assert_eq(rc_einval, -22)
  let cls_einval = ffi_sfmt_last_spawn_failure_class()
  assert_eq(cls_einval, SFMT_SPAWN_FAIL_CLONE3_EINVAL)
  match classify_clone3_spawn_error(rc_einval, cls_einval, "sim_einval") {
    WorkerRouteUnavailable(UnsupportedAbi, -22, _) => ()
    other => fail("expected WorkerRouteUnavailable(UnsupportedAbi), got \{other}")
  }

  assert_eq(ffi_sfmt_close_fd(exec_fd), 0)

  // 4. Explicit serial configuration via MtPool::open_serial emits route=serial.
  let serial_pool = MtPool::open_serial(chunk_size=8, deadline_ms=5000).unwrap()
  assert_eq(serial_pool.route(), Serial)
  let s_rec = serial_pool.run_batch(Sha256, [b"alpha", b"beta"]).unwrap()
  assert_eq(s_rec.route, Serial)
  assert_eq(s_rec.route_marker(), "route=serial")
  assert_eq(s_rec.workers_used, 1)
  serial_pool.close()

  // 5. Direct run_batch_serial also emits route=serial.
  let ref_rec = run_batch_serial(Sha256, [b"alpha", b"beta"]).unwrap()
  assert_eq(ref_rec.route, Serial)
  assert_eq(ref_rec.route_marker(), "route=serial")
  assert_eq(ref_rec.canonical_digest, s_rec.canonical_digest)

  // 6. Isolated clone3 pool emits route=isolated_clone3 and matches serial digest byte-for-byte.
  let iso_pool = MtPool::open(
    MtBatchConfig::default(workers=2, chunk_size=8, deadline_ms=10000, worker_bin=worker_bin),
  ).unwrap()
  assert_eq(iso_pool.route(), IsolatedClone3)
  let i_rec = iso_pool.run_batch(Sha256, [b"alpha", b"beta"]).unwrap()
  assert_eq(i_rec.route, IsolatedClone3)
  assert_eq(i_rec.route_marker(), "route=isolated_clone3")
  assert_eq(i_rec.canonical_digest, ref_rec.canonical_digest)
  iso_pool.close()

  assert_eq(wb_sfmt_count_open_fds(), fd_before)
}

///|
test "SFC-015: single absolute startup deadline enforced end-to-end through MtPool::open" {
  let worker_bin = resolve_worker_bin()
  let fd_before = wb_sfmt_count_open_fds()

  // 1. Pre-exec stall exceeding a short configured pool startup budget MUST
  //    abort with DeadlineExceeded well before the stall duration (and well
  //    below the legacy 5000ms per-child timeout), leaving zero quarantined
  //    workers and zero leaked FDs.
  wb_test_pre_exec_delay_ms.val = 800
  wb_test_launch_reap_flags.val = SFMT_REAP_FLAG_ALLOW_SIGKILL
  let t0 = monotonic_ms()
  let res1 = MtPool::open(
    MtBatchConfig::default(
      workers=2,
      chunk_size=8,
      deadline_ms=80,
      worker_bin=worker_bin,
    ),
  )
  let t1 = monotonic_ms()
  wb_test_pre_exec_delay_ms.val = 0
  match res1 {
    Err(DeadlineExceeded(elapsed)) => {
      assert_true(elapsed >= 50)
      assert_true(t1 - t0 < 500L)
    }
    Ok(p) => {
      p.close()
      fail("stalled pre-exec launch must not open pool past 80ms startup deadline")
    }
    Err(e) => fail("expected DeadlineExceeded on stalled pre-exec launch, got \{e}")
  }
  assert_eq(startup_quarantine_total_count(), 0)
  assert_eq(wb_sfmt_count_open_fds(), fd_before)

  // 2. Cumulative multi-worker pre-exec stall shares ONE absolute startup
  //    deadline across workers: 2 workers x 110ms = 220ms > 160ms budget MUST
  //    fail closed with DeadlineExceeded (a per-worker timeout would have
  //    wrongly allowed both spawns to succeed in 220ms).
  wb_test_pre_exec_delay_ms.val = 110
  wb_test_launch_reap_flags.val = SFMT_REAP_FLAG_ALLOW_SIGKILL
  let t2 = monotonic_ms()
  let res2 = MtPool::open(
    MtBatchConfig::default(
      workers=2,
      chunk_size=8,
      deadline_ms=160,
      worker_bin=worker_bin,
    ),
  )
  let t3 = monotonic_ms()
  wb_test_pre_exec_delay_ms.val = 0
  match res2 {
    Err(DeadlineExceeded(elapsed)) => {
      assert_true(elapsed >= 130)
      assert_true(t3 - t2 < 500L)
    }
    Ok(p) => {
      p.close()
      fail("cumulative 2x110ms spawn must not succeed under 160ms shared startup deadline")
    }
    Err(e) => fail("expected DeadlineExceeded on cumulative spawn stall, got \{e}")
  }
  assert_eq(startup_quarantine_total_count(), 0)
  assert_eq(wb_sfmt_count_open_fds(), fd_before)

  // 3. Remaining startup budget carries directly from spawn into the READY
  //    handshake: 2 workers x 100ms pre-exec (~200ms) + silent ELF binary
  //    under a 250ms total budget MUST time out around ~250ms (NOT 200+250=450ms).
  let slow_path = "/tmp/sfmt_wb_slow_ready_" +
    wb_sfmt_getpid().to_string() +
    ".exe"
  let mk_cmd = "printf '#include <unistd.h>\\nint main(void){for(;;)pause();}\\n' | cc -x c - -o " +
    wb_shell_single_quote(slow_path) +
    " && chmod 700 " +
    wb_shell_single_quote(slow_path)
  assert_eq(wb_libc_system(wb_cstr(mk_cmd)), 0)
  wb_test_pre_exec_delay_ms.val = 100
  wb_test_launch_reap_flags.val = SFMT_REAP_FLAG_ALLOW_SIGKILL
  let t4 = monotonic_ms()
  let res3 = MtPool::open(
    MtBatchConfig::default(
      workers=2,
      chunk_size=8,
      deadline_ms=250,
      worker_bin=slow_path,
    ),
  )
  let t5 = monotonic_ms()
  wb_test_pre_exec_delay_ms.val = 0
  let _ = wb_libc_system(wb_cstr("rm -f " + wb_shell_single_quote(slow_path)))
  match res3 {
    Err(DeadlineExceeded(elapsed)) => {
      assert_true(elapsed >= 220)
      assert_true(t5 - t4 < 390L)
    }
    Ok(p) => {
      p.close()
      fail("silent slow worker must not open pool")
    }
    Err(e) => fail("expected DeadlineExceeded across spawn+READY budget, got \{e}")
  }
  assert_eq(startup_quarantine_total_count(), 0)
  assert_eq(wb_sfmt_count_open_fds(), fd_before)
}

///|
test "SFC-015/SFC-038: unified C+MoonBit pidfd quarantine retry, confirmed reap, and queue-full reservation" {
  let worker_bin = resolve_worker_bin()
  let fd_before = wb_sfmt_count_open_fds()
  let bin_bytes = @crypto_codec.utf8_encode_strict(worker_bin) catch {
    _ => fail("worker_bin UTF-8 failed")
  }

  // 1. Real MtPool::open launch cleanup leaving a RETRYABLE_STILL_RUNNING worker
  //    MUST retain its pidfd in C quarantine (never closing it), refuse graceful-only
  //    quarantine retry, and then be drained to CONFIRMED_EXITED by the next MtPool::open!
  wb_test_pre_exec_delay_ms.val = 5000
  wb_test_launch_reap_flags.val = 0
  let q_res = MtPool::open(
    MtBatchConfig::default(
      workers=2,
      chunk_size=8,
      deadline_ms=30,
      worker_bin=worker_bin,
    ),
  )
  wb_test_pre_exec_delay_ms.val = 0
  wb_test_launch_reap_flags.val = SFMT_REAP_FLAG_ALLOW_SIGKILL
  match q_res {
    Err(SpawnFailed(msg)) => assert_true(msg.contains("c_quarantined=1"))
    Ok(p) => {
      p.close()
      fail("stalled launch with RETRYABLE_STILL_RUNNING cleanup must not succeed")
    }
    Err(e) => fail("expected SpawnFailed reporting c_quarantined=1, got \{e}")
  }
  assert_eq(ffi_sfmt_quarantined_spawn_pidfd_count(), 1)
  assert_eq(startup_quarantine_total_count(), 1)
  assert_eq(wb_sfmt_count_open_fds(), fd_before + 1)

  // Graceful-only unified retry MUST retain the live pidfd without closing it.
  match retry_reap_startup_quarantine_with_flags(5, 0) {
    Err(SpawnFailed(msg)) => assert_true(msg.contains("c=1"))
    Ok(n) => fail("graceful-only quarantine retry must retain live worker, got Ok(\{n})")
    Err(e) => fail("expected SpawnFailed from graceful-only retry, got \{e}")
  }
  assert_eq(ffi_sfmt_quarantined_spawn_pidfd_count(), 1)
  assert_eq(wb_sfmt_count_open_fds(), fd_before + 1)

  // Next MtPool::open drains unified quarantine via SIGKILL and succeeds cleanly.
  let recovered_pool = MtPool::open(
    MtBatchConfig::default(
      workers=2,
      chunk_size=8,
      deadline_ms=10000,
      worker_bin=worker_bin,
    ),
  ).unwrap()
  assert_eq(ffi_sfmt_quarantined_spawn_pidfd_count(), 0)
  assert_eq(startup_quarantine_total_count(), 0)
  let rec1 = recovered_pool.run_batch(Sha256, [b"quarantine", b"recovered"]).unwrap()
  assert_eq(rec1.item_count, 2)
  assert_eq(rec1.route, IsolatedClone3)
  recovered_pool.close()
  assert_eq(wb_sfmt_count_open_fds(), fd_before)

  // 2. Simultaneous MoonBit startup_quarantined_pidfds + C launch quarantine
  //    entries are both retained on graceful retry and both confirmed reaped together.
  let out_fd : FixedArray[Int] = [-1]
  let out_pid : FixedArray[Int] = [-1]
  let out_pidfd : FixedArray[Int] = [-1]
  assert_eq(
    wb_sfmt_spawn_worker(
      bin_bytes,
      bin_bytes.length(),
      0,
      0,
      out_fd,
      out_pid,
      out_pidfd,
    ),
    0,
  )
  let mbt_q_pid = out_pid[0]
  let mbt_q_pfd = out_pidfd[0]
  assert_eq(wb_sfmt_signal_pidfd(mbt_q_pfd, 19), 0) // SIGSTOP so graceful reap retains it
  assert_eq(ffi_sfmt_close_fd(out_fd[0]), 0)
  startup_quarantined_pidfds.push(mbt_q_pfd)

  let exec_fd = ffi_sfmt_open_exec_fd(bin_bytes, bin_bytes.length())
  assert_true(exec_fd >= 0)
  let c_rc = ffi_sfmt_spawn_worker_fd_test_launch_stall(
    exec_fd,
    bin_bytes,
    bin_bytes.length(),
    0,
    0,
    15,
    5000,
    0,
    out_fd,
    out_pid,
    out_pidfd,
  )
  assert_true(c_rc < 0)
  assert_eq(ffi_sfmt_close_fd(exec_fd), 0)
  assert_eq(startup_quarantined_pidfds.length(), 1)
  assert_eq(ffi_sfmt_quarantined_spawn_pidfd_count(), 1)
  assert_eq(startup_quarantine_total_count(), 2)
  assert_eq(wb_sfmt_count_open_fds(), fd_before + 2)

  match retry_reap_startup_quarantine_with_flags(5, 0) {
    Err(SpawnFailed(msg)) => assert_true(msg.contains("mbt=1, c=1"))
    Ok(n) => fail("expected both quarantines retained on graceful retry, got Ok(\{n})")
    Err(e) => fail("expected SpawnFailed(mbt=1, c=1), got \{e}")
  }
  assert_eq(startup_quarantine_total_count(), 2)
  assert_eq(wb_sfmt_count_open_fds(), fd_before + 2)

  let reaped_both = retry_reap_startup_quarantine().unwrap()
  assert_eq(reaped_both, 2)
  assert_eq(startup_quarantine_total_count(), 0)
  assert_eq(wb_sfmt_pid_is_alive(mbt_q_pid), 0)
  assert_eq(wb_sfmt_count_open_fds(), fd_before)

  // 3. Queue-full (64/64) fail-closed pre-launch reservation: fill all 64 slots,
  //    confirm 65th launch refuses BEFORE clone3 without closing/dropping any
  //    retained pidfd, then confirm MtPool::open drains all 64/64 cleanly!
  let exec_fd2 = ffi_sfmt_open_exec_fd(bin_bytes, bin_bytes.length())
  assert_true(exec_fd2 >= 0)
  let fd_qfull_base = wb_sfmt_count_open_fds()
  for i = 0; i < SFMT_MAX_POLL_FDS; i = i + 1 {
    let rc_fill = ffi_sfmt_spawn_worker_fd_test_launch_stall(
      exec_fd2,
      bin_bytes,
      bin_bytes.length(),
      0,
      0,
      2,
      8000,
      0,
      out_fd,
      out_pid,
      out_pidfd,
    )
    assert_true(rc_fill < 0)
    assert_eq(ffi_sfmt_last_spawn_failure_class(), 7) // SFMT_SPAWN_FAIL_WORKER_LOST
  }
  assert_eq(ffi_sfmt_quarantined_spawn_pidfd_count(), SFMT_MAX_POLL_FDS)
  assert_eq(wb_sfmt_count_open_fds(), fd_qfull_base + SFMT_MAX_POLL_FDS)

  // 65th launch MUST fail closed BEFORE clone3 (-ENOSPC, WORKER_LOST), 0 pidfds dropped/closed!
  let rc_over = ffi_sfmt_spawn_worker_fd_with_deadline(
    exec_fd2,
    bin_bytes,
    bin_bytes.length(),
    0,
    0,
    5000,
    out_fd,
    out_pid,
    out_pidfd,
  )
  assert_true(rc_over < 0)
  assert_eq(ffi_sfmt_last_spawn_failure_class(), 7) // SFMT_SPAWN_FAIL_WORKER_LOST
  assert_eq(out_fd[0], -1)
  assert_eq(out_pid[0], -1)
  assert_eq(out_pidfd[0], -1)
  assert_eq(ffi_sfmt_quarantined_spawn_pidfd_count(), SFMT_MAX_POLL_FDS)
  assert_eq(wb_sfmt_count_open_fds(), fd_qfull_base + SFMT_MAX_POLL_FDS)
  assert_eq(ffi_sfmt_close_fd(exec_fd2), 0)

  // MtPool::open drains all 64/64 quarantined pidfds cleanly and opens a live pool!
  let full_recovered = MtPool::open(
    MtBatchConfig::default(
      workers=2,
      chunk_size=8,
      deadline_ms=10000,
      worker_bin=worker_bin,
    ),
  ).unwrap()
  assert_eq(ffi_sfmt_quarantined_spawn_pidfd_count(), 0)
  assert_eq(startup_quarantine_total_count(), 0)
  let rec2 = full_recovered.run_batch(Sha256, [b"full64", b"clean"]).unwrap()
  assert_eq(rec2.item_count, 2)
  assert_eq(rec2.route, IsolatedClone3)
  full_recovered.close()
  assert_eq(wb_sfmt_count_open_fds(), fd_before)
}
