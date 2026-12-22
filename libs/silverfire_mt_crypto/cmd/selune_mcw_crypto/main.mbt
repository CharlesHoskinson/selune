///|
/// Dedicated verify-only native crypto + Cardano Conway worker executable
/// (`selune-mcw-crypto`, `W2-18`).
///
/// Strictly isolated outside Silverfire core (`libs/silverfire_mt` remains
/// 100% domain-free under `Q06-02`/`Q06-06`/`Q10-07`). Registers all 7 live
/// domain opcode handlers via `@mt_crypto.register_crypto_domain_ops()` and
/// asserts all 10 crypto public-table KATs via
/// `@mt_crypto.verify_crypto_public_tables_and_digest()` BEFORE emitting
/// `MSG_READY` and serving `@mt.WorkerIoSession::new()` over FD 3.

///|
fn parse_nonneg_int(s : String) -> Int? {
  if s.length() == 0 {
    return None
  }
  let mut acc = 0
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s[i].to_int()
    if ch < 48 || ch > 57 {
      return None
    }
    if acc > 214748364 {
      return None
    }
    acc = acc * 10 + (ch - 48)
  }
  Some(acc)
}

///|
fn send_error_best_effort(fd : Int, epoch : UInt64, msg : Bytes) -> Unit {
  match @mt.encode_frame(@mt.MSG_ERROR, epoch, 0U, 0, 0, msg) {
    Ok(frame) => {
      let _ = @mt.worker_write_all(fd, frame)
    }
    Err(_) => ()
  }
}

///|
fn must_hex(h : String) -> Bytes {
  match @mt.sfmt_hex_to_bytes(h) {
    Ok(b) => b
    Err(e) => abort("selune_mcw_crypto invalid hex vector: \{e}")
  }
}

///|
fn flip_first_byte(b : Bytes) -> Bytes {
  if b.length() == 0 {
    return b
  }
  let arr : FixedArray[Byte] = FixedArray::make(b.length(), b'\x00')
  arr.blit_from_bytes(0, b, 0, b.length())
  arr[0] = (arr[0].to_int() ^ 0x01).to_byte()
  arr.unsafe_reinterpret_as_bytes()
}

