///|
/// Native verify-only chunked crypto batch acceleration (`target = native`) for
/// `hoskinson/silverfire_mt_crypto`, restored verbatim from `e02c77eb`.
/// Calls ONLY the strictly public verification stubs linked by
/// `hoskinson/agentic_crypto_curve` (`sfj_pub_stub.c`):
/// - Montgomery batch inversion for `EcdsaSecp256k1Cip49`, `EcdsaSecp256k1Der`,
///   and `EcdsaP256Der`
/// - Unconditionally exact per-index verification (`SFJ_BATCH_FLAG_EXACT_ONLY`)
///   for `Bip340SchnorrVerify`
/// - Opt-in 128-bit OS-CSPRNG randomized GLV Pippenger XYZZ MSM with automatic
///   exact serial fallback for `Bip340SchnorrBatchProbabilistic`

///|
#borrow(chunk_buf, out_status)
extern "c" fn ffi_sfj_pub_verify_ecdsa_k1_chunk(
  chunk_buf : FixedArray[Byte],
  chunk_len : Int,
  item_count : Int,
  profile : Int,
  out_status : FixedArray[Byte],
) -> Int = "sfj_mbt_pub_verify_ecdsa_k1_chunk"

///|
#borrow(chunk_buf, out_status)
extern "c" fn ffi_sfj_pub_verify_ecdsa_p256_chunk(
  chunk_buf : FixedArray[Byte],
  chunk_len : Int,
  item_count : Int,
  out_status : FixedArray[Byte],
) -> Int = "sfj_mbt_pub_verify_ecdsa_p256_chunk"

///|
#borrow(chunk_buf, out_status)
extern "c" fn ffi_sfj_pub_verify_bip340_chunk(
  chunk_buf : FixedArray[Byte],
  chunk_len : Int,
  item_count : Int,
  flags : Int,
  out_status : FixedArray[Byte],
) -> Int = "sfj_mbt_pub_verify_bip340_chunk"

///|
let native_chunk_pack_buf : Ref[FixedArray[Byte]] = {
  val: FixedArray::make(32768, b'\x00'),
}

///|
let native_chunk_status_buf : FixedArray[Byte] = FixedArray::make(
  @mt.MAX_CHUNK_SIZE,
  b'\x00',
)

///|
fn write_u32_le_fixed(buf : FixedArray[Byte], pos : Int, v : UInt) -> Unit {
  buf[pos] = (v & 0xFFU).to_byte()
  buf[pos + 1] = ((v >> 8) & 0xFFU).to_byte()
  buf[pos + 2] = ((v >> 16) & 0xFFU).to_byte()
  buf[pos + 3] = ((v >> 24) & 0xFFU).to_byte()
}

