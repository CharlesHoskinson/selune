///|
/// Built-in pure-MoonBit verification worker kernel (`Sha256` via `libs/crypto_codec`,
/// plus verify-only `EcdsaSecp256k1Cip49`, `EcdsaSecp256k1Der`, and `EcdsaP256Der` via
/// `libs/crypto_ecdsa`) + pluggable item verifier hooks (`execute_chunk_with`,
/// `run_batch_serial_with`) + deterministic fail-closed READY handshake digest generators.
///
/// SECURITY BOUNDARY: Web/Node `mt_web` workers are STRICTLY VERIFY-ONLY — zero
/// signing keys, custody arenas, or secret handles are ever linked or exposed.
/// Host pools bind READY handshakes against both the loaded Wasm/JS artifact digest
/// and optional operator-configured `expectedBuildDigest` / `expectedTableDigest`.

///|
pub const KERNEL_BUILD_TAG : String = "hoskinson/silverfire_mt_web@0.3.0/sfmt-v1"

///|
pub const KERNEL_TABLE_TAG : String = "sfmt-v1/sha256+ecdsa-pure-mbt/tables-warmed-v2"

///|
pub const VERDICT_OK : Int = 0

///|
pub const VERDICT_INVALID_SIG : Int = 1

///|
pub const VERDICT_MALFORMED_CRYPTO : Int = 2

///|
pub const VERDICT_NOT_LINKED_YET : Int = 250

///|
pub const VERDICT_INVALID_ITEM : Int = 251

///|
let cached_table_digest : Ref[Bytes?] = { val: None }

///|
fn hex_lit(h : String) -> Bytes {
  @codec.hex_to_bytes(h) catch {
    _ => b""
  }
}

///|
fn flip_first_byte(src : Bytes) -> Bytes {
  if src.length() == 0 {
    return src
  }
  let out = FixedArray::make(src.length(), b'\x00')
  for i = 0; i < src.length(); i = i + 1 {
    out[i] = src[i]
  }
  out[0] = (out[0].to_int() ^ 0x01).to_byte()
  Bytes::from_array(out)
}

///|
/// 32-byte SHA-256 kernel release compatibility tag digest. Host and worker pools
/// combine this compatibility tag with the live SHA-256 of the loaded Wasm/JS
/// kernel bytes and any configured verifier module closure (e.g.
/// `ecdsa_worker_verifier.mjs` and its imported runtime) to form the READY
/// `build_digest` and `artifact_digest` enforced fail-closed against operator pins.
pub fn kernel_build_digest() -> Bytes {
  @codec.sha256_bytes(b"hoskinson/silverfire_mt_web@0.3.0/sfmt-v1")
}