///|
fn build_smoke_batches() -> Array[(@mt.MtOpKind, Array[Bytes], Int)] {
  let ed_pub = must_hex(
    "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a",
  )
  let ed_sig = must_hex(
    "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b",
  )
  let k1_pub = must_hex(
    "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
  )
  let k1_dig = must_hex(
    "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
  )
  let k1_sig64 = must_hex(
    "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d65013a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  let k1_der = must_hex(
    "3044022058db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d650102203a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  let p256_pub = must_hex(
    "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
  )
  let p256_dig = must_hex(
    "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  )
  let p256_der = must_hex(
    "3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
  )
  let bip340_pub = must_hex(
    "f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9",
  )
  let bip340_msg = must_hex(
    "0000000000000000000000000000000000000000000000000000000000000000",
  )
  let bip340_sig = must_hex(
    "e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca821525f66a4a85ea8b71e482a74f382d2ce5ebeee8fdb2172f477df4900d310536c0",
  )
  let b340_ok = @mt.encode_verify_triple_item(
    bip340_pub, bip340_msg, bip340_sig,
  )
  let b340_bad = @mt.encode_verify_triple_item(
    bip340_pub,
    flip_first_byte(bip340_msg),
    bip340_sig,
  )
  [
    (@mt.MtOpKind::Sha256, [b"", b"abc"], -1),
    (
      @mt.MtOpKind::Ed25519Verify,
      [
        @mt.encode_verify_triple_item(ed_pub, b"", ed_sig),
        @mt.encode_verify_triple_item(ed_pub, b"", flip_first_byte(ed_sig)),
      ],
      1,
    ),
    (
      @mt.MtOpKind::EcdsaSecp256k1Cip49,
      [
        @mt.encode_verify_triple_item(k1_pub, k1_dig, k1_sig64),
        @mt.encode_verify_triple_item(k1_pub, flip_first_byte(k1_dig), k1_sig64),
      ],
      1,
    ),
    (
      @mt.MtOpKind::EcdsaSecp256k1Der,
      [
        @mt.encode_verify_triple_item(k1_pub, k1_dig, k1_der),
        @mt.encode_verify_triple_item(k1_pub, flip_first_byte(k1_dig), k1_der),
      ],
      1,
    ),
    (
      @mt.MtOpKind::EcdsaP256Der,
      [
        @mt.encode_verify_triple_item(p256_pub, p256_dig, p256_der),
        @mt.encode_verify_triple_item(
          p256_pub,
          flip_first_byte(p256_dig),
          p256_der,
        ),
      ],
      1,
    ),
    (@mt.MtOpKind::Bip340SchnorrVerify, [b340_ok, b340_bad], 1),
    (
      @mt.MtOpKind::Bip340SchnorrBatchProbabilistic,
      [b340_ok, b340_ok, b340_ok, b340_ok, b340_bad],
      4,
    ),
  ]
}

///|
fn run_self_check() -> Unit {
  match @mt_crypto.register_crypto_domain_ops() {
    Ok(_) => ()
    Err(e) => abort("selune_mcw_crypto register_crypto_domain_ops failed: \{e}")
  }
  if !@mt_crypto.crypto_domain_ops_registered() {
    abort("selune_mcw_crypto crypto_domain_ops_registered() returned false")
  }
  let crypto_dig = match @mt_crypto.verify_crypto_public_tables_and_digest() {
    Ok(d) => d
    Err(e) =>
      abort(
        "selune_mcw_crypto verify_crypto_public_tables_and_digest failed: \{e}",
      )
  }
  let core_dig = match @mt.verify_public_tables_and_digest() {
    Ok(d) => d
    Err(e) => abort("selune_mcw_crypto verify_public_tables_and_digest failed: \{e}")
  }
  let batches = build_smoke_batches()
  for i = 0; i < batches.length(); i = i + 1 {
    let (op, items, exp_first_err) = batches[i]
    let rec = match @mt.run_batch_serial(op, items) {
      Ok(r) => r
      Err(e) => abort("selune_mcw_crypto self-check batch failed: \{e}")
    }
    if rec.first_error_slot != exp_first_err {
      abort(
        "selune_mcw_crypto self-check first_error_slot mismatch: got \{rec.first_error_slot}, expected \{exp_first_err}",
      )
    }
    if rec.verdicts[0].code != @mt.VERDICT_OK {
      abort("selune_mcw_crypto self-check expected VERDICT_OK at slot 0")
    }
    if exp_first_err >= 0 &&
      rec.verdicts[exp_first_err].code != @mt.VERDICT_INVALID_SIG {
      abort(
        "selune_mcw_crypto self-check expected VERDICT_INVALID_SIG at slot \{exp_first_err}",
      )
    }
  }
  // Confirm ConwayUtxoPrecheck is registered (fails malformed frame with Conway status, NOT VERDICT_NOT_LINKED_YET).
  let (cw_code, _) = @mt.eval_op_item(
    @mt.MtOpKind::ConwayUtxoPrecheck,
    b"bad-conway",
  )
  if cw_code == @mt.VERDICT_OK || cw_code == @mt.VERDICT_NOT_LINKED_YET {
    abort(
      "selune_mcw_crypto self-check ConwayUtxoPrecheck unexpected code=\{cw_code}",
    )
  }
  println(
    "selune_mcw_crypto: self-check PASSED ops=8 crypto_table_digest=\{@mt.sfmt_bytes_to_hex(crypto_dig)} core_table_digest=\{@mt.sfmt_bytes_to_hex(core_dig)}",
  )
}

///|
fn run_pool_check(worker_bin : String) -> Unit {
  match @mt_crypto.register_crypto_domain_ops() {
    Ok(_) => ()
    Err(e) => abort("selune_mcw_crypto pool-check register failed: \{e}")
  }
  match @mt_crypto.verify_crypto_public_tables_and_digest() {
    Ok(_) => ()
    Err(e) => abort("selune_mcw_crypto pool-check crypto KAT failed: \{e}")
  }
  let pool = match
    @mt.MtPool::open(
      @mt.MtBatchConfig::default(
        workers=2,
        chunk_size=2,
        deadline_ms=30000,
        worker_bin~,
      ),
    ) {
    Ok(p) => p
    Err(e) => abort("selune_mcw_crypto pool-check MtPool::open failed: \{e}")
  }
  let batches = build_smoke_batches()
  for i = 0; i < batches.length(); i = i + 1 {
    let (op, items, exp_first_err) = batches[i]
    let par = match
      pool.run_batch(
        op,
        items,
        verify_ok_policy=@mt.WorkerOkVerifyPolicy::FullReverify,
      ) {
      Ok(r) => r
      Err(e) => {
        pool.close()
        abort("selune_mcw_crypto pool-check parallel batch failed: \{e}")
      }
    }
    let ser = match @mt.run_batch_serial(op, items) {
      Ok(r) => r
      Err(e) => {
        pool.close()
        abort("selune_mcw_crypto pool-check serial batch failed: \{e}")
      }
    }
    if par.route != @mt.MtExecutionRoute::IsolatedClone3 {
      pool.close()
      abort("selune_mcw_crypto pool-check expected IsolatedClone3 route")
    }
    if par.first_error_slot != exp_first_err ||
      par.canonical_digest != ser.canonical_digest ||
      par.verdicts != ser.verdicts {
      pool.close()
      abort("selune_mcw_crypto pool-check serial/parallel parity mismatch")
    }
  }
  pool.close()
  println(
    "selune_mcw_crypto: pool-check PASSED workers=2 route=isolated-clone3 ops=7 verify_ok_policy=FullReverify",
  )
}

///|
fn main {
  let args = @env.args()
  let mut sock_fd = 3
  let mut worker_id = 0
  let mut expected_ppid = 0
  let mut crypto_ready = false
  let mut self_check = false
  let mut pool_check_bin = ""
  let mut i = 1
  while i < args.length() {
    let flag = args[i]
    if flag == "--crypto-ready" {
      crypto_ready = true
      i = i + 1
    } else if flag == "--self-check" {
      self_check = true
      i = i + 1
    } else if flag == "--pool-check" && i + 1 < args.length() {
      pool_check_bin = args[i + 1]
      i = i + 2
    } else if flag == "--sfmt-fd" && i + 1 < args.length() {
      match parse_nonneg_int(args[i + 1]) {
        Some(v) => sock_fd = v
        None => return
      }
      i = i + 2
    } else if flag == "--worker-id" && i + 1 < args.length() {
      match parse_nonneg_int(args[i + 1]) {
        Some(v) => worker_id = v
        None => return
      }
      i = i + 2
    } else if flag == "--ppid" && i + 1 < args.length() {
      match parse_nonneg_int(args[i + 1]) {
        Some(v) => expected_ppid = v
        None => return
      }
      i = i + 2
    } else {
      i = i + 1
    }
  }

  if self_check {
    run_self_check()
    return
  }
  if pool_check_bin.length() > 0 {
    run_pool_check(pool_check_bin)
    return
  }

  if sock_fd != 3 || expected_ppid <= 0 {
    return
  }
  let pid = @mt.worker_bootstrap(expected_ppid)

  // Compute live SHA-256 of this running executable (/proc/self/exe), register
  // all 7 live crypto/Conway domain handlers, and assert all positive + negative
  // crypto & core public-table KATs fail-closed BEFORE emitting READY.
  let build_digest = match @mt.sfmt_self_exe_sha256() {
    Ok(d) => d
    Err(_) => {
      send_error_best_effort(sock_fd, 0UL, b"self_exe_sha256_failed")
      return
    }
  }
  match @mt_crypto.register_crypto_domain_ops() {
    Ok(_) => ()
    Err(_) => {
      send_error_best_effort(sock_fd, 0UL, b"crypto_domain_ops_register_failed")
      return
    }
  }
  let crypto_digest = match @mt_crypto.verify_crypto_public_tables_and_digest() {
    Ok(d) => d
    Err(_) => {
      send_error_best_effort(sock_fd, 0UL, b"crypto_public_table_kat_failed")
      return
    }
  }
  let core_digest = match @mt.verify_public_tables_and_digest() {
    Ok(d) => d
    Err(_) => {
      send_error_best_effort(sock_fd, 0UL, b"public_table_kat_failed")
      return
    }
  }
  // The C ABI pins the crypto KATs. The native pool pins the core KATs.
  // Both sets must pass before either handshake can succeed.
  let table_digest = if crypto_ready { crypto_digest } else { core_digest }
  let ready_payload = match
    @mt.encode_ready_payload(worker_id, pid, build_digest, table_digest) {
    Ok(p) => p
    Err(_) => return
  }
  let ready_frame = match
    @mt.encode_frame(@mt.MSG_READY, 0UL, 0U, 0, 0, ready_payload) {
    Ok(f) => f
    Err(_) => return
  }
  match @mt.worker_write_all(sock_fd, ready_frame) {
    Ok(_) => ()
    Err(_) => return
  }

  // Serve typed Host -> Worker channel messages with pre-allocated reusable buffers
  // and registered live crypto/Conway chunk evaluation until Shutdown or parent EOF.
  let session = @mt.WorkerIoSession::new()
  while true {
    match session.serve_once(sock_fd) {
      Ok(true) => ()
      Ok(false) => return
      Err((epoch, _err)) => {
        send_error_best_effort(sock_fd, epoch, b"invalid_host_to_worker_msg")
        return
      }
    }
  }
}
