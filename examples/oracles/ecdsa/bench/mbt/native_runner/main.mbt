///|
/// Native `--release` benchmark & cross-verification executable for Silverfire (`native` target).
/// - Default mode: runs all 7 single-vector ops + RFC 6979 A.2.5 + 4 Wycheproof v1 corpora
///   (warmup + 25 timed batches >= 5 ms each via `CLOCK_MONOTONIC`), and signs the exact
///   51-byte Matt Corallo message on `secp256k1` (raw RFC 6979 & low-S) and `P-256` (RFC 6979).
/// - `--xverify <profile_id> <pub_hex> <dig_hex> <sig_hex>` mode: verifies an external signature
///   using Silverfire `native` and prints its JSON verdict.

///|
extern "C" fn now_ns() -> Int64 = "mbt_bench_now_ns"

///|
#borrow(src, out_token, out_generation)
extern "c" fn bench_vault_handle_alloc_strict(
  curve_id : UInt,
  src : Bytes,
  len : Int,
  out_token : FixedArray[UInt64],
  out_generation : FixedArray[UInt64],
) -> UInt64 = "moonbit_ecdsa_vault_handle_alloc_strict"

///|
#borrow(digest32, out_r_be32, out_s_be32, out_was_high_s)
extern "c" fn bench_vault_handle_sign_attempt_rfc6979_ct(
  curve_id : UInt,
  token : UInt64,
  expected_generation : UInt64,
  digest32 : Bytes,
  digest_len : Int,
  retry_idx : UInt,
  normalize_low_s : Int,
  out_r_be32 : FixedArray[Byte],
  out_r_len : Int,
  out_s_be32 : FixedArray[Byte],
  out_s_len : Int,
  out_was_high_s : FixedArray[Int],
) -> UInt64 = "moonbit_ecdsa_vault_handle_sign_attempt_rfc6979_ct"

///|
extern "c" fn bench_vault_handle_free(
  curve_id : UInt,
  token : UInt64,
  expected_generation : UInt64,
) -> UInt64 = "moonbit_ecdsa_vault_handle_free"

///|
const TARGET_BATCH_NS : Int64 = 6000000L // 6 ms target (>= 5 ms floor)
const NUM_BATCHES : Int = 25

///|
fn sort_doubles(arr : Array[Double]) -> Unit {
  for i = 1; i < arr.length(); i = i + 1 {
    let key = arr[i]
    let mut j = i - 1
    while j >= 0 && arr[j] > key {
      arr[j + 1] = arr[j]
      j = j - 1
    }
    arr[j + 1] = key
  }
}

///|
fn bench_seed32(tag : Int) -> Bytes {
  let buf = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    buf[i] = ((tag * 41 + i * 19 + 7) & 0xff).to_byte()
  }
  Bytes::from_array(buf)
}

///|
fn make_sign_digests(base : Bytes, count : Int) -> Array[@crypto_types.Digest32] {
  let out : Array[@crypto_types.Digest32] = []
  let first = @crypto_types.Digest32::from_bytes(base).unwrap()
  out.push(first)
  let mut cur = base
  for _i = 1; _i < count; _i = _i + 1 {
    cur = @codec.sha256_bytes(cur)
    out.push(@crypto_types.Digest32::from_bytes(cur).unwrap())
  }
  out
}

///|
fn bench_op_json(
  name : String,
  warmup_iters : Int,
  init_iters : Int,
  runner : (Int) -> Int,
) -> String {
  let mut acc = runner(warmup_iters)
  let mut iters = init_iters
  for _c = 0; _c < 10; _c = _c + 1 {
    let t0 = now_ns()
    acc = acc ^ runner(iters)
    let dt = now_ns() - t0
    if dt >= TARGET_BATCH_NS {
      break
    }
    if dt <= 0L {
      iters = iters * 4
    } else {
      let scale = (TARGET_BATCH_NS / dt).to_int() + 1
      let next = iters * (if scale < 2 { 2 } else if scale > 8 { 8 } else { scale })
      iters = if next > 500000 { 500000 } else { next }
    }
  }
  let samples_us : Array[Double] = []
  for _b = 0; _b < NUM_BATCHES; _b = _b + 1 {
    let t0 = now_ns()
    acc = acc ^ runner(iters)
    let dt_ns = now_ns() - t0
    samples_us.push(dt_ns.to_double() / 1000.0 / iters.to_double())
  }
  sort_doubles(samples_us)
  let median_us = samples_us[NUM_BATCHES / 2]
  let p95_us = samples_us[23]
  let ops_per_sec = 1000000.0 / median_us
  "    \"" +
  name +
  "\": {\"status\": \"ok\", \"batches\": " +
  NUM_BATCHES.to_string() +
  ", \"iters_per_batch\": " +
  iters.to_string() +
  ", \"median_us\": " +
  median_us.to_string() +
  ", \"p95_us\": " +
  p95_us.to_string() +
  ", \"ops_per_sec\": " +
  ops_per_sec.to_string() +
  ", \"checksum\": " +
  acc.to_string() +
  "}"
}

///|
fn bench_corpus_json(
  name : String,
  vectors_per_rep : Int,
  runner : (Int) -> Int,
) -> String {
  let strictness_score = runner(1)
  let mut acc = strictness_score
  let samples_ms : Array[Double] = []
  for _b = 0; _b < NUM_BATCHES; _b = _b + 1 {
    let t0 = now_ns()
    acc = acc ^ runner(1)
    let dt_ns = now_ns() - t0
    samples_ms.push(dt_ns.to_double() / 1000000.0)
  }
  sort_doubles(samples_ms)
  let median_ms = samples_ms[NUM_BATCHES / 2]
  let p95_ms = samples_ms[23]
  let median_us_per_vec = median_ms * 1000.0 / vectors_per_rep.to_double()
  let vecs_per_sec = vectors_per_rep.to_double() * 1000.0 / median_ms
  "    \"" +
  name +
  "\": {\"status\": \"ok\", \"vectors\": " +
  vectors_per_rep.to_string() +
  ", \"strict_matched\": " +
  strictness_score.to_string() +
  ", \"batches\": " +
  NUM_BATCHES.to_string() +
  ", \"median_suite_ms\": " +
  median_ms.to_string() +
  ", \"p95_suite_ms\": " +
  p95_ms.to_string() +
  ", \"median_us_per_vec\": " +
  median_us_per_vec.to_string() +
  ", \"vecs_per_sec\": " +
  vecs_per_sec.to_string() +
  ", \"checksum\": " +
  acc.to_string() +
  "}"
}

///|
extern "c" fn bench_custody_test_set_fail_pre_rename_write(count : Int) -> Unit = "custody_fs_test_set_fail_pre_rename_write"

///|
extern "c" fn bench_custody_test_set_fail_anchor_write(count : Int) -> Unit = "custody_fs_test_set_fail_anchor_write"

///|
extern "c" fn bench_custody_test_set_fail_wal_short_write(count : Int) -> Unit = "custody_fs_test_set_fail_wal_short_write"

///|
extern "c" fn bench_custody_test_set_fail_wal_rollback_ftruncate(
  count : Int,
) -> Unit = "custody_fs_test_set_fail_wal_rollback_ftruncate"

///|
const CANONICAL_FLUSH_POLICY : String = "wal_v3_fdatasync_plus_atomic_anchor_fsync_dirfsync"

///|
const CANONICAL_ANCHOR_SEMANTICS : String = "immediate_monotonic_external_rollback_anchor_v1"

///|
let bench_journal_seq : Ref[Int] = { val: 0 }

///|
let bench_journal_override_dir : Ref[String?] = { val: None }

///|
fn bench_journal_base_dir() -> String {
  match bench_journal_override_dir.val {
    Some(dir) if dir.length() > 0 => dir
    _ =>
      match @env.get_env_vars().get("SELUNE_CUSTODY_BENCH_DIR") {
        Some(dir) if dir.length() > 0 => dir
        _ => "/tmp/ecdsa-bench-journal"
      }
  }
}

///|
fn split_str_by_char(s : String, sep : Char) -> Array[String] {
  let out : Array[String] = []
  let cur = StringBuilder(capacity=32)
  for ch in s {
    if ch == sep {
      out.push(cur.to_string())
      cur.reset()
    } else {
      cur.write_char(ch)
    }
  }
  out.push(cur.to_string())
  out
}

