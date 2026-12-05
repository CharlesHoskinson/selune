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
let bench_journal_seq : Ref[Int] = { val: 0 }

///|
fn bench_journal_base_dir() -> String {
  if @fs.path_exists("/mnt/ai-scratch") {
    "/mnt/ai-scratch/ecdsa-bench-journal"
  } else {
    "/tmp/ecdsa-bench-journal"
  }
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
  signer.close()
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
  secret : @field.SecretScalarSecp256k1,
  reason : String,
) -> (
  String,
  @ecdsa.EcdsaCustodySigner,
  @ecdsa.EcdsaKeyHandle,
  @ecdsa.PrehashedSignCap,
) {
  let (dir, signer, auth) = open_durable_bench_signer(seed_tag)
  let handle = signer
    .import_secp256k1_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    )
    .unwrap()
  let cap = signer.authorize_prehashed_cap(auth, handle, reason).unwrap()
  (dir, signer, handle, cap)
}

///|
fn make_p256_prehash_signer(
  seed_tag : Int,
  key_id : String,
  phys_id : String,
  secret : @field.SecretScalarP256,
  reason : String,
) -> (
  String,
  @ecdsa.EcdsaCustodySigner,
  @ecdsa.EcdsaKeyHandle,
  @ecdsa.PrehashedSignCap,
) {
  let (dir, signer, auth) = open_durable_bench_signer(seed_tag)
  let handle = signer
    .import_p256_key_with_policy(
      key_id,
      phys_id,
      1L,
      secret,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    )
    .unwrap()
  let cap = signer.authorize_prehashed_cap(auth, handle, reason).unwrap()
  (dir, signer, handle, cap)
}

