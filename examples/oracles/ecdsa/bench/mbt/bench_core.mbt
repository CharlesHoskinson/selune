///|
/// Shared frozen inputs, Wycheproof v1 corpus runners, RFC 6979 A.2.5 vector,
/// and dynamic cross-verifier for Silverfire across `native`, `wasm-gc`, `wasm`, and `js`.
/// Exact vectors from `examples/oracles/ecdsa/frozen-corpus.json` and pinned Wycheproof v1.

///|
fn must_hex(h : String) -> Bytes {
  try {
    @codec.hex_to_bytes(h)
  } catch {
    _ => abort("invalid pinned benchmark hex: " + h)
  }
}

///|
fn make_1kib_payload() -> Bytes {
  let buf = FixedArray::make(1024, b'\x00')
  for i = 0; i < 1024; i = i + 1 {
    buf[i] = ((i * 37 + 17) & 0xff).to_byte()
  }
  Bytes::from_array(buf)
}

///|
pub let input_32b : Bytes = must_hex(
  "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
)

///|
pub let input_1kib : Bytes = make_1kib_payload()

///|
pub let hmac_key_32b : Bytes = must_hex(
  "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
)

///|
pub let k1_priv_bytes : Bytes = must_hex(
  "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
)

///|
pub let k1_pub_comp : Bytes = must_hex(
  "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645",
)

///|
pub let k1_digest : Bytes = must_hex(
  "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
)

///|
pub let k1_der_sig : Bytes = must_hex(
  "30440220432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c80220530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab69",
)

///|
pub let k1_expected_r_hex : String = "432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c8"

///|
pub let k1_expected_s_low_hex : String = "530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab69"

///|
pub let p256_priv_bytes : Bytes = must_hex(
  "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
)

///|
pub let p256_pub_comp : Bytes = must_hex(
  "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
)

///|
pub let p256_digest : Bytes = must_hex(
  "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
)

///|
pub let p256_der_sig : Bytes = must_hex(
  "3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
)

///|
pub let p256_expected_r_hex : String = "f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d38367"

///|
pub let p256_expected_s_low_hex : String = "019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083"

///|
/// RFC 6979 Appendix A.2.5 (`P-256`, message `"sample"`).
pub let rfc6979_a25_digest : Bytes = must_hex(
  "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
)

///|
pub let rfc6979_a25_der_sig : Bytes = must_hex(
  "3046022100efd48b2aacb6a8fd1140dd9cd45e81d69d2c877b56aaf991c34d0ea84eaf3716022100f7cb1c942d657c41d436c7a1b6e29f65f3e900dbb9aff4064dc4ab2f843acda8",
)

///|
/// Exact 51-byte UTF-8 message for cross-implementation signing & cross-verification proof.
pub let matt_corallo_msg : Bytes = b"Matt Corallo likes ponies a little too much..... :)"

///|
pub let matt_corallo_digest : Bytes = @codec.sha256_bytes(matt_corallo_msg)

///|
fn first4_le_int(b : Bytes) -> Int {
  b[0].to_int() |
  (b[1].to_int() << 8) |
  (b[2].to_int() << 16) |
  (b[3].to_int() << 24)
}

///|
pub fn run_sha256_32b(iters : Int) -> Int {
  let mut acc = 0
  for i = 0; i < iters; i = i + 1 {
    let d = @codec.sha256_bytes(input_32b)
    acc = acc ^ first4_le_int(d) ^ i
  }
  acc
}

///|
pub fn run_sha256_1kib(iters : Int) -> Int {
  let mut acc = 0
  for i = 0; i < iters; i = i + 1 {
    let d = @codec.sha256_bytes(input_1kib)
    acc = acc ^ first4_le_int(d) ^ i
  }
  acc
}