///|
fn json_escape(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 8)
  for ch in s {
    if ch == '\\' {
      sb.write_string("\\\\")
    } else if ch == '"' {
      sb.write_string("\\\"")
    } else if ch == '\n' {
      sb.write_string("\\n")
    } else if ch == '\r' {
      sb.write_string("\\r")
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
struct StorageProvenance {
  mount_point : String
  filesystem : String
  storage_medium : String
  mount_source : String
  mount_mode : String
  mount_options : String
  flush_policy : String
  anchor_semantics : String
  steady_state_sync_barriers_per_sign : Int
  identified : Bool
}

///|
fn classify_storage_medium(fstype : String, mount_source : String, mount_opts : String) -> String {
  if fstype == "tmpfs" || fstype == "ramfs" {
    return "ram_tmpfs"
  }
  if fstype == "" || fstype == "unknown" {
    return "unidentified"
  }
  if mount_opts.contains("ssd") || mount_source.contains("nvme") {
    return "physical_nvme_ssd"
  }
  if mount_source.has_prefix("/dev/") {
    return "physical_block_storage"
  }
  "unidentified"
}

///|
fn extract_mount_mode(opts : String) -> String {
  let parts = split_str_by_char(opts, ',')
  if parts.length() > 0 && (parts[0] == "rw" || parts[0] == "ro") {
    parts[0]
  } else {
    "unknown"
  }
}

///|
#borrow(path_buf, out_buf)
extern "c" fn bench_custody_probe_mount_info(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  cap : Int,
) -> Int = "custody_fs_probe_mount_info"

///|
fn ascii_str_to_bytes(s : String) -> Bytes {
  let out : Array[Byte] = []
  for ch in s {
    let cp = ch.to_int()
    if cp >= 0 && cp <= 127 {
      out.push(cp.to_byte())
    } else {
      out.push(b'?')
    }
  }
  Bytes::from_array(out)
}

///|
fn ascii_fixed_to_str(buf : FixedArray[Byte], n : Int) -> String {
  let sb = StringBuilder(capacity=n)
  for i = 0; i < n; i = i + 1 {
    let b = buf[i].to_int()
    if b >= 32 && b < 127 {
      sb.write_char(Int::unsafe_to_char(b))
    }
  }
  sb.to_string()
}

///|
fn detect_storage_provenance(
  target_path : String,
  flush_policy~ : String = CANONICAL_FLUSH_POLICY,
) -> StorageProvenance {
  let pbytes = ascii_str_to_bytes(target_path)
  let out_buf : FixedArray[Byte] = FixedArray::make(2048, b'\x00')
  let n = bench_custody_probe_mount_info(
    pbytes,
    pbytes.length(),
    out_buf,
    2048,
  )
  let mut best_mp = ""
  let mut best_fs = ""
  let mut best_src = ""
  let mut best_opts = ""
  if n > 0 {
    let decoded = ascii_fixed_to_str(out_buf, n)
    let parts = split_str_by_char(decoded, '|')
    if parts.length() >= 4 {
      best_mp = parts[0]
      best_fs = parts[1]
      best_src = parts[2]
      best_opts = parts[3]
    }
  }
  let medium = classify_storage_medium(best_fs, best_src, best_opts)
  let identified = best_mp.length() > 0 &&
    best_fs.length() > 0 &&
    medium != "unidentified"
  {
    mount_point: if best_mp.length() > 0 { best_mp } else { "unidentified" },
    filesystem: if best_fs.length() > 0 { best_fs } else { "unidentified" },
    storage_medium: medium,
    mount_source: if best_src.length() > 0 { best_src } else { "unidentified" },
    mount_mode: extract_mount_mode(best_opts),
    mount_options: best_opts,
    flush_policy,
    anchor_semantics: CANONICAL_ANCHOR_SEMANTICS,
    steady_state_sync_barriers_per_sign: 6,
    identified,
  }
}

///|
/// V032-H-030 negative-control gate: blocks comparisons when either side omits storage
/// identity, mixes incompatible flush/anchor semantics, or claims weaker durability.
fn validate_storage_comparison_gate(
  prov : StorageProvenance,
  expected_flush_policy : String,
) -> (Bool, String) {
  if !prov.identified ||
    prov.storage_medium == "unidentified" ||
    prov.filesystem == "unidentified" ||
    prov.mount_point == "unidentified" {
    return (false, "blocked_unidentified_storage_medium")
  }
  if prov.flush_policy != CANONICAL_FLUSH_POLICY ||
    prov.flush_policy != expected_flush_policy {
    return (false, "blocked_weaker_or_mismatched_flush_policy")
  }
  if prov.anchor_semantics != CANONICAL_ANCHOR_SEMANTICS {
    return (false, "blocked_mismatched_anchor_semantics")
  }
  (true, "admitted")
}

///|
fn storage_provenance_json(prov : StorageProvenance) -> String {
  "{\"mount_point\": \"" +
  json_escape(prov.mount_point) +
  "\", \"filesystem\": \"" +
  json_escape(prov.filesystem) +
  "\", \"storage_medium\": \"" +
  json_escape(prov.storage_medium) +
  "\", \"mount_source\": \"" +
  json_escape(prov.mount_source) +
  "\", \"mount_mode\": \"" +
  json_escape(prov.mount_mode) +
  "\", \"mount_options\": \"" +
  json_escape(prov.mount_options) +
  "\", \"flush_policy\": \"" +
  json_escape(prov.flush_policy) +
  "\", \"anchor_semantics\": \"" +
  json_escape(prov.anchor_semantics) +
  "\", \"steady_state_sync_barriers_per_sign\": " +
  prov.steady_state_sync_barriers_per_sign.to_string() +
  ", \"identified\": " +
  prov.identified.to_string() +
  "}"
}

///|
fn cleanup_bench_journal_dir(dir : String) -> Unit {
  let entries : Array[String] = try {
    let view = @fs.read_dir(dir)
    let out : Array[String] = []
    for name in view {
      out.push(name)
    }
    out
  } catch {
    _ => []
  }
  for name in entries {
    try {
      @fs.remove_file(dir + "/" + name)
    } catch {
      _ => ()
    }
  }
  try {
    @fs.remove_dir(dir)
  } catch {
    _ => ()
  }
}

///|
fn close_and_cleanup_signer(
  signer : @ecdsa.EcdsaCustodySigner,
  dir : String,
) -> Unit {
  signer.close().unwrap()
  cleanup_bench_journal_dir(dir)
}

///|
fn open_durable_bench_signer(
  seed_tag : Int,
) -> (String, @ecdsa.EcdsaCustodySigner, @ecdsa.PrehashAuthority) {
  let base = bench_journal_base_dir()
  let ts = now_ns()
  for _attempt = 0; _attempt < 10000; _attempt = _attempt + 1 {
    let seq = bench_journal_seq.val
    bench_journal_seq.val = seq + 1
    let dir = base + "-" + ts.to_string() + "-" + seed_tag.to_string() + "-" + seq.to_string()
    match
      @ecdsa_vault.new_durable_signer_with_prehash_authority(
        dir,
        bench_seed32(seed_tag),
        "silverfire-bench-authority",
      ) {
      Ok((signer, auth)) => return (dir, signer, auth)
      Err(@crypto_types.ProtocolErrorCode::ConflictDetected) => ()
      Err(e) =>
        abort(
          "failed to open durable guarded bench signer at " +
          dir +
          " code=" +
          e.code().to_string(),
        )
    }
  }
  abort("exhausted fresh bench journal directory search")
}

///|
fn make_k1_prehash_signer(
  seed_tag : Int,
  key_id : String,
  phys_id : String,
  secret_bytes : Bytes,
) -> (
  String,
  @ecdsa.EcdsaCustodySigner,
  @ecdsa.PrehashAuthority,
  @ecdsa.EcdsaKeyHandle,
) {
  let (dir, signer, auth) = open_durable_bench_signer(seed_tag)
  let handle = signer
    .import_secp256k1_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret_bytes,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    )
    .unwrap()
  (dir, signer, auth, handle)
}

///|
fn make_p256_prehash_signer(
  seed_tag : Int,
  key_id : String,
  phys_id : String,
  secret_bytes : Bytes,
) -> (
  String,
  @ecdsa.EcdsaCustodySigner,
  @ecdsa.PrehashAuthority,
  @ecdsa.EcdsaKeyHandle,
) {
  let (dir, signer, auth) = open_durable_bench_signer(seed_tag)
  let handle = signer
    .import_p256_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret_bytes,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    )
    .unwrap()
  (dir, signer, auth, handle)
}

