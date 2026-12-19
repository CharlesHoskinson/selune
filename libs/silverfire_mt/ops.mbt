///|
/// Shared deterministic pure-MoonBit operation evaluator, pluggable runtime
/// opcode handler registry, FIPS 180-4 SHA-256 KAT table warmup (`table_digest`),
/// verify-triple item framing, canonical receipt merger, and direct in-process
/// serial reference (`Q10-07`).
///
/// Built-in opcode: `MtOpKind::Sha256` (pure FIPS 180-4 SHA-256).
/// External domain packs (crypto/Cardano) register evaluators at runtime via
/// `register_op_handler` / `MtOpHandler`; any unregistered domain opcode fails
/// closed cleanly with `VERDICT_NOT_LINKED_YET` (never silently passing).

///|
let cached_table_digest : Ref[Bytes?] = { val: None }

///|
fn hex_lit(h : String) -> Bytes {
  match sfmt_hex_to_bytes(h) {
    Ok(b) => b
    Err(_) => b""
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
/// Pluggable runtime opcode evaluator for domain-pack opcodes (`Q10-07`).
/// - `eval_item` evaluates one opaque item payload and returns `(verdict_code, payload)`.
/// - Optional `eval_chunk` evaluates a whole chunk `(items, flags)` for vectorized/batch
///   domain-pack evaluators; if omitted, chunk evaluation invokes `eval_item` per slot.
pub struct MtOpHandler {
  eval_item : (Bytes) -> (Int, Bytes)
  eval_chunk : ((Array[Bytes], Int) -> Array[(Int, Bytes)])?
}

///|
pub fn MtOpHandler::from_item_fn(
  eval_item : (Bytes) -> (Int, Bytes),
) -> MtOpHandler {
  { eval_item, eval_chunk: None }
}

///|
pub fn MtOpHandler::from_chunk_and_item(
  eval_item : (Bytes) -> (Int, Bytes),
  eval_chunk : (Array[Bytes], Int) -> Array[(Int, Bytes)],
) -> MtOpHandler {
  { eval_item, eval_chunk: Some(eval_chunk) }
}

///|
let op_handler_registry : Map[UInt, MtOpHandler] = Map([])

///|
/// Register a runtime evaluator for a non-built-in `MtOpKind` opcode.
/// Rejects attempts to override the built-in `Sha256` opcode fail-closed.
pub fn register_op_handler(
  op : MtOpKind,
  handler : MtOpHandler,
) -> Result[Unit, MtBatchError] {
  match op {
    Sha256 =>
      Err(
        InvalidConfig(
          "cannot override built-in Sha256 opcode via runtime handler registry",
        ),
      )
    _ => {
      op_handler_registry.set(op.wire_tag(), handler)
      Ok(())
    }
  }
}

///|
/// Remove a previously registered runtime opcode handler.
pub fn unregister_op_handler(op : MtOpKind) -> Unit {
  op_handler_registry.remove(op.wire_tag())
}

///|
/// Check whether a runtime opcode handler is currently registered for `op`
/// (always `true` for built-in `Sha256`).
pub fn has_op_handler(op : MtOpKind) -> Bool {
  match op {
    Sha256 => true
    _ => op_handler_registry.contains(op.wire_tag())
  }
}

///|
/// Clear all dynamically registered runtime opcode handlers (retains built-in `Sha256`).
pub fn clear_op_handlers() -> Unit {
  op_handler_registry.clear()
}

///|
/// Package-internal metadata describing the exact scope of `READY.table_digest`
/// (`M-04`): distinguishes the 8-KAT FIPS 180-4 SHA-256 self-check attestation
/// (`v3` wire digest + `v4` extended digest) from a raw precomputed table image hash.
priv struct PublicTableIdentityRecord {
  attestation_scope : String
  covers_raw_table_image : Bool
  kat_count : Int
  v3_wire_digest : Bytes
  v4_extended_kat_digest : Bytes
}

///|
let cached_table_identity : Ref[PublicTableIdentityRecord?] = { val: None }

///|
fn compute_public_table_identity_record() -> Result[
  PublicTableIdentityRecord,
  MtBatchError,
] {
  match cached_table_identity.val {
    Some(rec) => return Ok(rec)
    None => ()
  }
  // NIST FIPS 180-4 SHA-256 Known-Answer Test vectors (4 positive + 4 negative = 8 KATs).
  let kat_empty_exp = hex_lit(
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  let kat_abc_exp = hex_lit(
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  let kat_2blk_msg = b"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"
  let kat_2blk_exp = hex_lit(
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )

  // Positive KAT 1: SHA-256("")
  let got_empty = sfmt_sha256_bytes(b"")
  if got_empty != kat_empty_exp {
    return Err(
      HandshakeMismatch("public-table self-check failed: sha256 empty positive KAT"),
    )
  }
  // Positive KAT 2: SHA-256("abc")
  let got_abc = sfmt_sha256_bytes(b"abc")
  if got_abc != kat_abc_exp {
    return Err(
      HandshakeMismatch("public-table self-check failed: sha256 abc positive KAT"),
    )
  }
  // Positive KAT 3: SHA-256 two-block FIPS 180-4 vector
  let got_2blk = sfmt_sha256_bytes(kat_2blk_msg)
  if got_2blk != kat_2blk_exp {
    return Err(
      HandshakeMismatch("public-table self-check failed: sha256 2-block positive KAT"),
    )
  }
  // Positive KAT 4: streaming multi-chunk Sha256Hasher matches one-shot SHA-256
  let stream_h = Sha256Hasher::new()
  stream_h.update(b"a")
  stream_h.update(b"")
  stream_h.update(b"bc")
  if stream_h.finalize_bytes() != kat_abc_exp {
    return Err(
      HandshakeMismatch("public-table self-check failed: sha256 streaming positive KAT"),
    )
  }

  // Negative KAT 1: 1-bit flipped input must NOT match kat_abc_exp
  if sfmt_sha256_bytes(flip_first_byte(b"abc")) == kat_abc_exp {
    return Err(
      HandshakeMismatch("public-table self-check failed: sha256 flipped-abc negative KAT"),
    )
  }
  // Negative KAT 2: extended input "abcd" must NOT match kat_abc_exp
  if sfmt_sha256_bytes(b"abcd") == kat_abc_exp {
    return Err(
      HandshakeMismatch("public-table self-check failed: sha256 abcd negative KAT"),
    )
  }
  // Negative KAT 3: non-empty zero byte must NOT match kat_empty_exp
  if sfmt_sha256_bytes(b"\x00") == kat_empty_exp {
    return Err(
      HandshakeMismatch("public-table self-check failed: sha256 zero-byte negative KAT"),
    )
  }
  // Negative KAT 4: 1-bit flipped 2-block input must NOT match kat_2blk_exp
  if sfmt_sha256_bytes(flip_first_byte(kat_2blk_msg)) == kat_2blk_exp {
    return Err(
      HandshakeMismatch("public-table self-check failed: sha256 flipped-2blk negative KAT"),
    )
  }

  let hasher = Sha256Hasher::new()
  hasher.update(b"silverfire_mt:public-tables:v3:fips180-4-sha256-kat-verified:")
  hasher.update(kat_empty_exp)
  hasher.update(kat_abc_exp)
  hasher.update(kat_2blk_exp)
  hasher.update(b"\x01\x01\x01\x01\x00\x00\x00\x00")
  let v3_dig = hasher.finalize_bytes()

  let h4 = Sha256Hasher::new()
  h4.update(b"silverfire_mt:public-tables:v4:8-kat-attestation-non-image:")
  h4.update(kat_empty_exp)
  h4.update(kat_abc_exp)
  h4.update(kat_2blk_exp)
  h4.update(b"\x01\x01\x01\x01\x00\x00\x00\x00")
  let v4_dig = h4.finalize_bytes()

  let rec : PublicTableIdentityRecord = {
    attestation_scope: "8-kat-self-check-non-raw-table-image",
    covers_raw_table_image: false,
    kat_count: 8,
    v3_wire_digest: v3_dig,
    v4_extended_kat_digest: v4_dig,
  }
  cached_table_identity.val = Some(rec)
  cached_table_digest.val = Some(v3_dig)
  Ok(rec)
}

///|
/// Verify built-in FIPS 180-4 SHA-256 positive and negative KATs (8 KATs total)
/// ONCE per process and return the deterministic 32-byte `READY.table_digest`.
/// Fails closed (`Err(HandshakeMismatch)`) if ANY KAT disagrees with its expected verdict.
pub fn verify_public_tables_and_digest() -> Result[Bytes, MtBatchError] {
  match cached_table_digest.val {
    Some(d) => return Ok(d)
    None => ()
  }
  match compute_public_table_identity_record() {
    Ok(rec) => {
      if rec.kat_count != 8 ||
        rec.covers_raw_table_image ||
        rec.attestation_scope.length() == 0 ||
        rec.v3_wire_digest.length() != 32 ||
        rec.v4_extended_kat_digest.length() != 32 {
        return Err(
          HandshakeMismatch(
            "public-table identity record invariant mismatch",
          ),
        )
      }
      Ok(rec.v3_wire_digest)
    }
    Err(e) => Err(e)
  }
}

///|
/// Warm up and assert all positive and negative KATs, returning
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
/// Evaluate a single verification item deterministically.
/// - `Sha256`: built-in pure FIPS 180-4 SHA-256 evaluator.
/// - Domain opcodes: dispatched to the handler registered via `register_op_handler`;
///   unregistered opcodes fail closed cleanly with `VERDICT_NOT_LINKED_YET`.
pub fn eval_op_item(op : MtOpKind, item : Bytes) -> (Int, Bytes) {
  match op {
    Sha256 => (VERDICT_OK, sfmt_sha256_bytes(item))
    _ =>
      match op_handler_registry.get(op.wire_tag()) {
        Some(handler) => (handler.eval_item)(item)
        None => (VERDICT_NOT_LINKED_YET, b"op_handler_not_registered")
      }
  }
}

///|
/// Resolve effective flags for BIP-340 chunk evaluation.
fn effective_bip340_flags(op : MtOpKind, flags : Int) -> Int {
  match op {
    Bip340SchnorrVerify => flags | SFJ_BATCH_FLAG_EXACT_ONLY
    Bip340SchnorrBatchProbabilistic => flags
    _ => flags
  }
}

///|
/// Portable 4-target chunk evaluator using built-in `Sha256` and the pluggable
/// runtime opcode handler registry. Unregistered domain opcodes fail closed cleanly
/// with `VERDICT_NOT_LINKED_YET`.
fn eval_chunk_crypto_portable(
  op : MtOpKind,
  items : Array[Bytes],
  flags? : Int = 0,
) -> Array[(Int, Bytes)] {
  let n = items.length()
  if n == 0 {
    return []
  }
  match op {
    Sha256 => {
      let out : Array[(Int, Bytes)] = Array(capacity=n)
      for i = 0; i < n; i = i + 1 {
        out.push((VERDICT_OK, sfmt_sha256_bytes(items[i])))
      }
      out
    }
    _ =>
      match op_handler_registry.get(op.wire_tag()) {
        Some(handler) =>
          match handler.eval_chunk {
            Some(chunk_fn) => {
              let eff_flags = effective_bip340_flags(op, flags)
              let res = chunk_fn(items, eff_flags)
              if res.length() == n {
                res
              } else {
                Array::make(n, (VERDICT_INVALID_ITEM, b"chunk_handler_arity_mismatch"))
              }
            }
            None => {
              let out : Array[(Int, Bytes)] = Array(capacity=n)
              for i = 0; i < n; i = i + 1 {
                out.push((handler.eval_item)(items[i]))
              }
              out
            }
          }
        None =>
          Array::make(n, (VERDICT_NOT_LINKED_YET, b"op_handler_not_registered"))
      }
  }
}

///|
/// Package-internal chunk evaluator accepting optional control flags.
fn eval_op_chunk_with_flags(
  op : MtOpKind,
  items : Array[Bytes],
  flags : Int,
) -> Array[(Int, Bytes)] {
  let n = items.length()
  if n == 0 {
    return []
  }
  eval_chunk_crypto_accel(op, items, effective_bip340_flags(op, flags))
}

///|
/// Evaluate a bounded chunk of verification items (`R9`).
pub fn eval_op_chunk(
  op : MtOpKind,
  items : Array[Bytes],
) -> Array[(Int, Bytes)] {
  eval_op_chunk_with_flags(op, items, 0)
}

///|
/// Explicitly opt-in probabilistic BIP-340 Schnorr chunk verifier entry point.
/// Dispatches to the registered `Bip340SchnorrBatchProbabilistic` domain-pack
/// handler, or fails closed cleanly with `VERDICT_NOT_LINKED_YET` when unregistered.
pub fn eval_op_chunk_probabilistic_bip340(
  items : Array[Bytes],
) -> Array[(Int, Bytes)] {
  eval_op_chunk(Bip340SchnorrBatchProbabilistic, items)
}

///|
/// Compute the W-invariant, chunk-invariant, target-invariant canonical SHA-256
/// digest over slot-ordered `(slot, code, payload)` tuples.
pub fn compute_canonical_digest(
  op : MtOpKind,
  verdicts : Array[MtSlotVerdict],
) -> Bytes {
  let hasher = Sha256Hasher::new()
  hasher.update(b"SFMT-RECEIPT-V1\x00")
  hasher.update(sfmt_encode_u32_le(op.wire_tag()))
  hasher.update(
    sfmt_encode_u32_le(verdicts.length().reinterpret_as_uint()),
  )
  for i = 0; i < verdicts.length(); i = i + 1 {
    let v = verdicts[i]
    hasher.update(sfmt_encode_u32_le(v.slot.reinterpret_as_uint()))
    hasher.update(sfmt_encode_u32_le(v.code.reinterpret_as_uint()))
    hasher.update(
      sfmt_encode_u32_le(v.payload.length().reinterpret_as_uint()),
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
  route? : MtExecutionRoute,
) -> MtBatchReceipt {
  let mut first_err = -1
  for i = 0; i < verdicts.length(); i = i + 1 {
    if first_err == -1 && verdicts[i].code != VERDICT_OK {
      first_err = verdicts[i].slot
    }
  }
  let digest = compute_canonical_digest(op, verdicts)
  let eff_route = match route {
    Some(r) => r
    None => if workers_used <= 1 { Serial } else { IsolatedClone3 }
  }
  {
    workers_used,
    chunk_size,
    epoch,
    item_count: verdicts.length(),
    first_error_slot: first_err,
    canonical_digest: digest,
    verdicts,
    route: eff_route,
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
  let eff_chunk = if chunk_size <= 0 {
    op.default_chunk_size()
  } else if chunk_size > MAX_CHUNK_SIZE {
    MAX_CHUNK_SIZE
  } else {
    chunk_size
  }
  let verdicts : Array[MtSlotVerdict] = Array(capacity=n)
  let mut start = 0
  while start < n {
    let rem = n - start
    let cnt = if rem < eff_chunk { rem } else { eff_chunk }
    let chunk : Array[Bytes] = Array(capacity=cnt)
    for j = 0; j < cnt; j = j + 1 {
      chunk.push(items[start + j])
    }
    let chunk_res = eval_op_chunk(op, chunk)
    for j = 0; j < cnt; j = j + 1 {
      let (code, payload) = chunk_res[j]
      verdicts.push({ slot: start + j, code, payload })
    }
    start = start + cnt
  }
  Ok(finalize_batch_receipt(op, 1, eff_chunk, epoch, verdicts, route=Serial))
}

///|
/// Parent-side verification of worker `VERDICT_OK` replies (`A8` / Quint `lyingReply`).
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
  run_batch_serial_with_meta(op, items, op.default_chunk_size(), 1UL)
}
