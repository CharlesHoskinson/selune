///|
/// Shared deterministic pure-MoonBit operation evaluator for ALL 6 `MtOpKind`
/// opcodes, verify-triple item framing, public-table warmup (`table_digest`),
/// canonical receipt merger, and direct in-process serial reference.
/// Strictly verify-only: ZERO signing or secret-scalar symbols referenced.
/// Identical across `native`, `wasm`, `wasm-gc`, and `js`, and shared by `selune-mcw`.

///|
let cached_table_digest : Ref[Bytes?] = { val: None }

///|
fn hex_lit(h : String) -> Bytes {
  @crypto_codec.hex_to_bytes(h) catch {
    _ => b""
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
/// Warm up AND strictly self-verify the `secp256k1` and `P-256` public `G`
/// verification tables ONCE per process by asserting BOTH positive (Valid) AND
/// negative (InvalidSignature on 1-bit-flipped digest) known-answer vectors on
/// every ECDSA verifier. Fails closed (`Err(HandshakeMismatch)`) if ANY KAT
/// disagrees with its expected verdict, rather than hashing failed verdicts.
pub fn verify_public_tables_and_digest() -> Result[Bytes, MtBatchError] {
  match cached_table_digest.val {
    Some(d) => return Ok(d)
    None => ()
  }
  // Frozen corpus k1-priv1-sample (low-S secp256k1).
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
  // Frozen corpus p256-rfc6979-a25-test (low-S P-256).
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
  match @crypto_ecdsa.verify_secp256k1_cip49(k1_pub, k1_dig, k1_sig64) {
    Valid => ()
    _ =>
      return Err(
        HandshakeMismatch("public-table self-check failed: secp256k1_cip49 positive KAT"),
      )
  }
  match @crypto_ecdsa.verify_secp256k1_bitcoin_der(k1_pub, k1_dig, k1_der).outcome {
    Valid => ()
    _ =>
      return Err(
        HandshakeMismatch("public-table self-check failed: secp256k1_bitcoin_der positive KAT"),
      )
  }
  match @crypto_ecdsa.verify_p256_der(p256_pub, p256_dig, p256_der).outcome {
    Valid => ()
    _ =>
      return Err(
        HandshakeMismatch("public-table self-check failed: p256_der positive KAT"),
      )
  }

  // Negative KATs: every verifier MUST reject a 1-bit-flipped digest.
  let k1_bad_dig = flip_first_byte(k1_dig)
  let p256_bad_dig = flip_first_byte(p256_dig)
  match @crypto_ecdsa.verify_secp256k1_cip49(k1_pub, k1_bad_dig, k1_sig64) {
    InvalidSignature(_) => ()
    _ =>
      return Err(
        HandshakeMismatch("public-table self-check failed: secp256k1_cip49 negative KAT"),
      )
  }
  match
    @crypto_ecdsa.verify_secp256k1_bitcoin_der(k1_pub, k1_bad_dig, k1_der).outcome {
    InvalidSignature => ()
    _ =>
      return Err(
        HandshakeMismatch("public-table self-check failed: secp256k1_bitcoin_der negative KAT"),
      )
  }
  match @crypto_ecdsa.verify_p256_der(p256_pub, p256_bad_dig, p256_der).outcome {
    InvalidSignature => ()
    _ =>
      return Err(
        HandshakeMismatch("public-table self-check failed: p256_der negative KAT"),
      )
  }

  let hasher = @crypto_codec.Sha256Hasher::new()
  hasher.update(b"silverfire_mt:public-tables:v3:k1+p256-kat-verified:")
  hasher.update(k1_pub)
  hasher.update(p256_pub)
  hasher.update(b"\x01\x01\x01\x00\x00\x00")
  let dig = hasher.finalize_bytes()
  cached_table_digest.val = Some(dig)
  Ok(dig)
}

///|
/// Warm up and assert all positive and negative public-table KATs, returning
/// the verified 32-byte `READY.table_digest` (aborts fail-closed on KAT failure).
pub fn warm_public_tables_and_digest() -> Bytes {
  match verify_public_tables_and_digest() {
    Ok(dig) => dig
    Err(e) => abort("silverfire_mt public-table KAT failure: \{e}")
  }
}

///|
/// Encode a verify triple `(pubkey, msg_or_digest, signature)` into a strict
/// little-endian length-prefixed SFMT item:
/// `u32_le(pk_len) || pk || u32_le(msg_len) || msg || u32_le(sig_len) || sig`.
pub fn encode_verify_triple_item(
  pubkey : Bytes,
  msg_or_digest : Bytes,
  signature : Bytes,
) -> Bytes {
  let l0 = pubkey.length()
  let l1 = msg_or_digest.length()
  let l2 = signature.length()
  let buf : FixedArray[Byte] = FixedArray::make(12 + l0 + l1 + l2, b'\x00')
  let mut pos = 0
  write_u32_le(buf, pos, l0.reinterpret_as_uint())
  pos = pos + 4
  if l0 > 0 {
    buf.blit_from_bytes(pos, pubkey, 0, l0)
    pos = pos + l0
  }
  write_u32_le(buf, pos, l1.reinterpret_as_uint())
  pos = pos + 4
  if l1 > 0 {
    buf.blit_from_bytes(pos, msg_or_digest, 0, l1)
    pos = pos + l1
  }
  write_u32_le(buf, pos, l2.reinterpret_as_uint())
  pos = pos + 4
  if l2 > 0 {
    buf.blit_from_bytes(pos, signature, 0, l2)
  }
  buf.unsafe_reinterpret_as_bytes()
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
  let pk = slice_bytes_safe(item, pos, l0)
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
  let msg = slice_bytes_safe(item, pos, l1)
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
  let sig = slice_bytes_safe(item, pos, l2)
  pos = pos + l2

  if pos != total {
    return Err(ProtocolError("trailing bytes in verify triple item"))
  }
  Ok((pk, msg, sig))
}

///|
/// Evaluate a single public verification item deterministically across all 6 live opcodes.
pub fn eval_op_item(op : MtOpKind, item : Bytes) -> (Int, Bytes) {
  match op {
    Sha256 => (VERDICT_OK, @crypto_codec.sha256_bytes(item))
    Ed25519Verify =>
      match decode_verify_triple_item(item) {
        Err(_) => (VERDICT_INVALID_ITEM, b"malformed_verify_item")
        Ok((pk, msg, sig)) =>
          match @crypto_exec.ed25519_verify_strict(pk, msg, sig) {
            Ok(_) => (VERDICT_OK, b"valid")
            Err(_) => (VERDICT_INVALID_SIG, b"ed25519_invalid")
          }
      }
    EcdsaSecp256k1Cip49 =>
      match decode_verify_triple_item(item) {
        Err(_) => (VERDICT_INVALID_ITEM, b"malformed_verify_item")
        Ok((pk, dig, sig)) =>
          match @crypto_ecdsa.verify_secp256k1_cip49(pk, dig, sig) {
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
          match @crypto_ecdsa.verify_secp256k1_bitcoin_der(pk, dig, sig).outcome {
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
          match @crypto_ecdsa.verify_p256_der(pk, dig, sig).outcome {
            Valid => (VERDICT_OK, b"valid")
            InvalidSignature => (VERDICT_INVALID_SIG, b"p256_der_invalid")
            MalformedInputError =>
              (VERDICT_MALFORMED_CRYPTO, b"p256_der_malformed")
          }
      }
    ConwayUtxoPrecheck => {
      let frame = @cardano_ledger.eval_conway_precheck_item(item)
      let code = if frame.length() > 0 {
        frame[0].to_int()
      } else {
        VERDICT_INVALID_ITEM
      }
      (code, frame)
    }
  }
}

///|
/// Compute the W-invariant, chunk-invariant, target-invariant canonical SHA-256
/// digest over slot-ordered `(slot, code, payload)` tuples.
pub fn compute_canonical_digest(
  op : MtOpKind,
  verdicts : Array[MtSlotVerdict],
) -> Bytes {
  let hasher = @crypto_codec.Sha256Hasher::new()
  hasher.update(b"SFMT-RECEIPT-V1\x00")
  hasher.update(@crypto_codec.encode_u32_le(op.wire_tag()))
  hasher.update(
    @crypto_codec.encode_u32_le(verdicts.length().reinterpret_as_uint()),
  )
  for i = 0; i < verdicts.length(); i = i + 1 {
    let v = verdicts[i]
    hasher.update(@crypto_codec.encode_u32_le(v.slot.reinterpret_as_uint()))
    hasher.update(@crypto_codec.encode_u32_le(v.code.reinterpret_as_uint()))
    hasher.update(
      @crypto_codec.encode_u32_le(v.payload.length().reinterpret_as_uint()),
    )
    hasher.update(v.payload)
  }
  hasher.finalize_bytes()
}

///|
/// Finalize a batch receipt in strict sequential slot order `0..N-1`.
pub fn finalize_batch_receipt(
  op : MtOpKind,
  workers_used : Int,
  chunk_size : Int,
  epoch : UInt64,
  verdicts : Array[MtSlotVerdict],
) -> MtBatchReceipt {
  let mut first_err = -1
  for i = 0; i < verdicts.length(); i = i + 1 {
    if first_err == -1 && verdicts[i].code != VERDICT_OK {
      first_err = verdicts[i].slot
    }
  }
  let digest = compute_canonical_digest(op, verdicts)
  {
    workers_used,
    chunk_size,
    epoch,
    item_count: verdicts.length(),
    first_error_slot: first_err,
    canonical_digest: digest,
    verdicts,
  }
}

///|
/// Direct in-process serial reference implementation (zero IPC overhead).
pub fn run_batch_serial_with_meta(
  op : MtOpKind,
  items : Array[Bytes],
  chunk_size : Int,
  epoch : UInt64,
) -> Result[MtBatchReceipt, MtBatchError] {
  let n = items.length()
  let verdicts : Array[MtSlotVerdict] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    let (code, payload) = eval_op_item(op, items[i])
    verdicts.push({ slot: i, code, payload })
  }
  Ok(finalize_batch_receipt(op, 1, chunk_size, epoch, verdicts))
}

///|
/// Parent-side verification of worker `VERDICT_OK` replies (`A8` / Quint `lyingReply`).
///
/// Under `TrustWorker`, accepts the worker verdicts without re-evaluation.
/// Under `SpotCheckEvery(stride)` (`stride >= 1`), deterministically re-evaluates
/// every `VERDICT_OK` slot where `(slot + epoch) % stride == 0` via `eval_op_item`.
/// Under `FullReverify`, re-evaluates EVERY `VERDICT_OK` slot via `eval_op_item`.
///
/// Fails closed with `Err(ProtocolError(...))` if any re-verified worker `OK` reply
/// disagrees with the parent's independent verdict code or payload.
pub fn verify_worker_ok_policy(
  policy : WorkerOkVerifyPolicy,
  op : MtOpKind,
  epoch : UInt64,
  items : Array[Bytes],
  verdicts : Array[MtSlotVerdict],
) -> Result[Unit, MtBatchError] {
  match policy {
    TrustWorker => Ok(())
    SpotCheckEvery(stride) => {
      if stride <= 0 {
        return Err(InvalidConfig("SpotCheckEvery stride must be >= 1"))
      }
      let stride_u = stride.to_uint64()
      for i = 0; i < verdicts.length(); i = i + 1 {
        let v = verdicts[i]
        if v.code == VERDICT_OK {
          if v.slot < 0 || v.slot >= items.length() {
            return Err(
              ProtocolError("worker verdict slot \{v.slot} out of batch range"),
            )
          }
          if (v.slot.to_uint64() + epoch) % stride_u == 0UL {
            let (exp_code, exp_payload) = eval_op_item(op, items[v.slot])
            if exp_code != VERDICT_OK || exp_payload != v.payload {
              return Err(
                ProtocolError(
                  "lying worker OK verdict caught by parent spot-check at slot \{v.slot} (expected code=\{exp_code})",
                ),
              )
            }
          }
        }
      }
      Ok(())
    }
    FullReverify => {
      for i = 0; i < verdicts.length(); i = i + 1 {
        let v = verdicts[i]
        if v.code == VERDICT_OK {
          if v.slot < 0 || v.slot >= items.length() {
            return Err(
              ProtocolError("worker verdict slot \{v.slot} out of batch range"),
            )
          }
          let (exp_code, exp_payload) = eval_op_item(op, items[v.slot])
          if exp_code != VERDICT_OK || exp_payload != v.payload {
            return Err(
              ProtocolError(
                "lying worker OK verdict caught by parent full re-verification at slot \{v.slot} (expected code=\{exp_code})",
              ),
            )
          }
        }
      }
      Ok(())
    }
  }
}

///|
/// Frozen public direct in-process serial reference implementation.
pub fn run_batch_serial(
  op : MtOpKind,
  items : Array[Bytes],
) -> Result[MtBatchReceipt, MtBatchError] {
  run_batch_serial_with_meta(op, items, DEFAULT_CHUNK_SIZE, 1UL)
}