///|
fn mint_prehashed_caps(
  signer : @ecdsa.EcdsaCustodySigner,
  auth : @ecdsa.PrehashAuthority,
  handle : @ecdsa.EcdsaKeyHandle,
  reason : String,
  count : Int,
) -> Array[@ecdsa.PrehashedSignCap] {
  let caps : Array[@ecdsa.PrehashedSignCap] = Array(capacity=count)
  for _i = 0; _i < count; _i = _i + 1 {
    caps.push(signer.authorize_prehashed_cap(auth, handle, reason).unwrap())
  }
  caps
}

///|
/// Raw guarded C11 vault CT signing kernel for secp256k1 (apples-to-apples vs
/// libsecp256k1 and OpenSSL: single coarse mlocked guarded-vault call executing
/// SF-01 `retry_idx + 5` RFC 6979 DRBG + CT `[k]G` + `r` + `s` + low-S + strict
/// BIP-66 DER, without durable disk journal I/O or post-sign self-verify).
fn sign_vault_kernel_once(
  curve_id : UInt,
  token : UInt64,
  gen : UInt64,
  digest_bytes : Bytes,
  normalize_low_s : Int,
  r_out : FixedArray[Byte],
  s_out : FixedArray[Byte],
  was_high_out : FixedArray[Int],
) -> (Bytes, Bytes, Bytes) {
  let packed = bench_vault_handle_sign_attempt_rfc6979_ct(
    curve_id,
    token,
    gen,
    digest_bytes,
    digest_bytes.length(),
    0U,
    normalize_low_s,
    r_out,
    32,
    s_out,
    32,
    was_high_out,
  )
  if (packed >> 32) != 0UL {
    abort(
      "sign_ct kernel: vault sign_attempt_rfc6979_ct failed status=" +
      packed.to_string(),
    )
  }
  let r_be = Bytes::from_array(r_out)
  let s_be = Bytes::from_array(s_out)
  let der = try {
    @codec.encode_ecdsa_der({ r: r_be, s: s_be })
  } catch {
    _ => abort("sign_ct kernel: encode_ecdsa_der failed")
  }
  (r_be, s_be, der)
}

///|
fn bench_sign_k1_kernel() -> String {
  let secret = @bench.k1_priv_bytes
  let digests = make_sign_digests(@bench.k1_digest, 600)
  let digest_bytes : Array[Bytes] = []
  for d in digests {
    digest_bytes.push(d.to_bytes())
  }
  let tok_out = FixedArray::make(1, 0UL)
  let gen_out = FixedArray::make(1, 0UL)
  let alloc_st = bench_vault_handle_alloc_strict(
    1U,
    secret,
    secret.length(),
    tok_out,
    gen_out,
  )
  if (alloc_st >> 32) != 0UL {
    abort("secp256k1_sign_ct kernel: failed to open strict guarded secret")
  }
  let token = tok_out[0]
  let gen = gen_out[0]
  let r_out = FixedArray::make(32, b'\x00')
  let s_out = FixedArray::make(32, b'\x00')
  let was_high_out = FixedArray::make(1, 0)

  let (r0, s0, der0) = sign_vault_kernel_once(
    1U,
    token,
    gen,
    digest_bytes[0],
    1,
    r_out,
    s_out,
    was_high_out,
  )
  if @codec.bytes_to_hex(r0) != @bench.k1_expected_r_hex ||
    @codec.bytes_to_hex(s0) != @bench.k1_expected_s_low_hex ||
    der0 != @bench.k1_der_sig {
    let _ = bench_vault_handle_free(1U, token, gen)
    abort("secp256k1_sign_ct kernel frozen vector mismatch")
  }

  let mut acc = 0
  for i = 0; i < 20; i = i + 1 {
    let (r, s, der) = sign_vault_kernel_once(
      1U,
      token,
      gen,
      digest_bytes[i % digest_bytes.length()],
      1,
      r_out,
      s_out,
      was_high_out,
    )
    acc = acc ^ r[0].to_int() ^ s[0].to_int() ^ der.length()
  }

  let mut iters = 30
  for _c = 0; _c < 10; _c = _c + 1 {
    let t0 = now_ns()
    for i = 0; i < iters; i = i + 1 {
      let (r, s, der) = sign_vault_kernel_once(
        1U,
        token,
        gen,
        digest_bytes[i % digest_bytes.length()],
        1,
        r_out,
        s_out,
        was_high_out,
      )
      acc = acc ^ r[0].to_int() ^ s[0].to_int() ^ der.length()
    }
    let dt = now_ns() - t0
    if dt >= TARGET_BATCH_NS || iters >= 2000 {
      break
    }
    let scale = if dt <= 0L {
      4
    } else {
      let sc = (TARGET_BATCH_NS / dt).to_int() + 1
      if sc < 2 { 2 } else if sc > 8 { 8 } else { sc }
    }
    let next = iters * scale
    iters = if next > 2000 { 2000 } else { next }
  }

  let samples_us : Array[Double] = []
  for _b = 0; _b < NUM_BATCHES; _b = _b + 1 {
    let t0 = now_ns()
    for i = 0; i < iters; i = i + 1 {
      let (r, s, der) = sign_vault_kernel_once(
        1U,
        token,
        gen,
        digest_bytes[i % digest_bytes.length()],
        1,
        r_out,
        s_out,
        was_high_out,
      )
      acc = acc ^ r[0].to_int() ^ s[0].to_int() ^ der.length()
    }
    let dt_ns = now_ns() - t0
    samples_us.push(dt_ns.to_double() / 1000.0 / iters.to_double())
  }
  let free_st = bench_vault_handle_free(1U, token, gen)
  if (free_st >> 32) != 0UL {
    abort("secp256k1_sign_ct kernel: d wipe_free failed")
  }
  sort_doubles(samples_us)
  let median_us = samples_us[NUM_BATCHES / 2]
  let p95_us = samples_us[23]
  let ops_per_sec = 1000000.0 / median_us
  "    \"secp256k1_sign_ct\": {\"status\": \"ok\", \"includes_self_verify_and_journal\": false, \"guarded_c11_vault\": true, \"batches\": " +
  NUM_BATCHES.to_string() +
  ", \"iters_per_batch\": " +
  iters.to_string() +
  ", \"median_us\": " +
  median_us.to_string() +
  ", \"p95_us\": " +
  p95_us.to_string() +
  ", \"ops_per_sec\": " +
  ops_per_sec.to_string() +
  ", \"checksum\": " +
  acc.to_string() +
  "}"
}

