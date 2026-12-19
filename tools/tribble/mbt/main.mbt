///|
/// Tribble — Selune Multi-Layer Continuous Fuzzing Stack
/// Target 4 (`mbt_crypto_codec`): Seeded deterministic structure-aware and
/// byte-mutation fuzzer for `libs/crypto_codec` and `libs/silverfire_mt`.
///
/// Oracles:
///  - Zero panics/traps across all strict parsers.
///  - Strict accept => exact canonical round-trip identity (zero malleability):
///      * decode_ecdsa_der_strict / encode_ecdsa_der
///      * decode_ecdsa_p1363_exact / encode_ecdsa_p1363
///      * decode_sec1_pubkey_strict / encode_sec1_{compressed,uncompressed}
///      * decode_uvarint_exact / encode_uvarint
///      * utf8_decode_strict / utf8_encode_strict
///      * decode_canonical / encode_canonical
///      * decode_transcript / Transcript::frame
///      * silverfire_mt decode_header / decode_frame / decode_host_to_worker_frame
///        / decode_worker_to_host_frame
///  - Supports `--neg-control`: in-harness lenient DER shim accepting a
///    non-minimal leading 0x00 byte, which MUST trip the strict DER bijection
///    oracle immediately and exit non-zero.

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_read_file(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "tribble_read_file"

///|
#borrow(path_buf, data)
extern "c" fn ffi_write_file(
  path_buf : Bytes,
  path_len : Int,
  data : Bytes,
  data_len : Int,
) -> Int = "tribble_write_file"

///|
#borrow(dir_buf, out_buf)
extern "c" fn ffi_list_dir_files(
  dir_buf : Bytes,
  dir_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "tribble_list_dir_files"

///|
extern "c" fn ffi_now_ms() -> Int64 = "tribble_now_ms"

///|
extern "c" fn ffi_exit(code : Int) -> Unit = "tribble_exit"

///|
const MAX_INPUT_BYTES : Int = 65536

///|
fn str_to_utf8(s : String) -> Bytes {
  @utf8.encode(s)
}

///|
fn read_file_bytes(path : String) -> Bytes? {
  let pb = str_to_utf8(path)
  let buf = FixedArray::make(MAX_INPUT_BYTES, b'\x00')
  let n = ffi_read_file(pb, pb.length(), buf, MAX_INPUT_BYTES)
  if n < 0 {
    return None
  }
  let arr : Array[Byte] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    arr.push(buf[i])
  }
  Some(Bytes::from_array(arr))
}

///|
fn write_file_bytes(path : String, data : Bytes) -> Bool {
  let pb = str_to_utf8(path)
  ffi_write_file(pb, pb.length(), data, data.length()) == 0
}

///|
fn list_dir_files(dir : String) -> Array[String] {
  let db = str_to_utf8(dir)
  let cap = 262144
  let buf = FixedArray::make(cap, b'\x00')
  let n = ffi_list_dir_files(db, db.length(), buf, cap)
  let paths : Array[String] = []
  if n <= 0 {
    return paths
  }
  let mut start = 0
  for i = 0; i < n; i = i + 1 {
    if buf[i] == b'\n' {
      let len = i - start
      if len > 0 {
        let arr : Array[Byte] = Array(capacity=len)
        for j = start; j < i; j = j + 1 {
          arr.push(buf[j])
        }
        let s = @utf8.decode(Bytes::from_array(arr)) catch { _ => "" }
        if s.length() > 0 {
          paths.push(s)
        }
      }
      start = i + 1
    }
  }
  paths.sort()
  paths
}

///|
/// Deterministic xorshift64* PRNG
struct Rng {
  mut state : UInt64
}

///|
fn Rng::new(seed : UInt64) -> Rng {
  let init = if seed == 0UL { 0x9E37_79B9_7F4A_7C15UL } else { seed }
  { state: init }
}

///|
fn Rng::next_u64(self : Rng) -> UInt64 {
  let mut x = self.state
  x = x ^ (x >> 12)
  x = x ^ (x << 25)
  x = x ^ (x >> 27)
  self.state = x
  x * 0x2545_F491_4F6C_DD1DUL
}

///|
fn Rng::next_int(self : Rng, bound : Int) -> Int {
  if bound <= 1 {
    return 0
  }
  (self.next_u64() % bound.to_uint64()).to_int()
}

///|
fn Rng::next_byte(self : Rng) -> Byte {
  (self.next_u64() & 0xFFUL).to_int().to_byte()
}

///|
struct FuzzStats {
  mut total_execs : Int
  mut corpus_replayed : Int
  mut der_ok : Int
  mut p1363_ok : Int
  mut sec1_ok : Int
  mut uvarint_ok : Int
  mut utf8_ok : Int
  mut canonical_ok : Int
  mut transcript_ok : Int
  mut sfmt_ok : Int
}

///|
fn FuzzStats::new() -> FuzzStats {
  {
    total_execs: 0,
    corpus_replayed: 0,
    der_ok: 0,
    p1363_ok: 0,
    sec1_ok: 0,
    uvarint_ok: 0,
    utf8_ok: 0,
    canonical_ok: 0,
    transcript_ok: 0,
    sfmt_ok: 0,
  }
}

///|
fn slice_bytes(src : Bytes, start : Int, len : Int) -> Bytes {
  let out : Array[Byte] = Array(capacity=len)
  for i = 0; i < len; i = i + 1 {
    out.push(src[start + i])
  }
  Bytes::from_array(out)
}

///|
/// Negative-control lenient DER decoder shim: intentionally strips redundant
/// leading 0x00 bytes on ASN.1 INTEGER components instead of rejecting them.
/// Used ONLY when `--neg-control` is explicitly passed so the strict round-trip
/// oracle proves it catches DER malleability fail-closed.
fn lenient_der_decode_for_neg_control(der : Bytes) -> @codec.RawEcdsaSignature? {
  if der.length() < 8 || der[0] != b'\x30' {
    return None
  }
  let seq_len = der[1].to_int()
  if seq_len + 2 != der.length() {
    return None
  }
  let mut pos = 2
  fn read_lenient_int() -> Bytes? {
    if pos + 2 > der.length() || der[pos] != b'\x02' {
      return None
    }
    let ilen = der[pos + 1].to_int()
    pos = pos + 2
    if ilen <= 0 || pos + ilen > der.length() {
      return None
    }
    let mut s = pos
    let mut rem = ilen
    // BUG (intentional negative control): strip arbitrary leading 0x00 bytes!
    while rem > 1 && der[s] == b'\x00' {
      s = s + 1
      rem = rem - 1
    }
    pos = pos + ilen
    if rem > 32 {
      return None
    }
    let out = FixedArray::make(32, b'\x00')
    let mut nz = false
    for i = 0; i < rem; i = i + 1 {
      let b = der[s + i]
      if b != b'\x00' {
        nz = true
      }
      out[32 - rem + i] = b
    }
    if !nz {
      return None
    }
    let arr : Array[Byte] = Array(capacity=32)
    for i = 0; i < 32; i = i + 1 {
      arr.push(out[i])
    }
    Some(Bytes::from_array(arr))
  }

  let r = match read_lenient_int() {
    Some(v) => v
    None => return None
  }
  let s = match read_lenient_int() {
    Some(v) => v
    None => return None
  }
  if pos != der.length() {
    return None
  }
  Some({ r, s })
}

///|
fn check_der(
  payload : Bytes,
  neg_control : Bool,
  stats : FuzzStats,
) -> Result[Unit, String] {
  if neg_control {
    match lenient_der_decode_for_neg_control(payload) {
      Some(sig) => {
        let re = @codec.encode_ecdsa_der(sig) catch {
          e => return Err("neg_control DER re-encode failed: \{e.detail()}")
        }
        if re != payload {
          return Err(
            "STRICT_DER_MALLEABILITY_DETECTED: lenient decoder accepted non-canonical DER (input_len=\{payload.length()}, canonical_len=\{re.length()})",
          )
        }
        stats.der_ok = stats.der_ok + 1
      }
      None => ()
    }
    return Ok(())
  }
  let decoded : @codec.RawEcdsaSignature? = Some(
    @codec.decode_ecdsa_der_strict(payload),
  ) catch {
    _ => None
  }
  match decoded {
    Some(sig) => {
      stats.der_ok = stats.der_ok + 1
      let re = @codec.encode_ecdsa_der(sig) catch {
        e => return Err("encode_ecdsa_der failed on decoded sig: \{e.detail()}")
      }
      if re != payload {
        return Err("DER round-trip mismatch: encode(decode(x)) != x")
      }
      let p1363 = @codec.encode_ecdsa_p1363(sig) catch {
        e => return Err("encode_ecdsa_p1363 failed: \{e.detail()}")
      }
      let sig2 = @codec.decode_ecdsa_p1363_exact(p1363) catch {
        e => return Err("decode_ecdsa_p1363_exact failed: \{e.detail()}")
      }
      if sig2 != sig {
        return Err("DER -> P1363 round-trip mismatch")
      }
    }
    None => ()
  }
  Ok(())
}

///|
fn check_p1363(payload : Bytes, stats : FuzzStats) -> Result[Unit, String] {
  let decoded : @codec.RawEcdsaSignature? = Some(
    @codec.decode_ecdsa_p1363_exact(payload),
  ) catch {
    _ => None
  }
  match decoded {
    Some(sig) => {
      stats.p1363_ok = stats.p1363_ok + 1
      let re = @codec.encode_ecdsa_p1363(sig) catch {
        e => return Err("encode_ecdsa_p1363 failed: \{e.detail()}")
      }
      if re != payload {
        return Err("P1363 round-trip mismatch")
      }
      let der = @codec.encode_ecdsa_der(sig) catch {
        e => return Err("P1363 -> DER encode failed: \{e.detail()}")
      }
      let sig2 = @codec.decode_ecdsa_der_strict(der) catch {
        e => return Err("P1363 -> DER decode failed: \{e.detail()}")
      }
      if sig2 != sig {
        return Err("P1363 -> DER -> sig mismatch")
      }
    }
    None => ()
  }
  Ok(())
}

///|
fn check_sec1_curve(
  curve : @codec.Sec1Curve,
  payload : Bytes,
  stats : FuzzStats,
) -> Result[Unit, String] {
  let decoded : @codec.DecodedSec1Pubkey? = Some(
    @codec.decode_sec1_pubkey_strict(curve, payload),
  ) catch {
    _ => None
  }
  match decoded {
    Some(pk) => {
      stats.sec1_ok = stats.sec1_ok + 1
      let comp = @codec.encode_sec1_compressed(pk)
      let uncomp = @codec.encode_sec1_uncompressed(pk)
      let expected = if pk.was_compressed { comp } else { uncomp }
      if expected != payload {
        return Err("SEC1 pubkey round-trip mismatch")
      }
      let other = if pk.was_compressed { uncomp } else { comp }
      let pk2 = @codec.decode_sec1_pubkey_strict(curve, other) catch {
        e => return Err("SEC1 cross-format decode failed: \{e.detail()}")
      }
      if pk2.x != pk.x || pk2.y != pk.y {
        return Err("SEC1 compressed/uncompressed coordinate mismatch")
      }
    }
    None => ()
  }
  Ok(())
}

///|
fn check_uvarint(payload : Bytes, stats : FuzzStats) -> Result[Unit, String] {
  let decoded : UInt64? = Some(@codec.decode_uvarint_exact(payload)) catch {
    _ => None
  }
  match decoded {
    Some(v) => {
      stats.uvarint_ok = stats.uvarint_ok + 1
      let re = @codec.encode_uvarint(v)
      if re != payload {
        return Err("uvarint round-trip mismatch: non-minimal encoding accepted")
      }
    }
    None => ()
  }
  Ok(())
}

///|
fn check_utf8(payload : Bytes, stats : FuzzStats) -> Result[Unit, String] {
  let decoded : String? = Some(@codec.utf8_decode_strict(payload)) catch {
    _ => None
  }
  match decoded {
    Some(s) => {
      stats.utf8_ok = stats.utf8_ok + 1
      let re = @codec.utf8_encode_strict(s) catch {
        e => return Err("utf8_encode_strict failed on decoded string: \{e.detail()}")
      }
      if re != payload {
        return Err("UTF-8 round-trip mismatch")
      }
    }
    None => ()
  }
  Ok(())
}

///|
fn check_canonical(payload : Bytes, stats : FuzzStats) -> Result[Unit, String] {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let decoded : @codec.CanonicalValue? = Some(
    @codec.decode_canonical(payload, ceiling~),
  ) catch {
    _ => None
  }
  match decoded {
    Some(v) => {
      stats.canonical_ok = stats.canonical_ok + 1
      let re = @codec.encode_canonical(v, ceiling~) catch {
        e => return Err("encode_canonical failed on decoded value: \{e.detail()}")
      }
      if re != payload {
        return Err("CanonicalValue round-trip mismatch")
      }
    }
    None => ()
  }
  Ok(())
}

///|
fn check_transcript(payload : Bytes, stats : FuzzStats) -> Result[Unit, String] {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let decoded : @codec.Transcript? = Some(
    @codec.decode_transcript(payload, ceiling~),
  ) catch {
    _ => None
  }
  match decoded {
    Some(tr) => {
      stats.transcript_ok = stats.transcript_ok + 1
      let re = tr.frame(ceiling~) catch {
        e => return Err("Transcript::frame failed on decoded transcript: \{e.detail()}")
      }
      if re != payload {
        return Err("Transcript round-trip mismatch")
      }
    }
    None => ()
  }
  Ok(())
}

///|
fn check_sfmt(payload : Bytes, stats : FuzzStats) -> Result[Unit, String] {
  match @sfmt.decode_header(payload) {
    Ok(hdr) => {
      if hdr.payload_len < 0 || hdr.item_count < 0 || hdr.start_slot < 0 {
        return Err("SFMT decode_header accepted negative bounds")
      }
      match @sfmt.decode_frame(payload) {
        Ok(frame) => {
          stats.sfmt_ok = stats.sfmt_ok + 1
          match
            @sfmt.encode_frame(
              frame.header.msg_type,
              frame.header.epoch,
              frame.header.op_kind,
              frame.header.start_slot,
              frame.header.item_count,
              frame.payload,
            ) {
            Ok(re) =>
              if re != payload {
                return Err("SFMT decode_frame/encode_frame round-trip mismatch")
              }
            Err(_) => return Err("SFMT encode_frame failed on decoded frame")
          }
        }
        Err(_) => ()
      }
    }
    Err(_) => ()
  }

  match @sfmt.decode_host_to_worker_frame(payload) {
    Ok(msg) => {
      stats.sfmt_ok = stats.sfmt_ok + 1
      match msg {
        @sfmt.HostToWorkerMsg::ChunkReq(op~, items~, ..) =>
          if items.length() <= 16 {
            let verdicts = @sfmt.eval_op_chunk(op, items)
            if verdicts.length() != items.length() {
              return Err("SFMT eval_op_chunk arity mismatch")
            }
            for j = 0; j < verdicts.length(); j = j + 1 {
              if verdicts[j].0 == @sfmt.VERDICT_NOT_LINKED_YET {
                return Err(
                  "SFMT domain opcode unexpectedly unlinked in tribble",
                )
              }
            }
          }
        _ => ()
      }
      match @sfmt.encode_host_to_worker_msg(msg) {
        Ok(re) =>
          match @sfmt.decode_host_to_worker_frame(re) {
            Ok(msg2) =>
              match @sfmt.encode_host_to_worker_msg(msg2) {
                Ok(re2) =>
                  if re2 != re {
                    return Err("SFMT HostToWorker re-encode non-idempotent")
                  }
                Err(_) => return Err("SFMT HostToWorker second encode failed")
              }
            Err(_) => return Err("SFMT HostToWorker re-decode failed")
          }
        Err(_) => return Err("SFMT encode_host_to_worker_msg failed")
      }
    }
    Err(_) => ()
  }

  match @sfmt.decode_worker_to_host_frame(payload) {
    Ok(msg) => {
      stats.sfmt_ok = stats.sfmt_ok + 1
      match @sfmt.encode_worker_to_host_msg(msg) {
        Ok(re) =>
          match @sfmt.decode_worker_to_host_frame(re) {
            Ok(msg2) =>
              match @sfmt.encode_worker_to_host_msg(msg2) {
                Ok(re2) =>
                  if re2 != re {
                    return Err("SFMT WorkerToHost re-encode non-idempotent")
                  }
                Err(_) => return Err("SFMT WorkerToHost second encode failed")
              }
            Err(_) => return Err("SFMT WorkerToHost re-decode failed")
          }
        Err(_) => return Err("SFMT encode_worker_to_host_msg failed")
      }
    }
    Err(_) => ()
  }

  // Also verify ct_eq_bytes from crypto_core stays consistent with payload equality
  if !@ccore.ct_eq_bytes(payload, payload).to_bool() {
    return Err("crypto_core ct_eq_bytes reflexivity failed")
  }
  Ok(())
}

///|
fn eval_input(
  input : Bytes,
  neg_control : Bool,
  stats : FuzzStats,
) -> Result[Unit, String] {
  stats.total_execs = stats.total_execs + 1
  if input.length() == 0 {
    return Ok(())
  }
  let tag = input[0].to_int() % 8
  let payload = slice_bytes(input, 1, input.length() - 1)
  match tag {
    0 => check_der(payload, neg_control, stats)
    1 => check_p1363(payload, stats)
    2 => {
      match check_sec1_curve(@codec.Sec1Curve::Secp256k1, payload, stats) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      check_sec1_curve(@codec.Sec1Curve::P256, payload, stats)
    }
    3 => check_uvarint(payload, stats)
    4 => check_utf8(payload, stats)
    5 => check_canonical(payload, stats)
    6 => check_transcript(payload, stats)
    _ => check_sfmt(payload, stats)
  }
}

///|
fn gen_structured_case(rng : Rng) -> Bytes {
  let tag = rng.next_int(8)
  let out : Array[Byte] = [tag.to_byte()]
  match tag {
    0 => {
      // Structure-aware ECDSA DER (valid and near-valid mutations)
      let r_len = 1 + rng.next_int(34)
      let s_len = 1 + rng.next_int(34)
      let seq_len = 2 + r_len + 2 + s_len
      out.push(b'\x30')
      out.push((seq_len & 0xFF).to_byte())
      out.push(b'\x02')
      out.push((r_len & 0xFF).to_byte())
      for i = 0; i < r_len; i = i + 1 {
        let b = if i == 0 && rng.next_int(3) == 0 {
          b'\x00'
        } else if i == 0 && rng.next_int(2) == 0 {
          (rng.next_byte().to_int() & 0x7F).to_byte()
        } else {
          rng.next_byte()
        }
        out.push(b)
      }
      out.push(b'\x02')
      out.push((s_len & 0xFF).to_byte())
      for i = 0; i < s_len; i = i + 1 {
        let b = if i == 0 && rng.next_int(3) == 0 {
          b'\x00'
        } else if i == 0 && rng.next_int(2) == 0 {
          (rng.next_byte().to_int() & 0x7F).to_byte()
        } else {
          rng.next_byte()
        }
        out.push(b)
      }
    }
    1 => {
      // P1363 64-byte (or near-64) signature
      let len = match rng.next_int(4) {
        0 => 64
        1 => 64
        2 => 63
        _ => 65
      }
      for i = 0; i < len; i = i + 1 {
        let _ = i
        out.push(rng.next_byte())
      }
    }
    2 => {
      // SEC1 pubkey compressed/uncompressed/hybrid/infinity probes
      let pfx = match rng.next_int(6) {
        0 => b'\x02'
        1 => b'\x03'
        2 => b'\x04'
        3 => b'\x00'
        4 => b'\x06'
        _ => rng.next_byte()
      }
      out.push(pfx)
      let body_len = if pfx == b'\x04' || pfx == b'\x06' { 64 } else { 32 }
      for i = 0; i < body_len; i = i + 1 {
        let _ = i
        out.push(rng.next_byte())
      }
    }
    3 => {
      // uvarint (either valid encoded or continuation-bit edge case)
      if rng.next_int(2) == 0 {
        let v = rng.next_u64()
        let enc = @codec.encode_uvarint(v)
        for i = 0; i < enc.length(); i = i + 1 {
          out.push(enc[i])
        }
      } else {
        let n = 1 + rng.next_int(12)
        for i = 0; i < n; i = i + 1 {
          let b = rng.next_byte()
          if i + 1 < n {
            out.push((b.to_int() | 0x80).to_byte())
          } else {
            out.push(b)
          }
        }
      }
    }
    4 => {
      // UTF-8 mix of valid ASCII/multibyte and invalid overlong/surrogate bytes
      let n = rng.next_int(48)
      for i = 0; i < n; i = i + 1 {
        let _ = i
        let choice = rng.next_int(5)
        if choice < 3 {
          out.push((0x20 + rng.next_int(95)).to_byte())
        } else {
          out.push(rng.next_byte())
        }
      }
    }
    5 => {
      // CanonicalValue bytes (prefix tags 0..8)
      let n = 1 + rng.next_int(40)
      out.push(rng.next_int(10).to_byte())
      for i = 1; i < n; i = i + 1 {
        let _ = i
        out.push(rng.next_byte())
      }
    }
    6 => {
      // Transcript with real domain magic or mutated header
      if rng.next_int(2) == 0 {
        let hdr : @ct.TranscriptHeader = {
          protocol_id: "selune.fuzz",
          version: 1,
          suite: @ct.CryptoSuite::Sha256,
          role: "prover",
          message_type: "msg",
        }
        let tr = @codec.Transcript::new(hdr)
        let n = rng.next_int(16)
        let p : Array[Byte] = Array(capacity=n)
        for i = 0; i < n; i = i + 1 {
          let _ = i
          p.push(rng.next_byte())
        }
        tr.append_bytes("f0", Bytes::from_array(p))
        let framed = tr.frame() catch { _ => b"" }
        for i = 0; i < framed.length(); i = i + 1 {
          out.push(framed[i])
        }
      } else {
        let n = rng.next_int(64)
        for i = 0; i < n; i = i + 1 {
          let _ = i
          out.push(rng.next_byte())
        }
      }
    }
    _ => {
      // SFMT 32-byte header with valid magic + fuzzed fields & payload
      out.push(b'\x54')
      out.push(b'\x4d')
      out.push(b'\x46')
      out.push(b'\x53')
      out.push(b'\x01')
      out.push(b'\x00')
      let msg_t = 1 + rng.next_int(6)
      out.push(msg_t.to_byte())
      out.push(b'\x00')
      for i = 0; i < 8; i = i + 1 {
        let _ = i
        out.push(rng.next_byte())
      }
      let op_k = rng.next_int(9)
      out.push(op_k.to_byte())
      out.push(b'\x00')
      out.push(b'\x00')
      out.push(b'\x00')
      // start_slot = 0, item_count = 0..2
      for i = 0; i < 4; i = i + 1 {
        let _ = i
        out.push(b'\x00')
      }
      let items = rng.next_int(3)
      out.push(items.to_byte())
      out.push(b'\x00')
      out.push(b'\x00')
      out.push(b'\x00')
      let plen = rng.next_int(32)
      out.push(plen.to_byte())
      out.push(b'\x00')
      out.push(b'\x00')
      out.push(b'\x00')
      for i = 0; i < plen; i = i + 1 {
        let _ = i
        out.push(rng.next_byte())
      }
    }
  }
  Bytes::from_array(out)
}

///|
fn mutate_bytes(base : Bytes, rng : Rng) -> Bytes {
  let buf : Array[Byte] = Array(capacity=base.length() + 16)
  for i = 0; i < base.length(); i = i + 1 {
    buf.push(base[i])
  }
  if buf.length() == 0 {
    buf.push(rng.next_int(8).to_byte())
  }
  let interesting : Array[Byte] = [
    b'\x00', b'\x01', b'\x02', b'\x03', b'\x04', b'\x30', b'\x7f', b'\x80',
    b'\xfe', b'\xff',
  ]
  let rounds = 1 + rng.next_int(4)
  for r = 0; r < rounds; r = r + 1 {
    let _ = r
    let kind = rng.next_int(6)
    let len = buf.length()
    match kind {
      0 =>
        // Flip single bit (preserve tag byte 75% of the time)
        if len > 1 {
          let idx = if rng.next_int(4) == 0 { 0 } else { 1 + rng.next_int(len - 1) }
          let bit = 1 << rng.next_int(8)
          buf[idx] = (buf[idx].to_int() ^ bit).to_byte()
        }
      1 =>
        // Overwrite with interesting boundary byte
        if len > 1 {
          let idx = 1 + rng.next_int(len - 1)
          buf[idx] = interesting[rng.next_int(interesting.length())]
        }
      2 =>
        // Arithmetic delta (+/- 1..4)
        if len > 1 {
          let idx = 1 + rng.next_int(len - 1)
          let delta = rng.next_int(9) - 4
          buf[idx] = ((buf[idx].to_int() + delta) & 0xFF).to_byte()
        }
      3 =>
        // Insert a byte
        if len < 512 {
          buf.push(interesting[rng.next_int(interesting.length())])
        }
      4 =>
        // Truncate tail
        if len > 2 {
          let _ = buf.pop()
        }
      _ =>
        // Append small random chunk
        if len < 480 {
          let add = 1 + rng.next_int(8)
          for j = 0; j < add; j = j + 1 {
            let _ = j
            buf.push(rng.next_byte())
          }
        }
    }
  }
  Bytes::from_array(buf)
}

///|
fn parse_u64_dec(s : String) -> UInt64 {
  let mut acc : UInt64 = 0UL
  let units = s.code_units()
  for i = 0; i < units.length(); i = i + 1 {
    let c = units[i].to_int()
    if c >= 48 && c <= 57 {
      acc = acc * 10UL + (c - 48).to_uint64()
    }
  }
  acc
}

///|
fn parse_int_dec(s : String) -> Int {
  parse_u64_dec(s).to_int()
}

///|
fn minimize_failing_input(orig : Bytes, neg_control : Bool) -> Bytes {
  let mut best = orig
  let stats = FuzzStats::new()
  // Greedy byte deletion while preserving failure
  let mut improved = true
  while improved && best.length() > 2 {
    improved = false
    for i = best.length() - 1; i >= 1; i = i - 1 {
      let cand : Array[Byte] = Array(capacity=best.length() - 1)
      for j = 0; j < best.length(); j = j + 1 {
        if j != i {
          cand.push(best[j])
        }
      }
      let cand_b = Bytes::from_array(cand)
      match eval_input(cand_b, neg_control, stats) {
        Err(_) => {
          best = cand_b
          improved = true
          break
        }
        Ok(_) => ()
      }
    }
  }
  best
}

///|
fn save_crash(artifact_dir : String, data : Bytes, seed : UInt64, iter : Int) -> String {
  if artifact_dir.length() == 0 {
    return ""
  }
  let path = "\{artifact_dir}/crash-mbt-\{seed}-\{iter}.bin"
  if write_file_bytes(path, data) {
    path
  } else {
    ""
  }
}

///|
fn main {
  let args = @env.args()
  let mut seed : UInt64 = 1UL
  let mut runs : Int = 2000
  let mut seconds : Int = 0
  let mut neg_control = false
  let mut json_out = false
  let mut repro_path = ""
  let mut minimize_path = ""
  let mut out_path = ""
  let mut artifact_dir = ""
  let corpus_dirs : Array[String] = []

  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--seed" && i + 1 < args.length() {
      seed = parse_u64_dec(args[i + 1])
      i = i + 2
    } else if a == "--runs" && i + 1 < args.length() {
      runs = parse_int_dec(args[i + 1])
      i = i + 2
    } else if a == "--seconds" && i + 1 < args.length() {
      seconds = parse_int_dec(args[i + 1])
      i = i + 2
    } else if a == "--corpus-dir" && i + 1 < args.length() {
      corpus_dirs.push(args[i + 1])
      i = i + 2
    } else if a == "--repro" && i + 1 < args.length() {
      repro_path = args[i + 1]
      i = i + 2
    } else if a == "--minimize" && i + 1 < args.length() {
      minimize_path = args[i + 1]
      i = i + 2
    } else if a == "--out" && i + 1 < args.length() {
      out_path = args[i + 1]
      i = i + 2
    } else if a == "--artifact-dir" && i + 1 < args.length() {
      artifact_dir = args[i + 1]
      i = i + 2
    } else if a == "--neg-control" {
      neg_control = true
      i = i + 1
    } else if a == "--json" {
      json_out = true
      i = i + 1
    } else {
      println("unknown flag: \{a}")
      ffi_exit(2)
    }
  }

  match @mt_crypto.register_crypto_domain_ops() {
    Ok(_) => ()
    Err(e) => {
      println("ERROR: failed to register silverfire_mt_crypto domain ops: \{e}")
      ffi_exit(2)
    }
  }

  let stats = FuzzStats::new()

  // Mode 1: Repro single input file
  if repro_path.length() > 0 {
    match read_file_bytes(repro_path) {
      None => {
        println("ERROR: unable to read repro file: \{repro_path}")
        ffi_exit(2)
      }
      Some(data) =>
        match eval_input(data, neg_control, stats) {
          Ok(_) => {
            println("REPRO OK: \{repro_path} (\{data.length()} bytes)")
            ffi_exit(0)
          }
          Err(msg) => {
            println("REPRO FAIL: \{repro_path}: \{msg}")
            ffi_exit(1)
          }
        }
    }
  }

  // Mode 2: Minimize failing input file
  if minimize_path.length() > 0 {
    match read_file_bytes(minimize_path) {
      None => {
        println("ERROR: unable to read input to minimize: \{minimize_path}")
        ffi_exit(2)
      }
      Some(data) => {
        match eval_input(data, neg_control, stats) {
          Ok(_) => {
            println("ERROR: input does not fail; nothing to minimize")
            ffi_exit(2)
          }
          Err(_) => ()
        }
        let min_b = minimize_failing_input(data, neg_control)
        if out_path.length() > 0 {
          if !write_file_bytes(out_path, min_b) {
            println("ERROR: failed to write minimized file: \{out_path}")
            ffi_exit(2)
          }
        }
        println(
          "MINIMIZED: \{data.length()} -> \{min_b.length()} bytes (out=\{out_path})",
        )
        ffi_exit(0)
      }
    }
  }

  // Mode 3: Corpus replay + seeded fuzzing
  let t0 = ffi_now_ms()
  let corpus : Array[Bytes] = []
  for d = 0; d < corpus_dirs.length(); d = d + 1 {
    let files = list_dir_files(corpus_dirs[d])
    for f = 0; f < files.length(); f = f + 1 {
      match read_file_bytes(files[f]) {
        Some(data) => {
          corpus.push(data)
          stats.corpus_replayed = stats.corpus_replayed + 1
          match eval_input(data, neg_control, stats) {
            Ok(_) => ()
            Err(msg) => {
              let saved = save_crash(artifact_dir, data, seed, 0)
              println(
                "CRASH_ON_CORPUS file=\{files[f]} saved=\{saved} reason=\{msg}",
              )
              ffi_exit(1)
            }
          }
        }
        None => ()
      }
    }
  }

  // In --neg-control mode, also seed an explicit non-minimal leading-0x00 DER
  // vector (tag=0, 30 07 02 02 00 01 02 01 01) if corpus had none, guaranteeing
  // immediate deterministic detection even with empty corpus.
  if neg_control {
    let bad_der = Bytes::from_array([
      b'\x00', b'\x30', b'\x07', b'\x02', b'\x02', b'\x00', b'\x01', b'\x02',
      b'\x01', b'\x01',
    ])
    match eval_input(bad_der, true, stats) {
      Ok(_) => ()
      Err(msg) => {
        let saved = save_crash(artifact_dir, bad_der, seed, 0)
        println("NEG_CONTROL_CAUGHT saved=\{saved} reason=\{msg}")
        ffi_exit(1)
      }
    }
  }

  let rng = Rng::new(seed)
  let deadline_ms : Int64 = if seconds > 0 {
    t0 + seconds.to_int64() * 1000L
  } else {
    0L
  }

  let mut iter = 0
  while true {
    if seconds > 0 {
      if (iter & 63) == 0 && ffi_now_ms() >= deadline_ms {
        break
      }
    } else if iter >= runs {
      break
    }
    let cand = if corpus.length() > 0 && rng.next_int(2) == 0 {
      mutate_bytes(corpus[rng.next_int(corpus.length())], rng)
    } else {
      gen_structured_case(rng)
    }
    match eval_input(cand, neg_control, stats) {
      Ok(_) => ()
      Err(msg) => {
        let saved = save_crash(artifact_dir, cand, seed, iter)
        println(
          "CRASH iter=\{iter} seed=\{seed} saved=\{saved} reason=\{msg}",
        )
        ffi_exit(1)
      }
    }
    iter = iter + 1
  }

  let elapsed = ffi_now_ms() - t0
  if json_out {
    println(
      "{\"target\":\"mbt_crypto_codec\",\"status\":\"pass\",\"seed\":\{seed},\"runs\":\{iter},\"total_execs\":\{stats.total_execs},\"corpus_replayed\":\{stats.corpus_replayed},\"accepted\":{\"der\":\{stats.der_ok},\"p1363\":\{stats.p1363_ok},\"sec1\":\{stats.sec1_ok},\"uvarint\":\{stats.uvarint_ok},\"utf8\":\{stats.utf8_ok},\"canonical\":\{stats.canonical_ok},\"transcript\":\{stats.transcript_ok},\"sfmt\":\{stats.sfmt_ok}},\"elapsed_ms\":\{elapsed}}",
    )
  } else {
    println(
      "mbt_crypto_codec: PASS runs=\{iter} total_execs=\{stats.total_execs} corpus=\{stats.corpus_replayed} accepted(der=\{stats.der_ok},p1363=\{stats.p1363_ok},sec1=\{stats.sec1_ok},uvarint=\{stats.uvarint_ok},utf8=\{stats.utf8_ok},canon=\{stats.canonical_ok},tr=\{stats.transcript_ok},sfmt=\{stats.sfmt_ok}) elapsed_ms=\{elapsed}",
    )
  }
}
