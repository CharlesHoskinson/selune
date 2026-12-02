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
/// libsecp256k1 and OpenSSL: RFC 6979 DRBG in mlocked C11 vault -> CT `[k]G` +
/// `to_affine_ct` -> C11 SafeGCD62 `s = k^-1 (z + r*d) mod n` + low-S + strict
/// BIP-66 DER, without durable disk journal I/O or post-sign self-verify).
fn sign_k1_vault_kernel_once(
  d_buf : @ffi.ScopedSecretBuffer,
  order_be32 : Bytes,
  digest_bytes : Bytes,
  k_limbs : FixedArray[UInt64],
) -> (Bytes, Bytes, Bytes) {
  let k_buf = try {
    d_buf.derive_rfc6979_k_strict(digest_bytes, order_be32)
  } catch {
    _ => abort("secp256k1_sign_ct kernel: derive_rfc6979_k_strict failed")
  }
  try {
    k_buf.read_u64_le4(k_limbs)
  } catch {
    _ => {
      try {
        k_buf.wipe_free()
      } catch {
        _ => ()
      }
      abort("secp256k1_sign_ct kernel: read_u64_le4 failed")
    }
  }
  let k_u = @core.U256::from_limbs(
    k_limbs[0],
    k_limbs[1],
    k_limbs[2],
    k_limbs[3],
  )
  @ffi.wipe_u64_array(k_limbs)
  let k_nz = match @field.NonZeroScalarSecp256k1::from_u256_checked(k_u) {
    Ok(v) => v
    Err(_) => {
      try {
        k_buf.wipe_free()
      } catch {
        _ => ()
      }
      abort("secp256k1_sign_ct kernel: zero k")
    }
  }
  let big_r = @curve.scalar_mul_base_ct_secp256k1(
    @field.SecretScalarSecp256k1::from_nonzero(k_nz),
  )
  let r_aff_opt = big_r.to_affine_ct()
  let r_pt = r_aff_opt.unwrap_or(@curve.generator_secp256k1())
  let r_fn = @field.FnSecp256k1::ct_select(
    r_aff_opt.is_some_choice(),
    @field.fp_to_fn_secp256k1(r_pt.x()),
    @field.FnSecp256k1::zero(),
  )
  let r_nz = match r_fn.to_nonzero() {
    Some(v) => v
    None => {
      try {
        k_buf.wipe_free()
      } catch {
        _ => ()
      }
      abort("secp256k1_sign_ct kernel: zero r")
    }
  }
  let r_be = r_nz.to_be_bytes()
  let s_res = try {
    d_buf.ecdsa_sign_s_secp256k1(k_buf, r_be, digest_bytes, normalize_low_s=true)
  } catch {
    _ => {
      try {
        k_buf.wipe_free()
      } catch {
        _ => ()
      }
      abort("secp256k1_sign_ct kernel: ecdsa_sign_s_secp256k1 failed")
    }
  }
  try {
    k_buf.wipe_free()
  } catch {
    _ => abort("secp256k1_sign_ct kernel: k wipe_free failed")
  }
  let der = try {
    @codec.encode_ecdsa_der({ r: r_be, s: s_res.s_bytes })
  } catch {
    _ => abort("secp256k1_sign_ct kernel: encode_ecdsa_der failed")
  }
  (r_be, s_res.s_bytes, der)
}