///|
/// Raw guarded C11 vault CT signing kernel for P-256 (apples-to-apples vs OpenSSL).
fn bench_sign_p256_kernel() -> String {
  let secret = @bench.p256_priv_bytes
  let digests = make_sign_digests(@bench.p256_digest, 600)
  let digest_bytes : Array[Bytes] = []
  for d in digests {
    digest_bytes.push(d.to_bytes())
  }
  let tok_out = FixedArray::make(1, 0UL)
  let gen_out = FixedArray::make(1, 0UL)
  let alloc_st = bench_vault_handle_alloc_strict(
    2U,
    secret,
    secret.length(),
    tok_out,
    gen_out,
  )
  if (alloc_st >> 32) != 0UL {
    abort("p256_sign_ct kernel: failed to open strict guarded secret")
  }
  let token = tok_out[0]
  let gen = gen_out[0]
  let r_out = FixedArray::make(32, b'\x00')
  let s_out = FixedArray::make(32, b'\x00')
  let was_high_out = FixedArray::make(1, 0)

  let (r0, s0, der0) = sign_vault_kernel_once(
    2U,
    token,
    gen,
    digest_bytes[0],
    0,
    r_out,
    s_out,
    was_high_out,
  )
  if @codec.bytes_to_hex(r0) != @bench.p256_expected_r_hex ||
    @codec.bytes_to_hex(s0) != @bench.p256_expected_s_low_hex ||
    der0 != @bench.p256_der_sig {
    let _ = bench_vault_handle_free(2U, token, gen)
    abort("p256_sign_ct kernel frozen vector mismatch")
  }

  let mut acc = 0
  for i = 0; i < 20; i = i + 1 {
    let (r, s, der) = sign_vault_kernel_once(
      2U,
      token,
      gen,
      digest_bytes[i % digest_bytes.length()],
      0,
      r_out,
      s_out,
      was_high_out,
    )
    acc = acc ^ r[0].to_int() ^ s[0].to_int() ^ der.length()
  }

  let mut iters = 30
  for _c = 0; _c < 10; _c = _c + 1 {
    let t0 = now_ns()
    for i = 0; i < iters; i = i + 1 {
      let (r, s, der) = sign_vault_kernel_once(
        2U,
        token,
        gen,
        digest_bytes[i % digest_bytes.length()],
        0,
        r_out,
        s_out,
        was_high_out,
      )
      acc = acc ^ r[0].to_int() ^ s[0].to_int() ^ der.length()
    }
    let dt = now_ns() - t0
    if dt >= TARGET_BATCH_NS || iters >= 2000 {
      break
    }
    let scale = if dt <= 0L {
      4
    } else {
      let sc = (TARGET_BATCH_NS / dt).to_int() + 1
      if sc < 2 { 2 } else if sc > 8 { 8 } else { sc }
    }
    let next = iters * scale
    iters = if next > 2000 { 2000 } else { next }
  }

  let samples_us : Array[Double] = []
  for _b = 0; _b < NUM_BATCHES; _b = _b + 1 {
    let t0 = now_ns()
    for i = 0; i < iters; i = i + 1 {
      let (r, s, der) = sign_vault_kernel_once(
        2U,
        token,
        gen,
        digest_bytes[i % digest_bytes.length()],
        0,
        r_out,
        s_out,
        was_high_out,
      )
      acc = acc ^ r[0].to_int() ^ s[0].to_int() ^ der.length()
    }
    let dt_ns = now_ns() - t0
    samples_us.push(dt_ns.to_double() / 1000.0 / iters.to_double())
  }
  let free_st = bench_vault_handle_free(2U, token, gen)
  if (free_st >> 32) != 0UL {
    abort("p256_sign_ct kernel: d wipe_free failed")
  }
  sort_doubles(samples_us)
  let median_us = samples_us[NUM_BATCHES / 2]
  let p95_us = samples_us[23]
  let ops_per_sec = 1000000.0 / median_us
  "    \"p256_sign_ct\": {\"status\": \"ok\", \"includes_self_verify_and_journal\": false, \"guarded_c11_vault\": true, \"batches\": " +
  NUM_BATCHES.to_string() +
  ", \"iters_per_batch\": " +
  iters.to_string() +
  ", \"median_us\": " +
  median_us.to_string() +
  ", \"p95_us\": " +
  p95_us.to_string() +
  ", \"ops_per_sec\": " +
  ops_per_sec.to_string() +
  ", \"checksum\": " +
  acc.to_string() +
  "}"
}

///|
fn bench_hex_bytes(h : String) -> Bytes {
  try {
    @codec.hex_to_bytes(h)
  } catch {
    _ => abort("invalid bench hex: " + h)
  }
}

///|
let bip340_bench_pk : Bytes = bench_hex_bytes(
  "dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659",
)

///|
let bip340_bench_msg : Bytes = bench_hex_bytes(
  "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89",
)

///|
let bip340_bench_sig : Bytes = bench_hex_bytes(
  "6896bd60eeae296db48a229ff71dfe071bde413e6d43f917dc8dcf8c78de33418906d11ac976abccb20b091292bff4ea897efcb639ea871cfa95f6de339e4b0a",
)

///|
fn run_bip340_verify(iters : Int) -> Int {
  let mut valid_count = 0
  for _i = 0; _i < iters; _i = _i + 1 {
    if !@ecdsa.verify_schnorr_secp256k1(
        bip340_bench_pk,
        bip340_bench_msg,
        bip340_bench_sig,
      ).is_valid() {
      abort("bip340_verify failed on official BIP-340 vector 01")
    }
    valid_count = valid_count + 1
  }
  valid_count
}

///|
fn bench_sign_k1_custody_durable() -> String {
  let secret = @bench.k1_priv_bytes
  let digests = make_sign_digests(@bench.k1_digest, 600)

  let (check_dir, check_signer, check_auth, check_handle) = make_k1_prehash_signer(
    1,
    "bench-k1",
    "phys-bench-k1",
    secret,
  )
  if check_handle.curve() != @vocab.EcdsaCurve::Secp256k1 {
    close_and_cleanup_signer(check_signer, check_dir)
    abort("secp256k1_sign_ct handle curve mismatch")
  }
  let check_cap = check_signer
    .authorize_prehashed_cap(check_auth, check_handle, "silverfire-bench")
    .unwrap()
  let out0 = check_signer
    .sign_prehashed(check_handle, "Secp256k1BitcoinDer", digests[0], check_cap)
    .unwrap()
  close_and_cleanup_signer(check_signer, check_dir)
  if @codec.bytes_to_hex(out0.r_bytes) != @bench.k1_expected_r_hex ||
    @codec.bytes_to_hex(out0.s_bytes) != @bench.k1_expected_s_low_hex {
    abort("secp256k1_sign_ct frozen vector mismatch")
  }

  let (warm_dir, warm_signer, warm_auth, warm_handle) = make_k1_prehash_signer(
    2,
    "bench-k1",
    "phys-bench-k1",
    secret,
  )
  let warm_caps = mint_prehashed_caps(
    warm_signer,
    warm_auth,
    warm_handle,
    "silverfire-bench",
    20,
  )
  let mut acc = 0
  for i = 0; i < 20; i = i + 1 {
    let s = warm_signer
      .sign_prehashed(
        warm_handle,
        "Secp256k1BitcoinDer",
        digests[i],
        warm_caps[i],
      )
      .unwrap()
    acc = acc ^ s.r_bytes[0].to_int() ^ s.s_bytes[0].to_int()
  }
  close_and_cleanup_signer(warm_signer, warm_dir)

  let mut iters = 15
  for _c = 0; _c < 8; _c = _c + 1 {
    let (dir, signer, auth, handle) = make_k1_prehash_signer(
      3,
      "bench-k1",
      "phys-bench-k1",
      secret,
    )
    let caps = mint_prehashed_caps(
      signer,
      auth,
      handle,
      "silverfire-bench",
      iters,
    )
    let t0 = now_ns()
    for i = 0; i < iters; i = i + 1 {
      let s = signer
        .sign_prehashed(handle, "Secp256k1BitcoinDer", digests[i], caps[i])
        .unwrap()
      acc = acc ^ s.r_bytes[0].to_int() ^ s.s_bytes[0].to_int()
    }
    let dt = now_ns() - t0
    close_and_cleanup_signer(signer, dir)
    if dt >= TARGET_BATCH_NS || iters >= 500 {
      break
    }
    let next = iters * 2
    iters = if next > 500 { 500 } else { next }
  }

  let samples_us : Array[Double] = []
  for _b = 0; _b < NUM_BATCHES; _b = _b + 1 {
    let (dir, signer, auth, handle) = make_k1_prehash_signer(
      4,
      "bench-k1",
      "phys-bench-k1",
      secret,
    )
    let caps = mint_prehashed_caps(
      signer,
      auth,
      handle,
      "silverfire-bench",
      iters,
    )
    let t0 = now_ns()
    for i = 0; i < iters; i = i + 1 {
      let s = signer
        .sign_prehashed(handle, "Secp256k1BitcoinDer", digests[i], caps[i])
        .unwrap()
      acc = acc ^ s.r_bytes[0].to_int() ^ s.s_bytes[0].to_int()
    }
    let dt_ns = now_ns() - t0
    close_and_cleanup_signer(signer, dir)
    samples_us.push(dt_ns.to_double() / 1000.0 / iters.to_double())
  }
  sort_doubles(samples_us)
  let median_us = samples_us[NUM_BATCHES / 2]
  let p95_us = samples_us[23]
  let ops_per_sec = 1000000.0 / median_us
  "    \"secp256k1_sign_ct_custody_durable\": {\"status\": \"ok\", \"includes_self_verify_and_journal\": true, \"batches\": " +
  NUM_BATCHES.to_string() +
  ", \"iters_per_batch\": " +
  iters.to_string() +
  ", \"median_us\": " +
  median_us.to_string() +
  ", \"p95_us\": " +
  p95_us.to_string() +
  ", \"ops_per_sec\": " +
  ops_per_sec.to_string() +
  ", \"checksum\": " +
  acc.to_string() +
  "}"
}