///|
pub fn run_hmac_sha256_32b(iters : Int) -> Int {
  let mut acc = 0
  for i = 0; i < iters; i = i + 1 {
    let m = @codec.hmac_sha256_bytes(hmac_key_32b, input_32b)
    acc = acc ^ first4_le_int(m) ^ i
  }
  acc
}

///|
pub fn run_secp256k1_verify(iters : Int) -> Int {
  let mut valid_count = 0
  for _i = 0; _i < iters; _i = _i + 1 {
    let r = @ecdsa.verify_secp256k1_bitcoin_der(
      k1_pub_comp,
      k1_digest,
      k1_der_sig,
    )
    if !r.is_valid() {
      abort("secp256k1_verify failed on pinned frozen vector")
    }
    valid_count = valid_count + 1
  }
  valid_count
}

///|
pub fn run_p256_verify(iters : Int) -> Int {
  let mut valid_count = 0
  for _i = 0; _i < iters; _i = _i + 1 {
    let r = @ecdsa.verify_p256_der(p256_pub_comp, p256_digest, p256_der_sig)
    if !r.is_valid() {
      abort("p256_verify failed on pinned frozen vector")
    }
    valid_count = valid_count + 1
  }
  valid_count
}

///|
/// RFC 6979 Appendix A.2.5 (`P-256`, `"sample"`) verification benchmark kernel.
pub fn run_rfc6979_a25_p256_verify(iters : Int) -> Int {
  let mut valid_count = 0
  for _i = 0; _i < iters; _i = _i + 1 {
    let r = @ecdsa.verify_p256_der(
      p256_pub_comp,
      rfc6979_a25_digest,
      rfc6979_a25_der_sig,
    )
    if !r.is_valid() {
      abort("rfc6979_a25_p256_verify failed")
    }
    valid_count = valid_count + 1
  }
  valid_count
}

///|
/// Wycheproof v1 `ecdsa_secp256k1_sha256_bitcoin_test.json` — all 162 valid vectors.
pub fn run_wycheproof_k1_valid(reps : Int) -> Int {
  let mut passed = 0
  for _r = 0; _r < reps; _r = _r + 1 {
    for c in wp_k1_valid {
      if !@ecdsa.verify_secp256k1_bitcoin_der(c.pub_comp, c.digest, c.der).is_valid() {
        abort("wycheproof_k1_valid failed")
      }
      passed = passed + 1
    }
  }
  passed
}

///|
/// Wycheproof v1 `ecdsa_secp256k1_sha256_bitcoin_test.json` — ALL 464 valid+invalid vectors.
pub fn run_wycheproof_k1_all(reps : Int) -> Int {
  let mut matched = 0
  for _r = 0; _r < reps; _r = _r + 1 {
    for c in wp_k1_all {
      let ok = @ecdsa.verify_secp256k1_bitcoin_der(c.pub_comp, c.digest, c.der).is_valid()
      if ok == c.expected_valid {
        matched = matched + 1
      }
    }
  }
  matched
}

///|
/// Wycheproof v1 `ecdsa_secp256r1_sha256_test.json` — all 174 valid vectors.
pub fn run_wycheproof_p256_valid(reps : Int) -> Int {
  let mut passed = 0
  for _r = 0; _r < reps; _r = _r + 1 {
    for c in wp_p256_valid {
      if !@ecdsa.verify_p256_der(c.pub_comp, c.digest, c.der).is_valid() {
        abort("wycheproof_p256_valid failed")
      }
      passed = passed + 1
    }
  }
  passed
}

///|
/// Wycheproof v1 `ecdsa_secp256r1_sha256_test.json` — ALL 484 valid+invalid vectors.
pub fn run_wycheproof_p256_all(reps : Int) -> Int {
  let mut matched = 0
  for _r = 0; _r < reps; _r = _r + 1 {
    for c in wp_p256_all {
      let ok = @ecdsa.verify_p256_der(c.pub_comp, c.digest, c.der).is_valid()
      if ok == c.expected_valid {
        matched = matched + 1
      }
    }
  }
  matched
}