///|
fn bench_sign_k1_kernel() -> String {
  let secret = @bench.k1_priv_bytes
  let digests = make_sign_digests(@bench.k1_digest, 600)
  let digest_bytes : Array[Bytes] = []
  for d in digests {
    digest_bytes.push(d.to_bytes())
  }
  let order_be32 = @field.secp256k1_n().to_be_bytes()
  let d_buf = try {
    @ffi.ScopedSecretBuffer::from_bytes_strict(secret)
  } catch {
    _ => abort("secp256k1_sign_ct kernel: failed to open strict guarded secret")
  }
  let k_limbs = FixedArray::make(4, 0UL)

  let (r0, s0, der0) = sign_k1_vault_kernel_once(
    d_buf,
    order_be32,
    digest_bytes[0],
    k_limbs,
  )
  if @codec.bytes_to_hex(r0) != @bench.k1_expected_r_hex ||
    @codec.bytes_to_hex(s0) != @bench.k1_expected_s_low_hex ||
    der0 != @bench.k1_der_sig {
    try {
      d_buf.wipe_free()
    } catch {
      _ => ()
    }
    abort("secp256k1_sign_ct kernel frozen vector mismatch")
  }

  let mut acc = 0
  for i = 0; i < 20; i = i + 1 {
    let (r, s, der) = sign_k1_vault_kernel_once(
      d_buf,
      order_be32,
      digest_bytes[i % digest_bytes.length()],
      k_limbs,
    )
    acc = acc ^ r[0].to_int() ^ s[0].to_int() ^ der.length()
  }

  let mut iters = 30
  for _c = 0; _c < 10; _c = _c + 1 {
    let t0 = now_ns()
    for i = 0; i < iters; i = i + 1 {
      let (r, s, der) = sign_k1_vault_kernel_once(
        d_buf,
        order_be32,
        digest_bytes[i % digest_bytes.length()],
        k_limbs,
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
      let (r, s, der) = sign_k1_vault_kernel_once(
        d_buf,
        order_be32,
        digest_bytes[i % digest_bytes.length()],
        k_limbs,
      )
      acc = acc ^ r[0].to_int() ^ s[0].to_int() ^ der.length()
    }
    let dt_ns = now_ns() - t0
    samples_us.push(dt_ns.to_double() / 1000.0 / iters.to_double())
  }
  try {
    d_buf.wipe_free()
  } catch {
    _ => abort("secp256k1_sign_ct kernel: d wipe_free failed")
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
fn sign_p256_vault_kernel_once(
  d_buf : @ffi.ScopedSecretBuffer,
  order_be32 : Bytes,
  digest_bytes : Bytes,
  k_limbs : FixedArray[UInt64],
) -> (Bytes, Bytes, Bytes) {
  let k_buf = try {
    d_buf.derive_rfc6979_k_strict(digest_bytes, order_be32)
  } catch {
    _ => abort("p256_sign_ct kernel: derive_rfc6979_k_strict failed")
  }
  try {
    k_buf.read_u64_le4(k_limbs)
  } catch {
    _ => {
      try {
        k_buf.wipe_free()
      } catch {
        _ => ()
      }
      abort("p256_sign_ct kernel: read_u64_le4 failed")
    }
  }
  let k_u = @core.U256::from_limbs(
    k_limbs[0],
    k_limbs[1],
    k_limbs[2],
    k_limbs[3],
  )
  @ffi.wipe_u64_array(k_limbs)
  let k_nz = match @field.NonZeroScalarP256::from_u256_checked(k_u) {
    Ok(v) => v
    Err(_) => {
      try {
        k_buf.wipe_free()
      } catch {
        _ => ()
      }
      abort("p256_sign_ct kernel: zero k")
    }
  }
  let big_r = @curve.scalar_mul_base_ct_p256(
    @field.SecretScalarP256::from_nonzero(k_nz),
  )
  let r_aff_opt = big_r.to_affine_ct()
  let r_pt = r_aff_opt.unwrap_or(@curve.generator_p256())
  let r_fn = @field.FnP256::ct_select(
    r_aff_opt.is_some_choice(),
    @field.fp_to_fn_p256(r_pt.x()),
    @field.FnP256::zero(),
  )
  let r_nz = match r_fn.to_nonzero() {
    Some(v) => v
    None => {
      try {
        k_buf.wipe_free()
      } catch {
        _ => ()
      }
      abort("p256_sign_ct kernel: zero r")
    }
  }
  let r_be = r_nz.to_be_bytes()
  let s_res = try {
    d_buf.ecdsa_sign_s_p256(k_buf, r_be, digest_bytes, normalize_low_s=false)
  } catch {
    _ => {
      try {
        k_buf.wipe_free()
      } catch {
        _ => ()
      }
      abort("p256_sign_ct kernel: ecdsa_sign_s_p256 failed")
    }
  }
  try {
    k_buf.wipe_free()
  } catch {
    _ => abort("p256_sign_ct kernel: k wipe_free failed")
  }
  let der = try {
    @codec.encode_ecdsa_der({ r: r_be, s: s_res.s_bytes })
  } catch {
    _ => abort("p256_sign_ct kernel: encode_ecdsa_der failed")
  }
  (r_be, s_res.s_bytes, der)
}

///|
fn bench_sign_p256_kernel() -> String {
  let secret = @bench.p256_priv_bytes
  let digests = make_sign_digests(@bench.p256_digest, 600)
  let digest_bytes : Array[Bytes] = []
  for d in digests {
    digest_bytes.push(d.to_bytes())
  }
  let order_be32 = @field.p256_n().to_be_bytes()
  let d_buf = try {
    @ffi.ScopedSecretBuffer::from_bytes_strict(secret)
  } catch {
    _ => abort("p256_sign_ct kernel: failed to open strict guarded secret")
  }
  let k_limbs = FixedArray::make(4, 0UL)

  let (r0, s0, der0) = sign_p256_vault_kernel_once(
    d_buf,
    order_be32,
    digest_bytes[0],
    k_limbs,
  )
  if @codec.bytes_to_hex(r0) != @bench.p256_expected_r_hex ||
    @codec.bytes_to_hex(s0) != @bench.p256_expected_s_low_hex ||
    der0 != @bench.p256_der_sig {
    try {
      d_buf.wipe_free()
    } catch {
      _ => ()
    }
    abort("p256_sign_ct kernel frozen vector mismatch")
  }

  let mut acc = 0
  for i = 0; i < 20; i = i + 1 {
    let (r, s, der) = sign_p256_vault_kernel_once(
      d_buf,
      order_be32,
      digest_bytes[i % digest_bytes.length()],
      k_limbs,
    )
    acc = acc ^ r[0].to_int() ^ s[0].to_int() ^ der.length()
  }

  let mut iters = 30
  for _c = 0; _c < 10; _c = _c + 1 {
    let t0 = now_ns()
    for i = 0; i < iters; i = i + 1 {
      let (r, s, der) = sign_p256_vault_kernel_once(
        d_buf,
        order_be32,
        digest_bytes[i % digest_bytes.length()],
        k_limbs,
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
      let (r, s, der) = sign_p256_vault_kernel_once(
        d_buf,
        order_be32,
        digest_bytes[i % digest_bytes.length()],
        k_limbs,
      )
      acc = acc ^ r[0].to_int() ^ s[0].to_int() ^ der.length()
    }
    let dt_ns = now_ns() - t0
    samples_us.push(dt_ns.to_double() / 1000.0 / iters.to_double())
  }
  try {
    d_buf.wipe_free()
  } catch {
    _ => abort("p256_sign_ct kernel: d wipe_free failed")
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
fn main {
  let cli = @env.args()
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
  println(j6_dur + ",")
  println(j7_dur + ",")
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