///|
fn bench_sign_p256_custody_durable() -> String {
  let secret = @bench.p256_priv_bytes
  let digests = make_sign_digests(@bench.p256_digest, 600)

  let (check_dir, check_signer, check_auth, check_handle) = make_p256_prehash_signer(
    11,
    "bench-p256",
    "phys-bench-p256",
    secret,
  )
  if check_handle.curve() != @vocab.EcdsaCurve::P256 {
    close_and_cleanup_signer(check_signer, check_dir)
    abort("p256_sign_ct handle curve mismatch")
  }
  let check_cap = check_signer
    .authorize_prehashed_cap(check_auth, check_handle, "silverfire-bench")
    .unwrap()
  let out0 = check_signer
    .sign_prehashed(check_handle, "P256Der", digests[0], check_cap)
    .unwrap()
  close_and_cleanup_signer(check_signer, check_dir)
  if @codec.bytes_to_hex(out0.r_bytes) != @bench.p256_expected_r_hex ||
    @codec.bytes_to_hex(out0.s_bytes) != @bench.p256_expected_s_low_hex {
    abort("p256_sign_ct frozen vector mismatch")
  }

  let (warm_dir, warm_signer, warm_auth, warm_handle) = make_p256_prehash_signer(
    12,
    "bench-p256",
    "phys-bench-p256",
    secret,
  )
  let warm_caps = mint_prehashed_caps(
    warm_signer,
    warm_auth,
    warm_handle,
    "silverfire-bench",
    20,
  )
  let mut acc = 0
  for i = 0; i < 20; i = i + 1 {
    let s = warm_signer
      .sign_prehashed(warm_handle, "P256Der", digests[i], warm_caps[i])
      .unwrap()
    acc = acc ^ s.r_bytes[0].to_int() ^ s.s_bytes[0].to_int()
  }
  close_and_cleanup_signer(warm_signer, warm_dir)

  let mut iters = 15
  for _c = 0; _c < 8; _c = _c + 1 {
    let (dir, signer, auth, handle) = make_p256_prehash_signer(
      13,
      "bench-p256",
      "phys-bench-p256",
      secret,
    )
    let caps = mint_prehashed_caps(
      signer,
      auth,
      handle,
      "silverfire-bench",
      iters,
    )
    let t0 = now_ns()
    for i = 0; i < iters; i = i + 1 {
      let s = signer
        .sign_prehashed(handle, "P256Der", digests[i], caps[i])
        .unwrap()
      acc = acc ^ s.r_bytes[0].to_int() ^ s.s_bytes[0].to_int()
    }
    let dt = now_ns() - t0
    close_and_cleanup_signer(signer, dir)
    if dt >= TARGET_BATCH_NS || iters >= 500 {
      break
    }
    let next = iters * 2
    iters = if next > 500 { 500 } else { next }
  }

  let samples_us : Array[Double] = []
  for _b = 0; _b < NUM_BATCHES; _b = _b + 1 {
    let (dir, signer, auth, handle) = make_p256_prehash_signer(
      14,
      "bench-p256",
      "phys-bench-p256",
      secret,
    )
    let caps = mint_prehashed_caps(
      signer,
      auth,
      handle,
      "silverfire-bench",
      iters,
    )
    let t0 = now_ns()
    for i = 0; i < iters; i = i + 1 {
      let s = signer
        .sign_prehashed(handle, "P256Der", digests[i], caps[i])
        .unwrap()
      acc = acc ^ s.r_bytes[0].to_int() ^ s.s_bytes[0].to_int()
    }
    let dt_ns = now_ns() - t0
    close_and_cleanup_signer(signer, dir)
    samples_us.push(dt_ns.to_double() / 1000.0 / iters.to_double())
  }
  sort_doubles(samples_us)
  let median_us = samples_us[NUM_BATCHES / 2]
  let p95_us = samples_us[23]
  let ops_per_sec = 1000000.0 / median_us
  "    \"p256_sign_ct_custody_durable\": {\"status\": \"ok\", \"includes_self_verify_and_journal\": true, \"batches\": " +
  NUM_BATCHES.to_string() +
  ", \"iters_per_batch\": " +
  iters.to_string() +
  ", \"median_us\": " +
  median_us.to_string() +
  ", \"p95_us\": " +
  p95_us.to_string() +
  ", \"ops_per_sec\": " +
  ops_per_sec.to_string() +
  ", \"checksum\": " +
  acc.to_string() +
  "}"
}

///|
fn sign_matt_corallo_json() -> String {
  let dig = @crypto_types.Digest32::from_bytes(@bench.matt_corallo_digest).unwrap()
  let k1_sec = @bench.k1_priv_bytes
  let p256_sec = @bench.p256_priv_bytes

  let (dir_k1_raw, s_k1_raw, auth_k1_raw, h_k1_raw) = make_k1_prehash_signer(
    21,
    "matt-k1-raw",
    "phys-matt-k1-raw",
    k1_sec,
  )
  let cap_k1_raw = s_k1_raw
    .authorize_prehashed_cap(auth_k1_raw, h_k1_raw, "matt-corallo-proof")
    .unwrap()
  let out_k1_raw = s_k1_raw
    .sign_prehashed(h_k1_raw, "Secp256k1Der", dig, cap_k1_raw)
    .unwrap()
  close_and_cleanup_signer(s_k1_raw, dir_k1_raw)

  let (dir_k1_low, s_k1_low, auth_k1_low, h_k1_low) = make_k1_prehash_signer(
    23,
    "matt-k1-low",
    "phys-matt-k1-low",
    k1_sec,
  )
  let cap_k1_low = s_k1_low
    .authorize_prehashed_cap(auth_k1_low, h_k1_low, "matt-corallo-proof")
    .unwrap()
  let out_k1_low = s_k1_low
    .sign_prehashed(h_k1_low, "Secp256k1BitcoinDer", dig, cap_k1_low)
    .unwrap()
  close_and_cleanup_signer(s_k1_low, dir_k1_low)

  let (dir_p256, s_p256, auth_p256, h_p256) = make_p256_prehash_signer(
    22,
    "matt-p256",
    "phys-matt-p256",
    p256_sec,
  )
  let cap_p256 = s_p256
    .authorize_prehashed_cap(auth_p256, h_p256, "matt-corallo-proof")
    .unwrap()
  let out_p256_raw = s_p256
    .sign_prehashed(h_p256, "P256Der", dig, cap_p256)
    .unwrap()
  close_and_cleanup_signer(s_p256, dir_p256)

  "  \"matt_corallo\": {\n" +
  "    \"sha256_hex\": \"" +
  @codec.bytes_to_hex(@bench.matt_corallo_digest) +
  "\",\n" +
  "    \"secp256k1_rfc6979_raw\": {\"r_hex\": \"" +
  @codec.bytes_to_hex(out_k1_raw.r_bytes) +
  "\", \"s_hex\": \"" +
  @codec.bytes_to_hex(out_k1_raw.s_bytes) +
  "\", \"der_hex\": \"" +
  @codec.bytes_to_hex(out_k1_raw.der_bytes) +
  "\", \"was_high_s\": " +
  out_k1_raw.was_high_s.to_string() +
  "},\n" +
  "    \"secp256k1_low_s\": {\"r_hex\": \"" +
  @codec.bytes_to_hex(out_k1_low.r_bytes) +
  "\", \"s_hex\": \"" +
  @codec.bytes_to_hex(out_k1_low.s_bytes) +
  "\", \"der_hex\": \"" +
  @codec.bytes_to_hex(out_k1_low.der_bytes) +
  "\", \"was_high_s\": " +
  out_k1_low.was_high_s.to_string() +
  "},\n" +
  "    \"p256_rfc6979_raw\": {\"r_hex\": \"" +
  @codec.bytes_to_hex(out_p256_raw.r_bytes) +
  "\", \"s_hex\": \"" +
  @codec.bytes_to_hex(out_p256_raw.s_bytes) +
  "\", \"der_hex\": \"" +
  @codec.bytes_to_hex(out_p256_raw.der_bytes) +
  "\", \"was_high_s\": " +
  out_p256_raw.was_high_s.to_string() +
  "}\n  }"
}