///|
fn read_u32_le_fixed(buf : FixedArray[Byte], pos : Int) -> UInt {
  let b0 = buf[pos].to_int().reinterpret_as_uint()
  let b1 = buf[pos + 1].to_int().reinterpret_as_uint()
  let b2 = buf[pos + 2].to_int().reinterpret_as_uint()
  let b3 = buf[pos + 3].to_int().reinterpret_as_uint()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn slice_fixed_to_bytes(
  b : FixedArray[Byte],
  start : Int,
  len : Int,
) -> Bytes {
  let out : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  if len > 0 {
    b.blit_to(out, len~, src_offset=start, dst_offset=0)
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
fn map_batch_status_to_verdict(
  op : @mt.MtOpKind,
  status : Int,
) -> (Int, Bytes) {
  if status == @mt.VERDICT_OK {
    return (@mt.VERDICT_OK, k_interned_valid_bytes)
  }
  if status == @mt.VERDICT_INVALID_ITEM {
    return (@mt.VERDICT_INVALID_ITEM, b"malformed_verify_item")
  }
  match op {
    EcdsaSecp256k1Cip49 =>
      if status == @mt.VERDICT_MALFORMED_CRYPTO {
        (@mt.VERDICT_MALFORMED_CRYPTO, b"cip49_malformed")
      } else {
        (@mt.VERDICT_INVALID_SIG, b"cip49_invalid")
      }
    EcdsaSecp256k1Der =>
      if status == @mt.VERDICT_MALFORMED_CRYPTO {
        (@mt.VERDICT_MALFORMED_CRYPTO, b"secp256k1_der_malformed")
      } else {
        (@mt.VERDICT_INVALID_SIG, b"secp256k1_der_invalid")
      }
    EcdsaP256Der =>
      if status == @mt.VERDICT_MALFORMED_CRYPTO {
        (@mt.VERDICT_MALFORMED_CRYPTO, b"p256_der_malformed")
      } else {
        (@mt.VERDICT_INVALID_SIG, b"p256_der_invalid")
      }
    Bip340SchnorrVerify | Bip340SchnorrBatchProbabilistic =>
      if status == @mt.VERDICT_MALFORMED_CRYPTO {
        (@mt.VERDICT_MALFORMED_CRYPTO, b"bip340_malformed")
      } else {
        (@mt.VERDICT_INVALID_SIG, b"bip340_invalid")
      }
    _ => (@mt.VERDICT_INVALID_ITEM, b"malformed_verify_item")
  }
}

///|
fn slice_raw_chunk_item_at(
  raw_buf : FixedArray[Byte],
  payload_len : Int,
  target_idx : Int,
) -> Bytes? {
  let mut pos = 0
  let mut cur = 0
  while cur <= target_idx {
    if payload_len - pos < 4 {
      return None
    }
    let len_u = read_u32_le_fixed(raw_buf, pos)
    pos = pos + 4
    if len_u > (payload_len - pos).reinterpret_as_uint() {
      return None
    }
    let ilen = len_u.reinterpret_as_int()
    if cur == target_idx {
      return Some(slice_fixed_to_bytes(raw_buf, pos, ilen))
    }
    pos = pos + ilen
    cur = cur + 1
  }
  None
}

///|
fn eval_chunk_crypto_raw(
  op : @mt.MtOpKind,
  raw_buf : FixedArray[Byte],
  payload_len : Int,
  item_count : Int,
  flags : Int,
  status_buf : FixedArray[Byte],
) -> Array[(Int, Bytes)]? {
  if item_count < 0 ||
    item_count > @mt.MAX_CHUNK_SIZE ||
    payload_len < 0 ||
    payload_len > raw_buf.length() ||
    status_buf.length() < item_count {
    return None
  }
  if item_count == 0 {
    return if payload_len == 0 { Some([]) } else { None }
  }
  let rc = match op {
    EcdsaSecp256k1Cip49 =>
      ffi_sfj_pub_verify_ecdsa_k1_chunk(
        raw_buf, payload_len, item_count, 1, status_buf,
      )
    EcdsaSecp256k1Der =>
      ffi_sfj_pub_verify_ecdsa_k1_chunk(
        raw_buf, payload_len, item_count, 2, status_buf,
      )
    EcdsaP256Der =>
      ffi_sfj_pub_verify_ecdsa_p256_chunk(
        raw_buf, payload_len, item_count, status_buf,
      )
    Bip340SchnorrVerify | Bip340SchnorrBatchProbabilistic =>
      ffi_sfj_pub_verify_bip340_chunk(
        raw_buf,
        payload_len,
        item_count,
        effective_bip340_flags(op, flags),
        status_buf,
      )
    _ => return None
  }
  if rc != 0 {
    return None
  }
  let out : Array[(Int, Bytes)] = Array(capacity=item_count)
  for i = 0; i < item_count; i = i + 1 {
    let st = status_buf[i].to_int()
    if st == 254 {
      match slice_raw_chunk_item_at(raw_buf, payload_len, i) {
        Some(item) => out.push(eval_crypto_op_item(op, item))
        None => return None
      }
    } else {
      out.push(map_batch_status_to_verdict(op, st))
    }
  }
  Some(out)
}

///|
fn eval_chunk_crypto_accel(
  op : @mt.MtOpKind,
  items : Array[Bytes],
  flags : Int,
) -> Array[(Int, Bytes)] {
  let n = items.length()
  if n == 0 {
    return []
  }
  if n > @mt.MAX_CHUNK_SIZE {
    let out : Array[(Int, Bytes)] = Array(capacity=n)
    let mut start = 0
    while start < n {
      let rem = n - start
      let cnt = if rem < @mt.MAX_CHUNK_SIZE { rem } else { @mt.MAX_CHUNK_SIZE }
      let sub : Array[Bytes] = Array(capacity=cnt)
      for j = 0; j < cnt; j = j + 1 {
        sub.push(items[start + j])
      }
      let part = eval_chunk_crypto_accel(op, sub, flags)
      for j = 0; j < part.length(); j = j + 1 {
        out.push(part[j])
      }
      start = start + cnt
    }
    return out
  }
  let mut plen = 0
  for i = 0; i < n; i = i + 1 {
    let ilen = items[i].length()
    if ilen > @mt.MAX_FRAME_BYTES - plen - 4 {
      let fallback : Array[(Int, Bytes)] = Array(capacity=n)
      for k = 0; k < n; k = k + 1 {
        fallback.push(eval_crypto_op_item(op, items[k]))
      }
      return fallback
    }
    plen = plen + 4 + ilen
  }
  let mut pack = native_chunk_pack_buf.val
  if pack.length() < plen {
    pack = FixedArray::make(plen, b'\x00')
    native_chunk_pack_buf.val = pack
  }
  let mut pos = 0
  for i = 0; i < n; i = i + 1 {
    let item = items[i]
    let ilen = item.length()
    write_u32_le_fixed(pack, pos, ilen.reinterpret_as_uint())
    pos = pos + 4
    if ilen > 0 {
      pack.blit_from_bytes(pos, item, 0, ilen)
      pos = pos + ilen
    }
  }
  match
    eval_chunk_crypto_raw(op, pack, plen, n, flags, native_chunk_status_buf) {
    Some(res) => res
    None => eval_chunk_crypto_portable(op, items)
  }
}
