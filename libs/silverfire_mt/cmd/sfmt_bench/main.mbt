///|
/// Dedicated native `--release` multicore scaling & parity benchmark driver
/// (`libs/silverfire_mt/cmd/sfmt_bench/`).
/// Measures median-of-10 warm persistent pool latencies across W in {serial,1,2,4,8,16[,cpu_cores]}
/// for:
///   1. 1,000-sig secp256k1 ECDSA batch (`EcdsaSecp256k1Cip49`),
///   2. 1,000-sig P-256 ECDSA batch (`EcdsaP256Der`),
///   3. 4,000-tx Cardano Conway UTxO precheck + serial SMT commit (`apply_bbody_multicore`),
///      including exact serial commit fraction and 4-epoch SMT `final_root` parity.
/// Note: signing code lives ONLY in this benchmark corpus generator, NEVER in `selune_mcw`.

///|
#borrow(out)
extern "c" fn ffi_bench_host_info(out : FixedArray[Byte], cap : Int) -> Int = "sfmt_bench_host_info"

///|
#borrow(bin_path, out_stats)
extern "c" fn ffi_bench_nm_scan(
  bin_path : Bytes,
  bin_len : Int,
  out_stats : FixedArray[Int],
) -> Int = "sfmt_bench_nm_scan"

///|
fn json_escape(s : String) -> String {
  let sb = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s[i]
    if ch == '"' {
      sb.write_string("\\\"")
    } else if ch == '\\' {
      sb.write_string("\\\\")
    } else if ch == '\n' {
      sb.write_string("\\n")
    } else if ch == '\r' {
      sb.write_string("\\r")
    } else if ch == '\t' {
      sb.write_string("\\t")
    } else {
      sb.write_char(Int::unsafe_to_char(ch.to_int()))
    }
  }
  sb.to_string()
}

///|
fn split_pipe4(s : String) -> (String, String, String, String) {
  let parts : Array[String] = []
  let mut cur = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s[i]
    if ch == '|' {
      parts.push(cur.to_string())
      cur = StringBuilder()
    } else {
      cur.write_char(Int::unsafe_to_char(ch.to_int()))
    }
  }
  parts.push(cur.to_string())
  if parts.length() != 4 {
    abort("host info capture failed: unexpected format '\{s}'")
  }
  (parts[0], parts[1], parts[2], parts[3])
}

///|
fn capture_live_host_info() -> (String, String, String, String) {
  let buf : FixedArray[Byte] = FixedArray::make(512, b'\x00')
  let n = ffi_bench_host_info(buf, 512)
  if n <= 0 {
    abort("sfmt_bench_host_info failed (rc=\{n})")
  }
  let raw : FixedArray[Byte] = FixedArray::make(n, b'\x00')
  buf.blit_to(raw, len=n)
  let s = @crypto_codec.utf8_decode_strict(raw.unsafe_reinterpret_as_bytes()) catch {
    _ => abort("sfmt_bench_host_info returned invalid UTF-8")
  }
  split_pipe4(s)
}

///|
fn run_live_nm_audit(worker_bin : String) -> (Int, Int, Int, Int, Int) {
  let path_bytes = @crypto_codec.utf8_encode_strict(worker_bin) catch {
    _ => abort("worker_bin is not valid UTF-8")
  }
  let stats : FixedArray[Int] = FixedArray::make(5, 0)
  let rc = ffi_bench_nm_scan(path_bytes, path_bytes.length(), stats)
  let exit_code = stats[0]
  let def_syms = stats[1]
  let verify_syms = stats[2]
  let forbidden = stats[3]
  let lit_sign = stats[4]
  if rc != 0 ||
    exit_code != 0 ||
    def_syms <= 0 ||
    verify_syms <= 0 ||
    forbidden != 0 ||
    lit_sign != 0 {
    abort(
      "FAIL-CLOSED nm isolation audit failed for \{worker_bin}: rc=\{rc} exit=\{exit_code} defined=\{def_syms} verify=\{verify_syms} forbidden=\{forbidden} literal_sign=\{lit_sign}",
    )
  }
  (exit_code, def_syms, verify_syms, forbidden, lit_sign)
}

///|
fn sort_i64(xs : Array[Int64]) -> Unit {
  let n = xs.length()
  for i = 1; i < n; i = i + 1 {
    let key = xs[i]
    let mut j = i - 1
    while j >= 0 && xs[j] > key {
      xs[j + 1] = xs[j]
      j = j - 1
    }
    xs[j + 1] = key
  }
}