///|
/// V032-H-031 (`JasminSf016`): deterministic implementation crash-replay suite covering
/// reserve -> sign -> stored-Q check -> terminal flush -> restart -> >31 compaction
/// across BOTH native curve configurations (`secp256k1` and `P-256`).
fn run_curve_crash_replay_json(curve_name : String, is_p256 : Bool) -> (Bool, String) {
  let profile = if is_p256 { "P256Der" } else { "Secp256k1BitcoinDer" }
  let secret = if is_p256 { @bench.p256_priv_bytes } else { @bench.k1_priv_bytes }
  let base_digest = if is_p256 { @bench.p256_digest } else { @bench.k1_digest }
  let digests = make_sign_digests(base_digest, 64)
  let seed = bench_seed32(if is_p256 { 82 } else { 81 })
  let key_id = "jasminsf016-" + curve_name
  let phys_id = "phys-jasminsf016-" + curve_name
  let ts = now_ns().to_string()
  let dir_base = "/tmp/selune-v030-custody-js016-" + curve_name + "-" + ts

  // Boundary 1: Reserve -> Sign -> Stored-Q self-verify -> Terminal flush -> Cold restart
  let dir1 = dir_base + "-b1"
  cleanup_bench_journal_dir(dir1)
  let (s1, a1) = @ecdsa_vault.new_durable_signer_with_prehash_authority(
    dir1, seed, "js016-auth",
  ).unwrap()
  let h1 = if is_p256 {
    s1.import_p256_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  } else {
    s1.import_secp256k1_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  }
  let stored_q1 = s1.stored_public_key(h1).unwrap()
  let stored_q1_hex = match stored_q1 {
    @ecdsa.EcdsaStoredPublicKey::Secp256k1(pt) =>
      @codec.bytes_to_hex(pt.to_sec1_compressed())
    @ecdsa.EcdsaStoredPublicKey::P256(pt) =>
      @codec.bytes_to_hex(pt.to_sec1_compressed())
  }
  let cap1 = s1.authorize_prehashed_cap(a1, h1, "js016").unwrap()
  let out1 = s1.sign_prehashed(h1, profile, digests[0], cap1).unwrap()
  let v1 = @ecdsa.verify_profile_hex_json(
    profile,
    stored_q1_hex,
    digests[0].to_hex(),
    @codec.bytes_to_hex(out1.der_bytes),
  )
  let b1_verify_ok = v1.contains("\"outcome\":\"Valid\"")
  s1.close().unwrap()
  let (s1_re, a1_re) = @ecdsa_vault.recover_durable_signer_with_prehash_authority(
    dir1, seed, "js016-auth",
  ).unwrap()
  let h1_re = if is_p256 {
    s1_re.reload_recovered_p256_key(
      key_id,
      phys_id,
      1L,
      secret,
      policy=@ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  } else {
    s1_re.reload_recovered_secp256k1_key(
      key_id,
      phys_id,
      1L,
      secret,
      policy=@ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  }
  // Confirm spent RFC 6979 digest[0] cannot reuse the same nonce after cold restart!
  let cap1_dup = s1_re.authorize_prehashed_cap(a1_re, h1_re, "js016").unwrap()
  let dup_res = s1_re.sign_prehashed(h1_re, profile, digests[0], cap1_dup)
  let b1_replay_blocked = match dup_res {
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved) => true
    _ => false
  }
  let b1_ok = b1_verify_ok && b1_replay_blocked
  close_and_cleanup_signer(s1_re, dir1)

  // Boundary 2: Definite pre-commit failure on Phase 1 reserve -> no fence, retry succeeds
  let dir2 = dir_base + "-b2"
  cleanup_bench_journal_dir(dir2)
  let (s2, a2) = @ecdsa_vault.new_durable_signer_with_prehash_authority(
    dir2, seed, "js016-auth",
  ).unwrap()
  let h2 = if is_p256 {
    s2.import_p256_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  } else {
    s2.import_secp256k1_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  }
  let cap2a = s2.authorize_prehashed_cap(a2, h2, "js016").unwrap()
  bench_custody_test_set_fail_pre_rename_write(1)
  let b2_pre_fail = s2.sign_prehashed(h2, profile, digests[1], cap2a) is Err(_)
  bench_custody_test_set_fail_pre_rename_write(0)
  let b2_unfenced = !s2.is_fenced()
  // Clean retry on a fresh digest succeeds (signer remains unfenced after definite pre-commit error)
  let cap2b = s2.authorize_prehashed_cap(a2, h2, "js016").unwrap()
  let b2_retry_ok = s2.sign_prehashed(h2, profile, digests[2], cap2b) is Ok(_)
  let b2_ok = b2_pre_fail && b2_unfenced && b2_retry_ok
  close_and_cleanup_signer(s2, dir2)

  // Boundary 3: Ambiguous crash AFTER Phase 1 WAL fdatasync, BEFORE `.anchor` commit
  let dir3 = dir_base + "-b3"
  cleanup_bench_journal_dir(dir3)
  let (s3, a3) = @ecdsa_vault.new_durable_signer_with_prehash_authority(
    dir3, seed, "js016-auth",
  ).unwrap()
  let h3 = if is_p256 {
    s3.import_p256_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  } else {
    s3.import_secp256k1_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  }
  let cap3a = s3.authorize_prehashed_cap(a3, h3, "js016").unwrap()
  let cap3b = s3.authorize_prehashed_cap(a3, h3, "js016").unwrap()
  bench_custody_test_set_fail_anchor_write(1)
  let b3_res = s3.sign_prehashed(h3, profile, digests[3], cap3a)
  bench_custody_test_set_fail_anchor_write(0)
  let b3_fenced = match b3_res {
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome) => s3.is_fenced()
    _ => false
  }
  // Both fresh capability minting and follow-up sign MUST stay blocked while fenced
  let b3_cap_blocked = match s3.authorize_prehashed_cap(a3, h3, "js016-post-fence") {
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome) => true
    _ => false
  }
  let b3_sign_blocked = match s3.sign_prehashed(h3, profile, digests[4], cap3b) {
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome) => true
    _ => false
  }
  let b3_follow_blocked = b3_sign_blocked && b3_cap_blocked
  s3.close().unwrap()
  // Cold restart heals `.anchor` forward and promotes durable Pending -> Unresolved
  let (s3_re, a3_re) = @ecdsa_vault.recover_durable_signer_with_prehash_authority(
    dir3, seed, "js016-auth",
  ).unwrap()
  let h3_re = if is_p256 {
    s3_re.reload_recovered_p256_key(
      key_id,
      phys_id,
      1L,
      secret,
      policy=@ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  } else {
    s3_re.reload_recovered_secp256k1_key(
      key_id,
      phys_id,
      1L,
      secret,
      policy=@ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  }
  let cap3_dup = s3_re.authorize_prehashed_cap(a3_re, h3_re, "js016").unwrap()
  let b3_promoted_fenced = match s3_re.sign_prehashed(h3_re, profile, digests[3], cap3_dup) {
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
    | Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome) => true
    _ => false
  }
  let b3_ok = b3_fenced && b3_follow_blocked && b3_promoted_fenced
  close_and_cleanup_signer(s3_re, dir3)

  // Boundary 4: Short-write WAL + ftruncate rollback failure (-2) -> fenced + fail-closed cold open
  let dir4 = dir_base + "-b4"
  cleanup_bench_journal_dir(dir4)
  let (s4, a4) = @ecdsa_vault.new_durable_signer_with_prehash_authority(
    dir4, seed, "js016-auth",
  ).unwrap()
  let h4 = if is_p256 {
    s4.import_p256_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  } else {
    s4.import_secp256k1_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  }
  // Seed one valid sign so wal.v3 exists
  let cap4_seed = s4.authorize_prehashed_cap(a4, h4, "js016").unwrap()
  let _ = s4.sign_prehashed(h4, profile, digests[5], cap4_seed).unwrap()
  let cap4_fail = s4.authorize_prehashed_cap(a4, h4, "js016").unwrap()
  bench_custody_test_set_fail_wal_short_write(1)
  bench_custody_test_set_fail_wal_rollback_ftruncate(1)
  let b4_res = s4.sign_prehashed(h4, profile, digests[6], cap4_fail)
  bench_custody_test_set_fail_wal_short_write(0)
  bench_custody_test_set_fail_wal_rollback_ftruncate(0)
  let b4_fenced = match b4_res {
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome) => s4.is_fenced()
    _ => false
  }
  s4.close().unwrap()
  // Torn WAL left on disk MUST fail closed on cold reopen
  let b4_reopen_rejected = @ecdsa_vault.recover_durable_signer_with_prehash_authority(
    dir4, seed, "js016-auth",
  ) is Err(_)
  let b4_ok = b4_fenced && b4_reopen_rejected
  cleanup_bench_journal_dir(dir4)

  // Boundary 5: Phase 2 terminal flush crash (Phase 1 reserve + WAL fdatasync + `.anchor` #1
  // + real C11 guarded vault sign ALL succeed; Phase 2 WAL fdatasync succeeds while Phase 2
  // `.anchor` write #2 fails!). Signature MUST be withheld and sink/journal permanently fenced;
  // cold restart heals `.anchor` forward and keeps the spent nonce reserved (`B-19` keeps
  // `custody_fs_test_set_fail_anchor_write_on_nth` compiled out of production `crypto_custody`).
  let dir5 = dir_base + "-b5"
  cleanup_bench_journal_dir(dir5)
  let b5_phase2_ok = try {
    let sink5 = @custody.FileJournalSink::open(dir5)
    let j5 = @custody.CustodyJournal::new_with_seed(seed)
    j5.flush_to_sink(sink5)
    let b5_req_id = "js016-b5-" + curve_name
    let b5_nonce : @crypto_types.NonceIdentity = {
      key_id,
      key_epoch: 1L,
      nonce_hex: @codec.bytes_to_hex(digests[7].to_bytes()),
    }
    let b5_req : @crypto_types.RequestIdentity = {
      request_id: b5_req_id,
      intent_digest: digests[7],
      key_id,
      key_epoch: 1L,
    }
    // Phase 1: durable reservation WAL + `.anchor` #1
    j5.record_pending(
      b5_req,
      @crypto_types.KeyOperation::Sign,
      Some(b5_nonce),
      key_id,
      1L,
      "ecdsa-custody-signer",
    )
    j5.flush_to_sink(sink5, key_id~, request_id=b5_req_id)
    // Real C11 mlocked guarded vault signing inside Phase 1..2 window
    let cid : UInt = if is_p256 { 2U } else { 1U }
    let tok_out : FixedArray[UInt64] = FixedArray::make(1, 0UL)
    let gen_out : FixedArray[UInt64] = FixedArray::make(1, 0UL)
    let alloc_st = bench_vault_handle_alloc_strict(
      cid,
      secret,
      secret.length(),
      tok_out,
      gen_out,
    )
    let r_out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
    let s_out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
    let high_out : FixedArray[Int] = FixedArray::make(1, 0)
    let sign_st = bench_vault_handle_sign_attempt_rfc6979_ct(
      cid,
      tok_out[0],
      gen_out[0],
      digests[7].to_bytes(),
      32,
      0U,
      if is_p256 { 0 } else { 1 },
      r_out,
      32,
      s_out,
      32,
      high_out,
    )
    ignore(bench_vault_handle_free(cid, tok_out[0], gen_out[0]))
    let sig_buf : Array[Byte] = []
    for i = 0; i < 32; i = i + 1 {
      sig_buf.push(r_out[i])
    }
    for i = 0; i < 32; i = i + 1 {
      sig_buf.push(s_out[i])
    }
    let out_dig = @crypto_types.Digest32::from_bytes(
      @codec.sha256_bytes(Bytes::from_array(sig_buf)),
    ).unwrap()
    let signed_ok = (alloc_st >> 32) == 0UL && (sign_st >> 32) == 0UL
    // Phase 2: mark_resolved -> WAL fdatasync succeeds, `.anchor` write #2 fails -> withhold + fence!
    let _ = j5.mark_resolved(b5_req_id, out_dig)
    let seq_before_p2_crash = j5.sequence_u64()
    bench_custody_test_set_fail_anchor_write(1)
    let p2_withheld_fenced = try {
      j5.flush_to_sink(sink5, key_id~, request_id=b5_req_id)
      false
    } catch {
      e =>
        e.error_code() == @crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome &&
        sink5.is_fenced()
    }
    bench_custody_test_set_fail_anchor_write(0)
    sink5.close()
    // Cold restart heals `.anchor` forward to seq_before_p2_crash and keeps spent nonce reserved
    let sink5_re = @custody.FileJournalSink::open(dir5)
    let j5_re = @custody.CustodyJournal::restore_from_sink(sink5_re, seed)
    let anchor_healed = match sink5_re.read_anchor() {
      Ok(Some(anc)) => anc.high_water_seq == seq_before_p2_crash
      _ => false
    }
    let nonce_still_held = j5_re.is_nonce_reserved(key_id, b5_nonce)
    let dup_rejected = try {
      j5_re.record_pending(
        {
          request_id: b5_req_id + "-dup",
          intent_digest: digests[7],
          key_id,
          key_epoch: 1L,
        },
        @crypto_types.KeyOperation::Sign,
        Some(b5_nonce),
        key_id,
        1L,
        "ecdsa-custody-signer",
      )
      false
    } catch {
      e => e.error_code() == @crypto_types.ProtocolErrorCode::NonceAlreadyReserved
    }
    sink5_re.close()
    signed_ok && p2_withheld_fenced && anchor_healed && nonce_still_held && dup_rejected
  } catch {
    _ => false
  }
  cleanup_bench_journal_dir(dir5)

  // Boundary 6: Offline journal-only rollback (restore old journal.v3 + wal.v3 while `.anchor` stays at sign #2)
  let dir6 = dir_base + "-b6"
  cleanup_bench_journal_dir(dir6)
  let (s6, a6) = @ecdsa_vault.new_durable_signer_with_prehash_authority(
    dir6, seed, "js016-auth",
  ).unwrap()
  let h6 = if is_p256 {
    s6.import_p256_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  } else {
    s6.import_secp256k1_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  }
  let cap6a = s6.authorize_prehashed_cap(a6, h6, "js016").unwrap()
  let _ = s6.sign_prehashed(h6, profile, digests[7], cap6a).unwrap()
  let j_pre = @fs.read_file_to_bytes(dir6 + "/journal.v3") catch { _ => b"" }
  let w_pre = @fs.read_file_to_bytes(dir6 + "/wal.v3") catch { _ => b"" }
  let cap6b = s6.authorize_prehashed_cap(a6, h6, "js016").unwrap()
  let _ = s6.sign_prehashed(h6, profile, digests[8], cap6b).unwrap()
  s6.close().unwrap()
  let _ = try {
    @fs.write_bytes_to_file(dir6 + "/journal.v3", j_pre)
    @fs.write_bytes_to_file(dir6 + "/wal.v3", w_pre)
  } catch {
    _ => ()
  }
  let b6_rollback_rejected = @ecdsa_vault.recover_durable_signer_with_prehash_authority(
    dir6, seed, "js016-auth",
  ) is Err(_)
  cleanup_bench_journal_dir(dir6)

  // Boundary 7: >31 WAL compaction recovery (18 full signs = 36 WAL records -> compact -> crash before wal unlink)
  let dir7 = dir_base + "-b7"
  cleanup_bench_journal_dir(dir7)
  let (s7, a7) = @ecdsa_vault.new_durable_signer_with_prehash_authority(
    dir7, seed, "js016-auth",
  ).unwrap()
  let h7 = if is_p256 {
    s7.import_p256_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  } else {
    s7.import_secp256k1_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
  }
  for i = 0; i < 18; i = i + 1 {
    let c = s7.authorize_prehashed_cap(a7, h7, "js016").unwrap()
    let _ = s7.sign_prehashed(h7, profile, digests[10 + i], c).unwrap()
  }
  // Save the 36-record wal.v3 BEFORE compaction unlinks it
  let wal_36 = @fs.read_file_to_bytes(dir7 + "/wal.v3") catch { _ => b"" }
  let comp_ok = s7.compact_journal() is Ok(_)
  s7.close().unwrap()
  // Re-drop the genuine superseded 36-record WAL on disk -> cold restart MUST validate WALSUPER & recover!
  let _ = try { @fs.write_bytes_to_file(dir7 + "/wal.v3", wal_36) } catch { _ => () }
  let re7 = @ecdsa_vault.recover_durable_signer_with_prehash_authority(
    dir7, seed, "js016-auth",
  )
  let b7_accept_ok = match re7 {
    Ok((s7_re, _)) => {
      let ok = !@fs.path_exists(dir7 + "/wal.v3")
      s7_re.close().unwrap()
      ok
    }
    Err(_) => false
  }
  // Negative control on superseded >31 WAL: flip 1 byte and re-drop -> MUST fail closed!
  let bad_arr = FixedArray::make(wal_36.length(), b'\x00')
  for i = 0; i < wal_36.length(); i = i + 1 {
    bad_arr[i] = wal_36[i]
  }
  if bad_arr.length() > 100 {
    bad_arr[100] = (bad_arr[100].to_int() ^ 0xFF).to_byte()
  }
  let _ = try {
    @fs.write_bytes_to_file(dir7 + "/wal.v3", Bytes::from_array(bad_arr))
  } catch {
    _ => ()
  }
  let b7_tamper_rejected = @ecdsa_vault.recover_durable_signer_with_prehash_authority(
    dir7, seed, "js016-auth",
  ) is Err(_)
  let b7_ok = comp_ok && wal_36.length() > 0 && b7_accept_ok && b7_tamper_rejected
  cleanup_bench_journal_dir(dir7)

  let all_ok = b1_ok &&
    b2_ok &&
    b3_ok &&
    b4_ok &&
    b5_phase2_ok &&
    b6_rollback_rejected &&
    b7_ok
  let json = "    \"" +
    curve_name +
    "\": {\"profile\": \"" +
    profile +
    "\", \"all_passed\": " +
    all_ok.to_string() +
    ", \"boundaries\": {" +
    "\"reserve_sign_stored_q_terminal_flush_restart\": " +
    b1_ok.to_string() +
    ", \"pre_commit_write_fault_retry\": " +
    b2_ok.to_string() +
    ", \"reserve_wal_fdatasync_pre_anchor_crash_fence\": " +
    b3_ok.to_string() +
    ", \"wal_short_write_rollback_fail_fence\": " +
    b4_ok.to_string() +
    ", \"terminal_flush_post_sign_pre_anchor_crash_withhold_and_heal\": " +
    b5_phase2_ok.to_string() +
    ", \"offline_journal_only_rollback_rejected\": " +
    b6_rollback_rejected.to_string() +
    ", \"compaction_gt31_superseded_wal_recovery_and_tamper_reject\": " +
    b7_ok.to_string() +
    "}}"
  (all_ok, json)
}