///|
/// Verify target signing capability (`0 = unsupported_custody_policy`, `1 = supported`).
pub fn target_sign_supported_flag(target_tag : Int) -> Int {
  let arch : @crypto_types.TargetArch = match target_tag {
    0 => Native
    1 => Wasm
    2 => WasmGc
    _ => Js
  }
  if @ecdsa.target_ecdsa_capability(arch).sign_supported {
    1
  } else {
    0
  }
}

///|
/// Staging-buffer cross-verifier so `wasm-gc`, `wasm`, and `js` can verify arbitrary external
/// signatures with pure `(Int) -> Int` ABI (zero WasmGC string/array marshaling overhead).
let xv_pub : Array[Byte] = []
let xv_dig : Array[Byte] = []
let xv_sig : Array[Byte] = []

///|
pub fn xverify_reset() -> Unit {
  xv_pub.clear()
  xv_dig.clear()
  xv_sig.clear()
}

///|
pub fn xverify_push_pub(b : Int) -> Unit {
  xv_pub.push((b & 0xff).to_byte())
}

///|
pub fn xverify_push_dig(b : Int) -> Unit {
  xv_dig.push((b & 0xff).to_byte())
}

///|
pub fn xverify_push_sig(b : Int) -> Unit {
  xv_sig.push((b & 0xff).to_byte())
}

///|
/// Run Silverfire verification on staged `(pub, dig, sig)`:
/// `profile_tag = 0` (`Secp256k1BitcoinDer`, strict low-S),
/// `profile_tag = 1` (`Secp256k1Der`, allow high-S),
/// `profile_tag = 2` (`P256Der`, allow high-S).
/// Returns `1` (Valid), `0` (InvalidSignature), or `-1` (MalformedInputError).
pub fn xverify_run(profile_tag : Int) -> Int {
  let pub_b = Bytes::from_array(xv_pub)
  let dig_b = Bytes::from_array(xv_dig)
  let sig_b = Bytes::from_array(xv_sig)
  let res = match profile_tag {
    0 => @ecdsa.verify_secp256k1_bitcoin_der(pub_b, dig_b, sig_b)
    1 => @ecdsa.verify_secp256k1_der(pub_b, dig_b, sig_b)
    _ => @ecdsa.verify_p256_der(pub_b, dig_b, sig_b)
  }
  match res.outcome {
    Valid => 1
    InvalidSignature => 0
    MalformedInputError => -1
  }
}

///|
/// Deterministic self-check returning XOR of the first 4 bytes of sha256_32b, sha256_1kib,
/// and hmac_sha256_32b after confirming both frozen ECDSA verifications succeed.
pub fn self_check_checksum() -> Int {
  let d1 = @codec.sha256_bytes(input_32b)
  let d2 = @codec.sha256_bytes(input_1kib)
  let m1 = @codec.hmac_sha256_bytes(hmac_key_32b, input_32b)
  let v1 = @ecdsa.verify_secp256k1_bitcoin_der(
    k1_pub_comp,
    k1_digest,
    k1_der_sig,
  )
  let v2 = @ecdsa.verify_p256_der(p256_pub_comp, p256_digest, p256_der_sig)
  let v3 = @ecdsa.verify_p256_der(
    p256_pub_comp,
    rfc6979_a25_digest,
    rfc6979_a25_der_sig,
  )
  if !v1.is_valid() || !v2.is_valid() || !v3.is_valid() {
    abort("benchmark self-check failed")
  }
  first4_le_int(d1) ^ first4_le_int(d2) ^ first4_le_int(m1)
}

///|
pub fn self_check_hexes() -> (String, String, String) {
  (
    @codec.sha256_hex(input_32b),
    @codec.sha256_hex(input_1kib),
    @codec.hmac_sha256_hex(hmac_key_32b, input_32b),
  )
}