///|
fn bench_sign_k1() -> String {
  let secret = @field.SecretScalarSecp256k1::from_be_bytes(@bench.k1_priv_bytes).unwrap()
  let digests = make_sign_digests(@bench.k1_digest, 600)

  let (check_dir, check_signer, check_handle, check_cap) = make_k1_prehash_signer(
    1,
    "bench-k1",
    "phys-bench-k1",
    secret,
    "silverfire-bench",
  )
  if check_handle.curve() != @vocab.EcdsaCurve::Secp256k1 {
    close_and_cleanup_signer(check_signer, check_dir)
    abort("secp256k1_sign_ct handle curve mismatch")
  }
  let out0 = check_signer
    .sign_prehashed(check_handle, "Secp256k1BitcoinDer", digests[0], check_cap)
    .unwrap()
  close_and_cleanup_signer(check_signer, check_dir)
  if @codec.bytes_to_hex(out0.r_bytes) != @bench.k1_expected_r_hex ||
    @codec.bytes_to_hex(out0.s_bytes) != @bench.k1_expected_s_low_hex {
    abort("secp256k1_sign_ct frozen vector mismatch")
  }

  let (warm_dir, warm_signer, warm_handle, warm_cap) = make_k1_prehash_signer(
    2,
    "bench-k1",
    "phys-bench-k1",
    secret,
    "silverfire-bench",
  )
  let mut acc = 0
  for i = 0; i < 20; i = i + 1 {
    let s = warm_signer
      .sign_prehashed(warm_handle, "Secp256k1BitcoinDer", digests[i], warm_cap)
      .unwrap()
    acc = acc ^ s.r_bytes[0].to_int() ^ s.s_bytes[0].to_int()
  }
  close_and_cleanup_signer(warm_signer, warm_dir)

  let mut iters = 15
  for _c = 0; _c < 8; _c = _c + 1 {
    let (dir, signer, handle, cap) = make_k1_prehash_signer(
      3,
      "bench-k1",
      "phys-bench-k1",
      secret,
      "silverfire-bench",
    )
    let t0 = now_ns()
    for i = 0; i < iters; i = i + 1 {
      let s = signer
        .sign_prehashed(handle, "Secp256k1BitcoinDer", digests[i], cap)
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
    let (dir, signer, handle, cap) = make_k1_prehash_signer(
      4,
      "bench-k1",
      "phys-bench-k1",
      secret,
      "silverfire-bench",
    )
    let t0 = now_ns()
    for i = 0; i < iters; i = i + 1 {
      let s = signer
        .sign_prehashed(handle, "Secp256k1BitcoinDer", digests[i], cap)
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
  "    \"secp256k1_sign_ct\": {\"status\": \"ok\", \"includes_self_verify_and_journal\": true, \"batches\": " +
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
fn bench_sign_p256() -> String {
  let secret = @field.SecretScalarP256::from_be_bytes(@bench.p256_priv_bytes).unwrap()
  let digests = make_sign_digests(@bench.p256_digest, 600)

  let (check_dir, check_signer, check_handle, check_cap) = make_p256_prehash_signer(
    11,
    "bench-p256",
    "phys-bench-p256",
    secret,
    "silverfire-bench",
  )
  if check_handle.curve() != @vocab.EcdsaCurve::P256 {
    close_and_cleanup_signer(check_signer, check_dir)
    abort("p256_sign_ct handle curve mismatch")
  }
  let out0 = check_signer
    .sign_prehashed(check_handle, "P256Der", digests[0], check_cap)
    .unwrap()
  close_and_cleanup_signer(check_signer, check_dir)
  if @codec.bytes_to_hex(out0.r_bytes) != @bench.p256_expected_r_hex ||
    @codec.bytes_to_hex(out0.s_bytes) != @bench.p256_expected_s_low_hex {
    abort("p256_sign_ct frozen vector mismatch")
  }

  let (warm_dir, warm_signer, warm_handle, warm_cap) = make_p256_prehash_signer(
    12,
    "bench-p256",
    "phys-bench-p256",
    secret,
    "silverfire-bench",
  )
  let mut acc = 0
  for i = 0; i < 20; i = i + 1 {
    let s = warm_signer
      .sign_prehashed(warm_handle, "P256Der", digests[i], warm_cap)
      .unwrap()
    acc = acc ^ s.r_bytes[0].to_int() ^ s.s_bytes[0].to_int()
  }
  close_and_cleanup_signer(warm_signer, warm_dir)

  let mut iters = 15
  for _c = 0; _c < 8; _c = _c + 1 {
    let (dir, signer, handle, cap) = make_p256_prehash_signer(
      13,
      "bench-p256",
      "phys-bench-p256",
      secret,
      "silverfire-bench",
    )
    let t0 = now_ns()
    for i = 0; i < iters; i = i + 1 {
      let s = signer
        .sign_prehashed(handle, "P256Der", digests[i], cap)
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
    let (dir, signer, handle, cap) = make_p256_prehash_signer(
      14,
      "bench-p256",
      "phys-bench-p256",
      secret,
      "silverfire-bench",
    )
    let t0 = now_ns()
    for i = 0; i < iters; i = i + 1 {
      let s = signer
        .sign_prehashed(handle, "P256Der", digests[i], cap)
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
  "    \"p256_sign_ct\": {\"status\": \"ok\", \"includes_self_verify_and_journal\": true, \"batches\": " +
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
  let k1_sec = @field.SecretScalarSecp256k1::from_be_bytes(@bench.k1_priv_bytes).unwrap()
  let p256_sec = @field.SecretScalarP256::from_be_bytes(@bench.p256_priv_bytes).unwrap()

  let (dir_k1, s_k1, h_k1, cap_k1) = make_k1_prehash_signer(
    21,
    "matt-k1",
    "phys-matt-k1",
    k1_sec,
    "matt-corallo-proof",
  )
  let out_k1_raw = s_k1
    .sign_prehashed(h_k1, "Secp256k1Der", dig, cap_k1)
    .unwrap()
  let out_k1_low = s_k1
    .sign_prehashed(h_k1, "Secp256k1BitcoinDer", dig, cap_k1)
    .unwrap()
  close_and_cleanup_signer(s_k1, dir_k1)

  let (dir_p256, s_p256, h_p256, cap_p256) = make_p256_prehash_signer(
    22,
    "matt-p256",
    "phys-matt-p256",
    p256_sec,
    "matt-corallo-proof",
  )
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
fn main {
  let cli = @env.args()
  if cli.length() >= 3 &&
    (cli[1] == "--core-verify-k1" || cli[1] == "--naive-verify-k1") {
    let count = @string.parse_int(cli[2]) catch {
      _ => abort("invalid core verification count")
    }
    if count <= 0 {
      abort("core verification count must be positive")
    }
    let digest_bytes = if cli.length() >= 4 && cli[3] == "tampered" {
      @codec.hex_to_bytes(
        "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1c0",
      ) catch {
        _ => abort("invalid pinned tampered digest")
      }
    } else {
      @bench.k1_digest
    }
    if cli[1] == "--naive-verify-k1" {
      let curve = @ref.secp256k1()
      let q_ref = @ref.decode_sec1_point(curve, @bench.k1_pub_comp).unwrap()
      let z_ref = @ref.bytes_to_bigint_be(digest_bytes)
      let r_ref = @ref.hex_to_bigint(@bench.k1_expected_r_hex)
      let s_ref = @ref.hex_to_bigint(@bench.k1_expected_s_low_hex)
      let mut valid_ref = 0
      for _i = 0; _i < count; _i = _i + 1 {
        if @ref.verify_z_ref(curve, q_ref, z_ref, r_ref, s_ref, @ref.StrictLowS) {
          valid_ref = valid_ref + 1
        }
      }
      println(valid_ref.to_string())
      return
    }
    let q = @curve.AffinePointSecp256k1::from_sec1_bytes(@bench.k1_pub_comp).unwrap()
    let digest = @crypto_types.Digest32::from_bytes(digest_bytes).unwrap()
    let r_bytes = @codec.hex_to_bytes(@bench.k1_expected_r_hex) catch {
      _ => abort("invalid pinned r")
    }
    let s_bytes = @codec.hex_to_bytes(@bench.k1_expected_s_low_hex) catch {
      _ => abort("invalid pinned s")
    }
    let r = @field.FnSecp256k1::from_be_bytes(r_bytes).unwrap()
    let s = @field.FnSecp256k1::from_be_bytes(s_bytes).unwrap()
    let mut valid = 0
    for _i = 0; _i < count; _i = _i + 1 {
      let ok = @ecdsa.verify_core_secp256k1(q, digest, r, s, true) ==
        @ecdsa.EcdsaVerifyOutcome::Valid
      if ok {
        valid = valid + 1
      }
    }
    println(valid.to_string())
    return
  }
  if cli.length() >= 6 && cli[1] == "--xverify" {
    println(@ecdsa.verify_profile_hex_json(cli[2], cli[3], cli[4], cli[5]))
    return
  }

  let self_chk = @bench.self_check_checksum()
  let (h32, h1k, hm) = @bench.self_check_hexes()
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
  let j6 = bench_sign_k1()
  let j7 = bench_sign_p256()
  let j_a25 = bench_op_json(
    "rfc6979_a25_p256_verify",
    20,
    40,
    @bench.run_rfc6979_a25_p256_verify,
  )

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
  println(j_a25)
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