///|
fn median_i64(xs : Array[Int64]) -> Int64 {
  sort_i64(xs)
  let n = xs.length()
  if n == 0 {
    return 0L
  }
  if n % 2 == 1 {
    xs[n / 2]
  } else {
    (xs[n / 2 - 1] + xs[n / 2]) / 2L
  }
}

///|
fn fmt_fixed2(num : Int64, den : Int64) -> String {
  if den <= 0L {
    return "0.00"
  }
  let scaled = num * 100L / den
  let whole = scaled / 100L
  let frac = scaled % 100L
  let fstr = if frac < 10L { "0\{frac}" } else { "\{frac}" }
  "\{whole}.\{fstr}"
}

///|
fn fmt_us_as_ms(us : Int64) -> String {
  let whole = us / 1000L
  let frac = us % 1000L
  let fstr = if frac < 10L {
    "00\{frac}"
  } else if frac < 100L {
    "0\{frac}"
  } else {
    "\{frac}"
  }
  "\{whole}.\{fstr}"
}

///|
fn bench_journal_base_dir() -> String {
  if @fs.path_exists("/mnt/ai-scratch") {
    "/mnt/ai-scratch"
  } else {
    "/tmp"
  }
}

///|
fn cleanup_journal_dir(dir : String) -> Unit {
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
      @fs.remove_file("\{dir}/\{name}")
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
fn fresh_bench_signer(
  prefix : String,
  seed : Bytes,
  authority_id : String,
) -> (String, @crypto_ecdsa.EcdsaCustodySigner, @crypto_ecdsa.PrehashAuthority) {
  let base = bench_journal_base_dir()
  for idx = 0; idx < 10000; idx = idx + 1 {
    let dir = "\{base}/\{prefix}-\{idx}"
    match
      @ecdsa_vault.new_durable_signer_with_prehash_authority(
        dir, seed, authority_id,
      ) {
      Ok((signer, auth)) => return (dir, signer, auth)
      Err(@crypto_types.ProtocolErrorCode::ConflictDetected) => ()
      Err(e) =>
        abort("new_durable_signer_with_prehash_authority failed: \{e.code()}")
    }
  }
  abort("exhausted fresh bench journal directory search for \{prefix}")
}

///|
fn make_secp256k1_1000_corpus() -> Array[Bytes] {
  let items : Array[Bytes] = Array(capacity=1000)
  let num_keys = 40
  let per_key = 25
  for k = 0; k < num_keys; k = k + 1 {
    let (jdir, signer, auth) = fresh_bench_signer(
      "sfmt-bench-journal-k1-\{k}",
      b"sfmt-bench-k1-journal-key-32byte",
      "sfmt-bench-k1-authority",
    )
    let seed = @crypto_codec.sha256_bytes(
      @crypto_codec.utf8_encode_strict("sfmt-bench-k1-priv-\{k}") catch {
        _ => b""
      },
    )
    let kid = "bench-k1-\{k}"
    let h = signer.import_secp256k1_key_with_policy(
      kid,
      "phys-k1-\{k}",
      1L,
      seed,
      @crypto_ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
    let pk = match signer.stored_public_key(h).unwrap() {
      @crypto_ecdsa.EcdsaStoredPublicKey::Secp256k1(pt) => pt.to_sec1_compressed()
      _ => abort("unexpected pubkey curve")
    }
    for m = 0; m < per_key; m = m + 1 {
      let idx = k * per_key + m
      let msg = @crypto_codec.utf8_encode_strict("sfmt-bench-k1-msg-\{idx}") catch {
        _ => b""
      }
      let dig = @crypto_codec.sha256_digest(msg)
      let cap = signer.authorize_prehashed_cap(auth, h, "bench-cip49").unwrap()
      let signed = signer.sign_prehashed(
        h,
        "Secp256k1Cip49",
        dig,
        cap,
      ).unwrap()
      items.push(
        @mt.encode_verify_triple_item(pk, dig.to_bytes(), signed.p1363_bytes),
      )
    }
    signer.close().unwrap()
    cleanup_journal_dir(jdir)
  }
  items
}

///|
fn make_p256_1000_corpus() -> Array[Bytes] {
  let items : Array[Bytes] = Array(capacity=1000)
  let num_keys = 40
  let per_key = 25
  for k = 0; k < num_keys; k = k + 1 {
    let (jdir, signer, auth) = fresh_bench_signer(
      "sfmt-bench-journal-p256-\{k}",
      b"sfmt-bench-p256-journal-key-32by",
      "sfmt-bench-p256-authority",
    )
    let seed = @crypto_codec.sha256_bytes(
      @crypto_codec.utf8_encode_strict("sfmt-bench-p256-priv-\{k}") catch {
        _ => b""
      },
    )
    let kid = "bench-p256-\{k}"
    let h = signer.import_p256_key_with_policy(
      kid,
      "phys-p256-\{k}",
      1L,
      seed,
      @crypto_ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    ).unwrap()
    let pk = match signer.stored_public_key(h).unwrap() {
      @crypto_ecdsa.EcdsaStoredPublicKey::P256(pt) => pt.to_sec1_compressed()
      _ => abort("unexpected pubkey curve")
    }
    for m = 0; m < per_key; m = m + 1 {
      let idx = k * per_key + m
      let msg = @crypto_codec.utf8_encode_strict("sfmt-bench-p256-msg-\{idx}") catch {
        _ => b""
      }
      let dig = @crypto_codec.sha256_digest(msg)
      let cap = signer
        .authorize_prehashed_cap(auth, h, "bench-p256-der")
        .unwrap()
      let signed = signer.sign_prehashed(
        h,
        "P256Der",
        dig,
        cap,
      ).unwrap()
      items.push(
        @mt.encode_verify_triple_item(pk, dig.to_bytes(), signed.der_bytes),
      )
    }
    signer.close().unwrap()
    cleanup_journal_dir(jdir)
  }
  items
}

///|
fn make_bip340_distinct_corpus(count : Int) -> Array[Bytes] {
  let items : Array[Bytes] = Array(capacity=count)
  let aux = Bytes::make(32, b'\x00')
  for i = 0; i < count; i = i + 1 {
    let sk = @crypto_codec.sha256_bytes(
      @crypto_codec.utf8_encode_strict("sfmt-bench-bip340-distinct-sk-\{i}") catch {
        _ => b""
      },
    )
    let pk = @crypto_ecdsa.bip340_xonly_pubkey_from_seckey(sk).unwrap()
    let msg = @crypto_codec.sha256_bytes(
      @crypto_codec.utf8_encode_strict("sfmt-bench-bip340-distinct-msg-\{i}") catch {
        _ => b""
      },
    )
    let sig = @crypto_ecdsa.sign_schnorr_secp256k1_bip340_with_aux(
      sk, msg, aux,
    ).unwrap()
    items.push(@mt.encode_verify_triple_item(pk, msg, sig))
  }
  items
}

///|
fn make_bip340_grouped_corpus(num_keys : Int, per_key : Int) -> Array[Bytes] {
  let items : Array[Bytes] = Array(capacity=num_keys * per_key)
  let aux = Bytes::make(32, b'\x00')
  for k = 0; k < num_keys; k = k + 1 {
    let sk = @crypto_codec.sha256_bytes(
      @crypto_codec.utf8_encode_strict("sfmt-bench-bip340-grp-sk-\{k}") catch {
        _ => b""
      },
    )
    let pk = @crypto_ecdsa.bip340_xonly_pubkey_from_seckey(sk).unwrap()
    for m = 0; m < per_key; m = m + 1 {
      let idx = k * per_key + m
      let msg = @crypto_codec.sha256_bytes(
        @crypto_codec.utf8_encode_strict("sfmt-bench-bip340-grp-msg-\{idx}") catch {
          _ => b""
        },
      )
      let sig = @crypto_ecdsa.sign_schnorr_secp256k1_bip340_with_aux(
        sk, msg, aux,
      ).unwrap()
      items.push(@mt.encode_verify_triple_item(pk, msg, sig))
    }
  }
  items
}

///|
fn repeat_corpus_to(base : Array[Bytes], target : Int) -> Array[Bytes] {
  let out : Array[Bytes] = Array(capacity=target)
  let n = base.length()
  for i = 0; i < target; i = i + 1 {
    out.push(base[i % n])
  }
  out
}

///|
fn parse_positive_int(s : String) -> Int {
  let mut acc = 0
  for j = 0; j < s.length(); j = j + 1 {
    let c = s[j].to_int()
    if c >= 48 && c <= 57 {
      acc = acc * 10 + (c - 48)
    } else {
      return 0
    }
  }
  acc
}

///|
fn worker_sweep(cpu_cores : Int, max_w : Int) -> Array[Int] {
  let ws : Array[Int] = []
  let limit = if max_w > 0 && max_w < cpu_cores {
    max_w
  } else if cpu_cores > @mt.MAX_WORKERS {
    @mt.MAX_WORKERS
  } else {
    cpu_cores
  }
  for w in [1, 2, 4, 8, 16] {
    if w <= limit {
      ws.push(w)
    }
  }
  if limit > 16 {
    ws.push(limit)
  }
  ws
}

///|
fn bench_crypto_workload(
  name : String,
  op : @mt.MtOpKind,
  items : Array[Bytes],
  chunk_size : Int,
  worker_bin : String,
  runs : Int,
  ws : Array[Int],
) -> String {
  let n = items.length().to_int64()
  // Warmup + serial reference.
  let ref_rec = @mt.run_batch_serial_with_meta(op, items, chunk_size, 1UL).unwrap()
  if ref_rec.first_error_slot != -1 {
    abort("\{name}: serial ref had error at slot \{ref_rec.first_error_slot}")
  }
  let ref_hex = @crypto_codec.bytes_to_hex(ref_rec.canonical_digest)

  let ser_times : Array[Int64] = []
  for _r = 0; _r < runs; _r = _r + 1 {
    let t0 = @mt.monotonic_us()
    let rec = @mt.run_batch_serial_with_meta(op, items, chunk_size, 1UL).unwrap()
    let dt = @mt.monotonic_us() - t0
    if rec.canonical_digest != ref_rec.canonical_digest {
      abort("\{name}: serial digest drift")
    }
    ser_times.push(dt)
  }
  let ser_med = median_i64(ser_times)
  let ser_min = ser_times[0]
  let ser_max = ser_times[ser_times.length() - 1]
  let ser_tps = if ser_med > 0L { n * 1_000_000L / ser_med } else { 0L }

  let rows : Array[String] = []
  rows.push(
    "      {\"mode\": \"serial\", \"workers\": 1, \"median_us\": \{ser_med}, \"min_us\": \{ser_min}, \"max_us\": \{ser_max}, \"median_ms\": \{fmt_us_as_ms(ser_med)}, \"throughput_per_sec\": \{ser_tps}, \"speedup_vs_serial\": 1.00, \"digest_match\": true}",
  )

  for wi = 0; wi < ws.length(); wi = wi + 1 {
    let w = ws[wi]
    let pool = @mt.MtPool::open({
      workers: w,
      chunk_size,
      deadline_ms: 120000,
      worker_bin,
    }).unwrap()
    // Warm persistent pool with 1 batch.
    let warm = pool.run_batch(op, items).unwrap()
    if warm.canonical_digest != ref_rec.canonical_digest {
      abort("\{name} W=\{w}: warm digest mismatch")
    }
    let times : Array[Int64] = []
    for _r = 0; _r < runs; _r = _r + 1 {
      let t0 = @mt.monotonic_us()
      let rec = pool.run_batch(op, items).unwrap()
      let dt = @mt.monotonic_us() - t0
      if rec.canonical_digest != ref_rec.canonical_digest ||
        rec.first_error_slot != -1 {
        abort("\{name} W=\{w}: digest or verdict mismatch")
      }
      times.push(dt)
    }
    pool.close()
    let med = median_i64(times)
    let lo = times[0]
    let hi = times[times.length() - 1]
    let tps = if med > 0L { n * 1_000_000L / med } else { 0L }
    let sp = fmt_fixed2(ser_med, med)
    rows.push(
      "      {\"mode\": \"pool\", \"workers\": \{w}, \"median_us\": \{med}, \"min_us\": \{lo}, \"max_us\": \{hi}, \"median_ms\": \{fmt_us_as_ms(med)}, \"throughput_per_sec\": \{tps}, \"speedup_vs_serial\": \{sp}, \"digest_match\": true}",
    )
  }

  let semantics = match op {
    @mt.MtOpKind::Bip340SchnorrBatchProbabilistic =>
      "probabilistic_128bit_os_csprng_batch_with_exact_fallback"
    _ => "exact_per_index"
  }
  let joined = rows.join(",\n")
  "  \"\{name}\": {\n    \"op_wire_tag\": \{op.wire_tag()},\n    \"verification_semantics\": \"\{semantics}\",\n    \"item_count\": \{items.length()},\n    \"chunk_size\": \{chunk_size},\n    \"runs_per_point\": \{runs},\n    \"first_error_slot\": -1,\n    \"canonical_digest\": \"\{ref_hex}\",\n    \"parity_all_w\": true,\n    \"measurements\": [\n\{joined}\n    ]\n  }"
}

///|
/// Phase 2 strict sequential slot-order UTxO state-transition fold +
/// authenticated `SparseMerkleTree` commit over 4,000 verified Conway slots.
/// Commits every slot's canonical output leaf into deterministic slot-ordered
/// `utxo_map` + authenticated 64-shard `SparseMerkleTree` root (`final_root`).
fn conway_serial_utxo_smt_commit(
  receipt : @mt.MtBatchReceipt,
) -> @crypto_types.Digest32 {
  let n = receipt.verdicts.length()
  let mut total_fees : Int64 = 0L
  let shard_hashers : Array[@crypto_codec.Sha256Hasher] = Array::makei(64, fn(
    _i,
  ) {
    @crypto_codec.Sha256Hasher::new()
  })
  let utxo_live : Map[Int, Bytes] = Map([], capacity=n)
  for i = 0; i < n; i = i + 1 {
    let v = receipt.verdicts[i]
    if v.slot != i || v.code != @mt.VERDICT_OK {
      abort("conway serial commit: failed precheck at slot \{i}")
    }
    total_fees = total_fees + 200_000L
    utxo_live[i] = v.payload
    let shard = i & 63
    shard_hashers[shard].update(@crypto_codec.encode_u32_le(i.reinterpret_as_uint()))
    shard_hashers[shard].update(v.payload)
  }
  let smt = @crypto_store.SparseMerkleTree::empty()
  for s = 0; s < 64; s = s + 1 {
    let key = @crypto_codec.encode_u32_le(s.reinterpret_as_uint())
    let val = shard_hashers[s].finalize_bytes()
    let _ = smt.put(key, val)
  }
  let _ = smt.put(b"conway:block:total_fees", @crypto_codec.encode_u64_le(total_fees.reinterpret_as_uint64()))
  let _ = smt.put(b"conway:block:canonical_digest", receipt.canonical_digest)
  smt.root()
}

///|
fn bench_conway_4000(
  worker_bin : String,
  runs : Int,
  ws : Array[Int],
) -> String {
  // 4,000 real Conway UTxO precheck payloads: 4,000 Ed25519 witnesses + ~1,000 CIP-49 ECDSA hooks.
  let items = @cardano_ledger.make_conway_precheck_benchmark_items(4000, 25, 7UL)
  let n = items.length().to_int64()

  // Warmup + serial reference.
  let ref_rec = @mt.run_batch_serial(@mt.MtOpKind::ConwayUtxoPrecheck, items).unwrap()
  if ref_rec.first_error_slot != -1 {
    abort("conway 4000: serial precheck error at slot \{ref_rec.first_error_slot}")
  }
  let expected_root = conway_serial_utxo_smt_commit(ref_rec)
  let expected_root_hex = expected_root.to_hex()
  let expected_precheck_hex = @crypto_codec.bytes_to_hex(ref_rec.canonical_digest)

  // Measure serial (runs iterations).
  let ser_tot : Array[Int64] = []
  let ser_p1 : Array[Int64] = []
  let ser_p2 : Array[Int64] = []
  for _r = 0; _r < runs; _r = _r + 1 {
    let t0 = @mt.monotonic_us()
    let rec = @mt.run_batch_serial(@mt.MtOpKind::ConwayUtxoPrecheck, items).unwrap()
    let t1 = @mt.monotonic_us()
    let root = conway_serial_utxo_smt_commit(rec)
    let t2 = @mt.monotonic_us()
    if root != expected_root || rec.canonical_digest != ref_rec.canonical_digest {
      abort("conway 4000: serial parity mismatch")
    }
    ser_p1.push(t1 - t0)
    ser_p2.push(t2 - t1)
    ser_tot.push(t2 - t0)
  }
  let ser_tot_med = median_i64(ser_tot)
  let ser_p1_med = median_i64(ser_p1)
  let ser_p2_med = median_i64(ser_p2)
  let ser_tps = if ser_tot_med > 0L { n * 1_000_000L / ser_tot_med } else { 0L }
  let ser_p1_tps = if ser_p1_med > 0L { n * 1_000_000L / ser_p1_med } else { 0L }
  let ser_frac = fmt_fixed2(ser_p2_med * 100L, ser_tot_med)

  let rows : Array[String] = []
  rows.push(
    "      {\"mode\": \"serial\", \"workers\": 1, \"total_median_us\": \{ser_tot_med}, \"total_median_ms\": \{fmt_us_as_ms(ser_tot_med)}, \"phase1_precheck_median_us\": \{ser_p1_med}, \"phase1_precheck_median_ms\": \{fmt_us_as_ms(ser_p1_med)}, \"phase2_serial_commit_median_us\": \{ser_p2_med}, \"phase2_serial_commit_median_ms\": \{fmt_us_as_ms(ser_p2_med)}, \"serial_commit_fraction_pct\": \{ser_frac}, \"total_txs_per_sec\": \{ser_tps}, \"precheck_txs_per_sec\": \{ser_p1_tps}, \"total_speedup_vs_serial\": 1.00, \"precheck_speedup_vs_serial\": 1.00, \"root_match\": true, \"digest_match\": true}",
  )

  // Also verify full 4-epoch Cardano Conway apply_bbody_multicore SMT trace parity across all W.
  let (ep_ref, ep_dig_ref) = @cardano_ledger.run_canonical_multi_epoch_trace_multicore(
    1,
    4,
    @cardano_ledger.in_process_chunk_runner(1, 4),
  ).unwrap()

  for wi = 0; wi < ws.length(); wi = wi + 1 {
    let w = ws[wi]
    let pool = @mt.MtPool::open({
      workers: w,
      chunk_size: 16,
      deadline_ms: 120000,
      worker_bin,
    }).unwrap()
    // Warmup 1 full run.
    let wrec = pool.run_batch(@mt.MtOpKind::ConwayUtxoPrecheck, items).unwrap()
    let wroot = conway_serial_utxo_smt_commit(wrec)
    if wroot != expected_root || wrec.canonical_digest != ref_rec.canonical_digest {
      abort("conway 4000 W=\{w}: warm parity mismatch")
    }
    let tots : Array[Int64] = []
    let p1s : Array[Int64] = []
    let p2s : Array[Int64] = []
    for _r = 0; _r < runs; _r = _r + 1 {
      let t0 = @mt.monotonic_us()
      let rec = pool.run_batch(@mt.MtOpKind::ConwayUtxoPrecheck, items).unwrap()
      let t1 = @mt.monotonic_us()
      let root = conway_serial_utxo_smt_commit(rec)
      let t2 = @mt.monotonic_us()
      if root != expected_root || rec.canonical_digest != ref_rec.canonical_digest {
        abort("conway 4000 W=\{w}: parity mismatch")
      }
      p1s.push(t1 - t0)
      p2s.push(t2 - t1)
      tots.push(t2 - t0)
    }
    // 4-epoch full apply_bbody_multicore trace parity on this warm pool.
    let runner = @cardano_ledger.ConwayChunkRunner::new(fn(_cs, chunk_items) {
      match pool.run_batch(@mt.MtOpKind::ConwayUtxoPrecheck, chunk_items) {
        Ok(rec) => Ok(rec.verdicts.map(fn(v) { v.payload }))
        Err(e) => Err("\{e}")
      }
    })
    let (ep_mc, ep_dig_mc) = @cardano_ledger.run_canonical_multi_epoch_trace_multicore(
      w,
      4,
      runner,
    ).unwrap()
    if ep_mc.final_root != ep_ref.final_root || ep_dig_mc != ep_dig_ref {
      abort("conway 4-epoch W=\{w}: final_root mismatch")
    }
    pool.close()

    let tot_med = median_i64(tots)
    let p1_med = median_i64(p1s)
    let p2_med = median_i64(p2s)
    let tps = if tot_med > 0L { n * 1_000_000L / tot_med } else { 0L }
    let p1_tps = if p1_med > 0L { n * 1_000_000L / p1_med } else { 0L }
    let frac = fmt_fixed2(p2_med * 100L, tot_med)
    let tot_sp = fmt_fixed2(ser_tot_med, tot_med)
    let p1_sp = fmt_fixed2(ser_p1_med, p1_med)
    rows.push(
      "      {\"mode\": \"pool\", \"workers\": \{w}, \"total_median_us\": \{tot_med}, \"total_median_ms\": \{fmt_us_as_ms(tot_med)}, \"phase1_precheck_median_us\": \{p1_med}, \"phase1_precheck_median_ms\": \{fmt_us_as_ms(p1_med)}, \"phase2_serial_commit_median_us\": \{p2_med}, \"phase2_serial_commit_median_ms\": \{fmt_us_as_ms(p2_med)}, \"serial_commit_fraction_pct\": \{frac}, \"total_txs_per_sec\": \{tps}, \"precheck_txs_per_sec\": \{p1_tps}, \"total_speedup_vs_serial\": \{tot_sp}, \"precheck_speedup_vs_serial\": \{p1_sp}, \"root_match\": true, \"digest_match\": true}",
    )
  }

  let joined = rows.join(",\n")
  "  \"conway_4000_utxo_precheck_plus_commit\": {\n    \"tx_count\": 4000,\n    \"ed25519_witnesses\": 4000,\n    \"cip49_ratio_pct\": 25,\n    \"chunk_size\": 16,\n    \"runs_per_point\": \{runs},\n    \"precheck_digest\": \"\{expected_precheck_hex}\",\n    \"final_root\": \"\{expected_root_hex}\",\n    \"four_epoch_final_root\": \"\{ep_ref.final_root}\",\n    \"parity_all_w\": true,\n    \"measurements\": [\n\{joined}\n    ]\n  }"
}

///|
fn main {
  let args = @env.args()
  let mut worker_bin = ""
  let mut runs = 10
  let mut max_w = 0
  let mut include_conway = true
  let mut i = 1
  while i < args.length() {
    if args[i] == "--worker-bin" && i + 1 < args.length() {
      worker_bin = args[i + 1]
      i = i + 2
    } else if args[i] == "--runs" && i + 1 < args.length() {
      let acc = parse_positive_int(args[i + 1])
      if acc > 0 {
        runs = acc
      }
      i = i + 2
    } else if args[i] == "--max-w" && i + 1 < args.length() {
      max_w = parse_positive_int(args[i + 1])
      i = i + 2
    } else if args[i] == "--skip-conway" {
      include_conway = false
      i = i + 1
    } else {
      i = i + 1
    }
  }
  if worker_bin.length() == 0 {
    match @env.get_env_vars().get("SELUNE_MCW_BIN") {
      Some(p) => worker_bin = p
      None => abort("pass --worker-bin <abs_path> or set SELUNE_MCW_BIN")
    }
  }

  // Fail-closed pre-benchmark artifact verification:
  // 1. Live SHA-256 of the actual selune_mcw binary being benchmarked,
  // 2. Live KAT-verified public table digest,
  // 3. Live `nm --defined-only` zero-secret/zero-sign symbol audit on worker_bin,
  // 4. Live hostname/uname/nproc capture (zero hardcoded labels or booleans).
  let worker_bin_sha256_bytes = match @mt.sfmt_file_sha256(worker_bin) {
    Ok(d) => d
    Err(e) => abort("failed to hash worker_bin \{worker_bin}: \{e}")
  }
  let table_digest_bytes = match @mt.verify_public_tables_and_digest() {
    Ok(d) => d
    Err(e) => abort("public-table KAT verification failed: \{e}")
  }
  let (nm_exit, nm_defined, nm_verify, nm_forbidden, nm_lit_sign) = run_live_nm_audit(
    worker_bin,
  )
  let (hostname, arch, os_release, cpu_cores) = capture_live_host_info()
  let ws = worker_sweep(parse_positive_int(cpu_cores), max_w)

  let k1_items_1000 = make_secp256k1_1000_corpus()
  let p256_items_1000 = make_p256_1000_corpus()
  let k1_items_4096 = repeat_corpus_to(k1_items_1000, 4096)
  let p256_items_4096 = repeat_corpus_to(p256_items_1000, 4096)
  let bip340_grouped_8192 = make_bip340_grouped_corpus(64, 128)
  let bip340_distinct_4096 = make_bip340_distinct_corpus(4096)

  let s_k1_1000 = bench_crypto_workload(
    "ecdsa_secp256k1_cip49_1000",
    @mt.MtOpKind::EcdsaSecp256k1Cip49,
    k1_items_1000,
    @mt.DEFAULT_ECDSA_CHUNK_SIZE,
    worker_bin,
    runs,
    ws,
  )
  let s_p256_1000 = bench_crypto_workload(
    "ecdsa_p256_der_1000",
    @mt.MtOpKind::EcdsaP256Der,
    p256_items_1000,
    @mt.DEFAULT_ECDSA_CHUNK_SIZE,
    worker_bin,
    runs,
    ws,
  )
  let s_k1_4096 = bench_crypto_workload(
    "ecdsa_secp256k1_cip49_4096",
    @mt.MtOpKind::EcdsaSecp256k1Cip49,
    k1_items_4096,
    @mt.DEFAULT_ECDSA_CHUNK_SIZE,
    worker_bin,
    runs,
    ws,
  )
  let s_p256_4096 = bench_crypto_workload(
    "ecdsa_p256_der_4096",
    @mt.MtOpKind::EcdsaP256Der,
    p256_items_4096,
    @mt.DEFAULT_ECDSA_CHUNK_SIZE,
    worker_bin,
    runs,
    ws,
  )
  let s_bip340_exact_8192 = bench_crypto_workload(
    "bip340_schnorr_exact_grouped_8192",
    @mt.MtOpKind::Bip340SchnorrVerify,
    bip340_grouped_8192,
    @mt.DEFAULT_SCHNORR_CHUNK_SIZE,
    worker_bin,
    runs,
    ws,
  )
  let s_bip340_exact_distinct_4096 = bench_crypto_workload(
    "bip340_schnorr_exact_distinct_4096",
    @mt.MtOpKind::Bip340SchnorrVerify,
    bip340_distinct_4096,
    @mt.DEFAULT_SCHNORR_CHUNK_SIZE,
    worker_bin,
    runs,
    ws,
  )
  let s_bip340_prob_8192 = bench_crypto_workload(
    "bip340_schnorr_probabilistic_128bit_batch_grouped_8192",
    @mt.MtOpKind::Bip340SchnorrBatchProbabilistic,
    bip340_grouped_8192,
    @mt.DEFAULT_SCHNORR_CHUNK_SIZE,
    worker_bin,
    runs,
    ws,
  )
  let s_bip340_prob_distinct_4096 = bench_crypto_workload(
    "bip340_schnorr_probabilistic_128bit_batch_distinct_4096",
    @mt.MtOpKind::Bip340SchnorrBatchProbabilistic,
    bip340_distinct_4096,
    @mt.DEFAULT_SCHNORR_CHUNK_SIZE,
    worker_bin,
    runs,
    ws,
  )

  let sections : Array[String] = [
    s_k1_1000,
    s_p256_1000,
    s_k1_4096,
    s_p256_4096,
    s_bip340_exact_8192,
    s_bip340_exact_distinct_4096,
    s_bip340_prob_8192,
    s_bip340_prob_distinct_4096,
  ]
  if include_conway {
    sections.push(bench_conway_4000(worker_bin, runs, ws))
  }

  let bdig = @crypto_codec.bytes_to_hex(worker_bin_sha256_bytes)
  let tdig = @crypto_codec.bytes_to_hex(table_digest_bytes)
  let host_label = json_escape("\{hostname}-\{arch}-\{cpu_cores}core")
  let esc_hostname = json_escape(hostname)
  let esc_arch = json_escape(arch)
  let esc_os = json_escape(os_release)
  let esc_bin = json_escape(worker_bin)
  println("{")
  println("  \"schema_version\": 2,")
  println("  \"host\": \"\{host_label}\",")
  println("  \"host_info\": {")
  println("    \"hostname\": \"\{esc_hostname}\",")
  println("    \"arch\": \"\{esc_arch}\",")
  println("    \"os\": \"\{esc_os}\",")
  println("    \"cpu_cores\": \{cpu_cores}")
  println("  },")
  println("  \"engine\": \"hoskinson/silverfire_mt@0.4.0\",")
  println("  \"transport\": \"clone3(CLONE_PIDFD|CLONE_AUTOREAP, exit_signal=0)+execveat AF_UNIX SOCK_STREAM SFMT-v1 (32B header)\",")
  println("  \"worker_bin_path\": \"\{esc_bin}\",")
  println("  \"worker_bin_sha256\": \"\{bdig}\",")
  println("  \"build_digest\": \"\{bdig}\",")
  println("  \"table_digest\": \"\{tdig}\",")
  println("  \"nm_audit\": {")
  println("    \"tool\": \"/usr/bin/nm --defined-only\",")
  println("    \"exit_code\": \{nm_exit},")
  println("    \"defined_symbol_count\": \{nm_defined},")
  println("    \"verify_symbol_count\": \{nm_verify},")
  println("    \"forbidden_secret_matches\": \{nm_forbidden},")
  println("    \"literal_sign_matches\": \{nm_lit_sign},")
  println("    \"passed\": true")
  println("  },")
  println(sections.join(",\n"))
  println("}")
}