///|
/// Warm public SHA-256 + `secp256k1` + `P-256` verification tables ONCE per worker
/// instance, asserting BOTH positive and negative pinned known-answer tests
/// (failing closed with `HandshakeMismatch` on any KAT failure).
pub fn verify_kernel_tables_and_digest() -> Result[Bytes, MtBatchError] {
  match cached_table_digest.val {
    Some(d) => return Ok(d)
    None => ()
  }
  // FIPS 180-4 SHA-256("abc") positive KAT.
  let sha_abc_expected = hex_lit(
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  if @codec.sha256_bytes(b"abc") != sha_abc_expected {
    return Err(
      HandshakeMismatch("kernel table self-check failed: sha256 positive KAT"),
    )
  }
  let k1_pub = hex_lit(
    "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
  )
  let k1_dig = hex_lit(
    "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
  )
  let k1_sig64 = hex_lit(
    "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d65013a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  let k1_der = hex_lit(
    "3044022058db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d650102203a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  let p256_pub = hex_lit(
    "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
  )
  let p256_dig = hex_lit(
    "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  )
  let p256_der = hex_lit(
    "3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
  )
  // Positive KATs: every verifier MUST accept its valid vector.
  match @ecdsa.verify_secp256k1_cip49(k1_pub, k1_dig, k1_sig64) {
    Valid => ()
    _ =>
      return Err(
        HandshakeMismatch(
          "kernel table self-check failed: secp256k1_cip49 positive KAT",
        ),
      )
  }
  match @ecdsa.verify_secp256k1_bitcoin_der(k1_pub, k1_dig, k1_der).outcome {
    Valid => ()
    _ =>
      return Err(
        HandshakeMismatch(
          "kernel table self-check failed: secp256k1_bitcoin_der positive KAT",
        ),
      )
  }
  match @ecdsa.verify_p256_der(p256_pub, p256_dig, p256_der).outcome {
    Valid => ()
    _ =>
      return Err(
        HandshakeMismatch(
          "kernel table self-check failed: p256_der positive KAT",
        ),
      )
  }
  // Negative KATs: every verifier MUST reject a 1-bit-flipped digest.
  let k1_bad_dig = flip_first_byte(k1_dig)
  let p256_bad_dig = flip_first_byte(p256_dig)
  match @ecdsa.verify_secp256k1_cip49(k1_pub, k1_bad_dig, k1_sig64) {
    InvalidSignature(_) => ()
    _ =>
      return Err(
        HandshakeMismatch(
          "kernel table self-check failed: secp256k1_cip49 negative KAT",
        ),
      )
  }
  match
    @ecdsa.verify_secp256k1_bitcoin_der(k1_pub, k1_bad_dig, k1_der).outcome {
    InvalidSignature => ()
    _ =>
      return Err(
        HandshakeMismatch(
          "kernel table self-check failed: secp256k1_bitcoin_der negative KAT",
        ),
      )
  }
  match @ecdsa.verify_p256_der(p256_pub, p256_bad_dig, p256_der).outcome {
    InvalidSignature => ()
    _ =>
      return Err(
        HandshakeMismatch(
          "kernel table self-check failed: p256_der negative KAT",
        ),
      )
  }
  let h = @codec.Sha256Hasher::new()
  h.update(b"sfmt-v1/sha256+ecdsa-pure-mbt/tables-warmed-v2:")
  h.update(k1_pub)
  h.update(p256_pub)
  h.update(b"\x01\x01\x01\x00\x00\x00")
  let dig = h.finalize_bytes()
  cached_table_digest.val = Some(dig)
  Ok(dig)
}

///|
/// Warm public SHA-256 + `secp256k1` + `P-256` verification tables ONCE per worker instance
/// using pinned positive + negative known-answer verifications and return the deterministic
/// 32-byte `table_digest` (aborts fail-closed on any KAT failure).
pub fn kernel_table_digest() -> Bytes {
  match verify_kernel_tables_and_digest() {
    Ok(dig) => dig
    Err(HandshakeMismatch(msg)) =>
      abort("silverfire_mt_web table KAT failure: " + msg)
    Err(_) => abort("silverfire_mt_web table KAT failure")
  }
}

///|
/// Warm public verification tables once per worker instance and build the READY frame.
/// Fails closed with `HandshakeMismatch` if any positive or negative KAT fails.
pub fn worker_warmup_ready_frame(
  epoch : UInt64,
  worker_id : UInt,
  pid : UInt,
) -> Result[Bytes, MtBatchError] {
  let table_digest = match verify_kernel_tables_and_digest() {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  encode_ready_frame({
    epoch,
    worker_id,
    pid,
    build_digest: kernel_build_digest(),
    table_digest,
  })
}

///|
/// Encode a verify triple `(pubkey, msg_or_digest, signature)` into the canonical SFMT
/// little-endian length-prefixed item format matching `libs/silverfire_mt/ops.mbt`:
/// `u32_le(pk_len) || pk || u32_le(msg_len) || msg || u32_le(sig_len) || sig`.
pub fn encode_verify_triple_item(
  pubkey : Bytes,
  msg_or_digest : Bytes,
  signature : Bytes,
) -> Bytes {
  let l0 = pubkey.length()
  let l1 = msg_or_digest.length()
  let l2 = signature.length()
  let buf : Array[Byte] = Array(capacity=12 + l0 + l1 + l2)
  push_u32_le(buf, l0.reinterpret_as_uint())
  push_raw_bytes(buf, pubkey)
  push_u32_le(buf, l1.reinterpret_as_uint())
  push_raw_bytes(buf, msg_or_digest)
  push_u32_le(buf, l2.reinterpret_as_uint())
  push_raw_bytes(buf, signature)
  Bytes::from_array(buf)
}

///|
/// Strictly decode a verify triple item, rejecting truncation and trailing bytes.
pub fn decode_verify_triple_item(
  item : Bytes,
) -> Result[(Bytes, Bytes, Bytes), MtBatchError] {
  let total = item.length()
  let mut pos = 0
  if total - pos < 4 {
    return Err(ProtocolError("truncated verify item pk_len"))
  }
  let l0_u = read_u32_le(item, pos)
  pos = pos + 4
  if l0_u > (total - pos).reinterpret_as_uint() {
    return Err(ProtocolError("truncated verify item pk"))
  }
  let l0 = l0_u.reinterpret_as_int()
  let pk = slice_bytes(item, pos, l0)
  pos = pos + l0

  if total - pos < 4 {
    return Err(ProtocolError("truncated verify item msg_len"))
  }
  let l1_u = read_u32_le(item, pos)
  pos = pos + 4
  if l1_u > (total - pos).reinterpret_as_uint() {
    return Err(ProtocolError("truncated verify item msg"))
  }
  let l1 = l1_u.reinterpret_as_int()
  let msg = slice_bytes(item, pos, l1)
  pos = pos + l1

  if total - pos < 4 {
    return Err(ProtocolError("truncated verify item sig_len"))
  }
  let l2_u = read_u32_le(item, pos)
  pos = pos + 4
  if l2_u > (total - pos).reinterpret_as_uint() {
    return Err(ProtocolError("truncated verify item sig"))
  }
  let l2 = l2_u.reinterpret_as_int()
  let sig = slice_bytes(item, pos, l2)
  pos = pos + l2

  if pos != total {
    return Err(ProtocolError("trailing bytes in verify triple item"))
  }
  Ok((pk, msg, sig))
}

///|
/// Return `true` iff `op` is natively implemented inside the verify-only web worker kernel.
/// Supported built-in ops: `Sha256`, `EcdsaSecp256k1Cip49`, `EcdsaSecp256k1Der`, `EcdsaP256Der`.
/// Unsupported built-in ops (`Ed25519Verify`, `ConwayUtxoPrecheck`) fail closed in
/// `execute_chunk_frame_binary` and `run_batch_serial` unless a pluggable verifier is supplied
/// via `execute_chunk_frame_with` / `run_batch_serial_with` / host `verifyModuleUrl`.
pub fn is_builtin_op_supported(op : MtOpKind) -> Bool {
  match op {
    Sha256 | EcdsaSecp256k1Cip49 | EcdsaSecp256k1Der | EcdsaP256Der => true
    Ed25519Verify | ConwayUtxoPrecheck => false
  }
}

///|
/// Built-in pure-MoonBit verify-only item evaluator.
/// Supports `Sha256`, `EcdsaSecp256k1Cip49`, `EcdsaSecp256k1Der`, and `EcdsaP256Der`
/// using the exact verify-triple wire format and verdict codes of `libs/silverfire_mt/ops.mbt`.
/// Unsupported built-in op kinds (`Ed25519Verify`, `ConwayUtxoPrecheck`) are rejected
/// fail-closed by `execute_chunk_frame_binary` and `run_batch_serial` (or can be plugged via
/// `execute_chunk_with` / `run_batch_serial_with` / host `verifyModuleUrl`).
pub fn execute_item_builtin(op : MtOpKind, item : Bytes) -> (Int, Bytes) {
  match op {
    Sha256 => (VERDICT_OK, @codec.sha256_bytes(item))
    EcdsaSecp256k1Cip49 =>
      match decode_verify_triple_item(item) {
        Err(_) => (VERDICT_INVALID_ITEM, b"malformed_verify_item")
        Ok((pk, dig, sig)) =>
          match @ecdsa.verify_secp256k1_cip49(pk, dig, sig) {
            Valid => (VERDICT_OK, b"valid")
            InvalidSignature(_) => (VERDICT_INVALID_SIG, b"cip49_invalid")
            MalformedInputError(_, _) =>
              (VERDICT_MALFORMED_CRYPTO, b"cip49_malformed")
          }
      }
    EcdsaSecp256k1Der =>
      match decode_verify_triple_item(item) {
        Err(_) => (VERDICT_INVALID_ITEM, b"malformed_verify_item")
        Ok((pk, dig, sig)) =>
          match @ecdsa.verify_secp256k1_bitcoin_der(pk, dig, sig).outcome {
            Valid => (VERDICT_OK, b"valid")
            InvalidSignature => (VERDICT_INVALID_SIG, b"secp256k1_der_invalid")
            MalformedInputError =>
              (VERDICT_MALFORMED_CRYPTO, b"secp256k1_der_malformed")
          }
      }
    EcdsaP256Der =>
      match decode_verify_triple_item(item) {
        Err(_) => (VERDICT_INVALID_ITEM, b"malformed_verify_item")
        Ok((pk, dig, sig)) =>
          match @ecdsa.verify_p256_der(pk, dig, sig).outcome {
            Valid => (VERDICT_OK, b"valid")
            InvalidSignature => (VERDICT_INVALID_SIG, b"p256_der_invalid")
            MalformedInputError =>
              (VERDICT_MALFORMED_CRYPTO, b"p256_der_malformed")
          }
      }
    Ed25519Verify => (250, b"unsupported_builtin_op:ed25519_verify")
    ConwayUtxoPrecheck => (250, b"unsupported_builtin_op:conway_utxo_precheck")
  }
}

///|
/// Execute one decoded `ChunkRequest` using a pluggable item verifier `verify_fn`.
pub fn execute_chunk_with(
  req : ChunkRequest,
  verify_fn : (MtOpKind, Bytes) -> (Int, Bytes),
) -> ChunkResponse {
  let n = req.items.length()
  let verdicts : Array[MtSlotVerdict] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    let (code, payload) = verify_fn(req.op, req.items[i])
    verdicts.push({ slot: req.start_slot + i, code, payload })
  }
  { epoch: req.epoch, op: req.op, start_slot: req.start_slot, verdicts }
}

///|
/// Decode an untrusted SFMT `CHUNK_REQ` wire frame, run `verify_fn` on every item in
/// exact slot order, and encode a canonical SFMT `CHUNK_RESP` wire frame.
pub fn execute_chunk_frame_with(
  req_frame : Bytes,
  verify_fn : (MtOpKind, Bytes) -> (Int, Bytes),
) -> Result[Bytes, MtBatchError] {
  let req = match decode_chunk_request_frame(req_frame) {
    Err(e) => return Err(e)
    Ok(r) => r
  }
  let resp = execute_chunk_with(req, verify_fn)
  encode_chunk_response_frame(resp)
}

fn write_u16_le_fixed(dst : FixedArray[Byte], off : Int, v : UInt16) -> Unit {
  let u = v.to_uint()
  dst[off] = (u & 0xFFU).to_byte()
  dst[off + 1] = ((u >> 8) & 0xFFU).to_byte()
}

///|
fn write_u32_le_fixed(dst : FixedArray[Byte], off : Int, v : UInt) -> Unit {
  dst[off] = (v & 0xFFU).to_byte()
  dst[off + 1] = ((v >> 8) & 0xFFU).to_byte()
  dst[off + 2] = ((v >> 16) & 0xFFU).to_byte()
  dst[off + 3] = ((v >> 24) & 0xFFU).to_byte()
}

///|
fn write_u64_le_fixed(dst : FixedArray[Byte], off : Int, v : UInt64) -> Unit {
  for i = 0; i < 8; i = i + 1 {
    dst[off + i] = ((v >> (i * 8)) & 0xFFUL).to_byte()
  }
}

///|
/// Zero-copy fast path for built-in `Sha256` chunks: validates exact SFMT `CHUNK_REQ`
/// framing (header, bounds, zero trailing bytes) BEFORE hashing each item in-place via
/// `@codec.Sha256Hasher::update_slice` and writing the `CHUNK_RESP` into one exact buffer.
fn execute_sha256_chunk_frame_zero_copy(
  raw : Bytes,
  hdr : SfmtHeader,
) -> Result[Bytes, MtBatchError] {
  let _ = match check_exact_frame_len(raw, hdr) {
    Err(e) => return Err(e)
    Ok(n) => n
  }
  let start_slot = hdr.start_slot.reinterpret_as_int()
  let count = hdr.item_count.reinterpret_as_int()
  if start_slot < 0 {
    return Err(ProtocolError("negative start_slot in CHUNK_REQ"))
  }
  if count <= 0 || count > MAX_CHUNK_SIZE {
    return Err(ProtocolError("CHUNK_REQ item_count outside [1, 256]"))
  }
  if start_slot > 0x7FFF_FFFF - count {
    return Err(ProtocolError("CHUNK_REQ start_slot + item_count exceeds Int31 bound"))
  }
  // Pass 1: strictly validate every item length and exact zero-trailing-bytes framing first!
  let offsets = FixedArray::make(count, 0)
  let lens = FixedArray::make(count, 0)
  let mut pos = SFMT_HEADER_BYTES
  let limit = raw.length()
  for i = 0; i < count; i = i + 1 {
    if limit - pos < 4 {
      return Err(ProtocolError("truncated item length in CHUNK_REQ"))
    }
    let ilen_u = read_u32_le(raw, pos)
    pos = pos + 4
    if ilen_u > MAX_FRAME_BYTES.reinterpret_as_uint() {
      return Err(ProtocolError("item length exceeds MAX_FRAME_BYTES"))
    }
    let ilen = ilen_u.reinterpret_as_int()
    if ilen < 0 || ilen > limit - pos {
      return Err(ProtocolError("truncated item payload in CHUNK_REQ"))
    }
    offsets[i] = pos
    lens[i] = ilen
    pos = pos + ilen
  }
  if pos != limit {
    return Err(ProtocolError("trailing bytes in CHUNK_REQ payload"))
  }

  // Pass 2: hash each slice directly in place and emit canonical CHUNK_RESP (37B per verdict).
  let resp_payload_len = count * 37
  let out = FixedArray::make(SFMT_HEADER_BYTES + resp_payload_len, b'\x00')
  write_u32_le_fixed(out, 0, SFMT_MAGIC)
  write_u16_le_fixed(out, 4, SFMT_VERSION)
  write_u16_le_fixed(out, 6, MtMsgType::ChunkResp.to_wire_u16())
  write_u64_le_fixed(out, 8, hdr.epoch)
  write_u32_le_fixed(out, 16, Sha256.to_wire_u32())
  write_u32_le_fixed(out, 20, hdr.start_slot)
  write_u32_le_fixed(out, 24, hdr.item_count)
  write_u32_le_fixed(out, 28, resp_payload_len.reinterpret_as_uint())

  let mut out_pos = SFMT_HEADER_BYTES
  for i = 0; i < count; i = i + 1 {
    let h = @codec.Sha256Hasher::new()
    h.update_slice(raw, offsets[i], lens[i])
    let digest = h.finalize_bytes()
    out[out_pos] = b'\x00' // status = 0 (Valid/OK)
    write_u32_le_fixed(out, out_pos + 1, 32U)
    for k = 0; k < 32; k = k + 1 {
      out[out_pos + 5 + k] = digest[k]
    }
    out_pos = out_pos + 37
  }
  Ok(Bytes::from_array(out))
}

///|
/// Decode an untrusted SFMT `CHUNK_REQ` wire frame, execute the built-in pure-MoonBit
/// verify-only kernel (`Sha256`, `EcdsaSecp256k1Cip49`, `EcdsaSecp256k1Der`, `EcdsaP256Der`),
/// and return a canonical SFMT `CHUNK_RESP` frame (or `ERROR` frame on protocol error or
/// unsupported built-in op kind such as `Ed25519Verify` / `ConwayUtxoPrecheck`).
pub fn execute_chunk_frame_binary(req_frame : Bytes) -> Bytes {
  let result : Result[Bytes, MtBatchError] = match decode_header(req_frame) {
    Ok(hdr) if hdr.msg_type == ChunkReq =>
      match MtOpKind::from_wire_u32(hdr.op_kind_raw) {
        Some(Sha256) => execute_sha256_chunk_frame_zero_copy(req_frame, hdr)
        Some(op) if is_builtin_op_supported(op) =>
          execute_chunk_frame_with(req_frame, execute_item_builtin)
        Some(_) =>
          Err(
            ProtocolError(
              "unsupported builtin web op: web verify-only kernel supports Sha256, EcdsaSecp256k1Cip49, EcdsaSecp256k1Der, EcdsaP256Der",
            ),
          )
        None => Err(ProtocolError("unknown SFMT op_kind in CHUNK_REQ"))
      }
    Err(e) => Err(e)
    Ok(_) => Err(ProtocolError("expected SFMT CHUNK_REQ frame"))
  }
  match result {
    Ok(resp_bytes) => resp_bytes
    Err(ProtocolError(msg)) =>
      match
        encode_error_frame({
          epoch: 0UL,
          worker_id: 0,
          start_slot: 0,
          item_count: 0,
          error_code: 1,
          message: msg,
        }) {
        Ok(b) => b
        Err(_) => Bytes::from_array([])
      }
    Err(_) =>
      match
        encode_error_frame({
          epoch: 0UL,
          worker_id: 0,
          start_slot: 0,
          item_count: 0,
          error_code: 2,
          message: "chunk execution failed",
        }) {
        Ok(b) => b
        Err(_) => Bytes::from_array([])
      }
  }
}

///|
/// Direct in-process serial reference execution (`W = 1`) with pluggable `verify_fn`.
pub fn run_batch_serial_with(
  op : MtOpKind,
  items : Array[Bytes],
  verify_fn : (MtOpKind, Bytes) -> (Int, Bytes),
  epoch? : UInt64 = 1UL,
) -> Result[MtBatchReceipt, MtBatchError] {
  let n = items.length()
  if n > MAX_BATCH_ITEMS {
    return Err(ProtocolError("batch item count exceeds MAX_BATCH_ITEMS"))
  }
  let verdicts : Array[MtSlotVerdict] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    let (code, payload) = verify_fn(op, items[i])
    if code < 0 || code > 255 {
      return Err(ProtocolError("verdict code outside u8 [0, 255]"))
    }
    verdicts.push({ slot: i, code, payload })
  }
  let first_error_slot = compute_first_error_slot(verdicts)
  let canonical_digest = compute_canonical_digest(op, verdicts)
  Ok({
    workers_used: 1,
    chunk_size: if n == 0 { 1 } else if n > MAX_CHUNK_SIZE { MAX_CHUNK_SIZE } else { n },
    epoch,
    item_count: n,
    first_error_slot,
    canonical_digest,
    verdicts,
  })
}

///|
/// Direct in-process serial reference execution (`W = 1`, zero worker IPC tax) using
/// the built-in pure-MoonBit verify-only kernel (`Sha256`, `EcdsaSecp256k1Cip49`,
/// `EcdsaSecp256k1Der`, `EcdsaP256Der`). Fails closed with `ProtocolError` on
/// unsupported built-in ops (`Ed25519Verify`, `ConwayUtxoPrecheck`).
pub fn run_batch_serial(
  op : MtOpKind,
  items : Array[Bytes],
) -> Result[MtBatchReceipt, MtBatchError] {
  if !is_builtin_op_supported(op) {
    return Err(
      ProtocolError(
        "unsupported builtin web op: web verify-only kernel supports Sha256, EcdsaSecp256k1Cip49, EcdsaSecp256k1Der, EcdsaP256Der",
      ),
    )
  }
  run_batch_serial_with(op, items, execute_item_builtin)
}