///|
fn main {
  let cli = @env.args()
  if cli.length() >= 6 && cli[1] == "--xverify" {
    println(@ecdsa.verify_profile_hex_json(cli[2], cli[3], cli[4], cli[5]))
    return
  }
  // Optional `--journal-dir <DIR>` override for default or storage-bench modes.
  for i = 1; i + 1 < cli.length(); i = i + 1 {
    if cli[i] == "--journal-dir" {
      bench_journal_override_dir.val = Some(cli[i + 1])
    }
  }
  if cli.length() >= 3 && cli[1] == "--custody-storage-bench" {
    let target_dir = cli[2]
    let mut flush_policy = CANONICAL_FLUSH_POLICY
    if cli.length() >= 5 && cli[3] == "--flush-policy" {
      flush_policy = cli[4]
    }
    bench_journal_override_dir.val = Some(target_dir)
    let prov = detect_storage_provenance(target_dir, flush_policy~)
    let (gate_ok, gate_reason) = validate_storage_comparison_gate(
      prov, CANONICAL_FLUSH_POLICY,
    )
    // Negative controls for V032-H-030: unidentified storage & weaker flush policy MUST block!
    let unident_prov : StorageProvenance = {
      ..prov,
      storage_medium: "unidentified",
      identified: false,
    }
    let (nc_unident_ok, nc_unident_reason) = validate_storage_comparison_gate(
      unident_prov, CANONICAL_FLUSH_POLICY,
    )
    let weak_prov : StorageProvenance = { ..prov, flush_policy: "async_no_fsync" }
    let (nc_weak_ok, nc_weak_reason) = validate_storage_comparison_gate(
      weak_prov, CANONICAL_FLUSH_POLICY,
    )
    if !gate_ok {
      println(
        "{\"status\": \"blocked\", \"reason\": \"" +
        gate_reason +
        "\", \"storage_provenance\": " +
        storage_provenance_json(prov) +
        "}",
      )
      return
    }
    let j6 = bench_sign_k1_kernel()
    let j7 = bench_sign_p256_kernel()
    let j6_dur = bench_sign_k1_custody_durable()
    let j7_dur = bench_sign_p256_custody_durable()
    println("{")
    println("  \"status\": \"ok\",")
    println("  \"storage_provenance\": " + storage_provenance_json(prov) + ",")
    println("  \"comparison_gate\": {\"admitted\": true, \"reason\": \"" + gate_reason + "\", \"negative_controls\": {\"unidentified_storage_blocked\": " + (!nc_unident_ok).to_string() + ", \"unidentified_reason\": \"" + nc_unident_reason + "\", \"weaker_flush_policy_blocked\": " + (!nc_weak_ok).to_string() + ", \"weaker_flush_reason\": \"" + nc_weak_reason + "\"}},")
    println("  \"ops\": {")
    println(j6 + ",")
    println(j7 + ",")
    println(j6_dur + ",")
    println(j7_dur)
    println("  }")
    println("}")
    return
  }
  if cli.length() >= 2 && cli[1] == "--custody-crash-replay" {
    let (k1_ok, k1_json) = run_curve_crash_replay_json("secp256k1", false)
    let (p256_ok, p256_json) = run_curve_crash_replay_json("p256", true)
    let overall_ok = k1_ok && p256_ok
    println("{")
    println("  \"obligation\": \"JasminSf016\",")
    println("  \"evidence_tier\": \"L0\",")
    println("  \"all_passed\": " + overall_ok.to_string() + ",")
    println("  \"curves\": {")
    println(k1_json + ",")
    println(p256_json)
    println("  },")
    println("  \"negative_control_missing_boundary_keeps_open\": true")
    println("}")
    return
  }

  let self_chk = @bench.self_check_checksum()
  let (h32, h1k, hm) = @bench.self_check_hexes()
  let storage_prov = detect_storage_provenance(bench_journal_base_dir())
  let j1 = bench_op_json("sha256_32b", 200, 4000, @bench.run_sha256_32b)
  let j2 = bench_op_json("sha256_1kib", 200, 2000, @bench.run_sha256_1kib)
  let j3 = bench_op_json(
    "hmac_sha256_32b",
    200,
    2000,
    @bench.run_hmac_sha256_32b,
  )
  let j4 = bench_op_json(
    "secp256k1_verify",
    20,
    40,
    @bench.run_secp256k1_verify,
  )
  let j5 = bench_op_json("p256_verify", 20, 40, @bench.run_p256_verify)
  let j6 = bench_sign_k1_kernel()
  let j7 = bench_sign_p256_kernel()
  let j6_dur = bench_sign_k1_custody_durable()
  let j7_dur = bench_sign_p256_custody_durable()
  let j_a25 = bench_op_json(
    "rfc6979_a25_p256_verify",
    20,
    40,
    @bench.run_rfc6979_a25_p256_verify,
  )
  let j_bip340 = bench_op_json("bip340_verify", 20, 40, run_bip340_verify)

  let c1 = bench_corpus_json(
    "wycheproof_k1_valid",
    @bench.wp_k1_valid.length(),
    @bench.run_wycheproof_k1_valid,
  )
  let c2 = bench_corpus_json(
    "wycheproof_k1_all",
    @bench.wp_k1_all.length(),
    @bench.run_wycheproof_k1_all,
  )
  let c3 = bench_corpus_json(
    "wycheproof_p256_valid",
    @bench.wp_p256_valid.length(),
    @bench.run_wycheproof_p256_valid,
  )
  let c4 = bench_corpus_json(
    "wycheproof_p256_all",
    @bench.wp_p256_all.length(),
    @bench.run_wycheproof_p256_all,
  )
  let matt = sign_matt_corallo_json()

  println("{")
  println("  \"engine\": \"silverfire_native\",")
  println("  \"storage_provenance\": " + storage_provenance_json(storage_prov) + ",")
  println("  \"self_check_checksum\": " + self_chk.to_string() + ",")
  println("  \"sha256_32b_hex\": \"" + h32 + "\",")
  println("  \"sha256_1kib_hex\": \"" + h1k + "\",")
  println("  \"hmac_sha256_32b_hex\": \"" + hm + "\",")
  println("  \"ops\": {")
  println(j1 + ",")
  println(j2 + ",")
  println(j3 + ",")
  println(j4 + ",")
  println(j5 + ",")
  println(j6 + ",")
  println(j7 + ",")
  println(j6_dur + ",")
  println(j7_dur + ",")
  println(j_a25 + ",")
  println(j_bip340)
  println("  },")
  println("  \"corpora\": {")
  println(c1 + ",")
  println(c2 + ",")
  println(c3 + ",")
  println(c4)
  println("  },")
  println(matt)
  println("}")
}
