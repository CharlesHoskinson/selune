///|
/// Behaviour-preservation tests for Ed25519. This file uses only functions
/// that exist with the same meaning in the 16-limb implementation that
/// preceded the radix-2^25.5 field layer, so the same file runs on both. The
/// expected digest in the transcript test was recorded from that earlier
/// implementation (commit 80615d23).

///|
/// Deterministic test bytes: the first 32 bytes of `SHA-512(tag || n)`.
fn wb_rand32(tag : Bytes, n : Int) -> Bytes {
  let ctr : FixedArray[Byte] = [
    (n & 0xff).to_byte(),
    ((n >> 8) & 0xff).to_byte(),
    ((n >> 16) & 0xff).to_byte(),
    ((n >> 24) & 0xff).to_byte(),
  ]
  ed_slice_bytes(
    sha512_bytes(ed_concat_bytes([tag, Bytes::from_array(ctr)])),
    0,
    32,
  )
}

///|
fn wb_flip_bit(b : Bytes, bit : Int) -> Bytes {
  let out : FixedArray[Byte] = FixedArray::make(b.length(), b'\x00')
  for i = 0; i < b.length(); i = i + 1 {
    out[i] = b[i]
  }
  out[bit / 8] = (out[bit / 8].to_int() ^ (1 << (bit & 7))).to_byte()
  Bytes::from_array(out)
}

///|
fn wb_verdict(r : Result[Unit, String]) -> String {
  match r {
    Ok(_) => "OK"
    Err(e) => e
  }
}

///|
/// A signature for the secret scalar `a` and the nonce `r`, bound to the public
/// key bytes `pk`, with `R = [r]B + torsion`. With a `torsion` point that is not
/// the identity, or with a `pk` that has a torsion component, the result is a
/// signature that only a cofactored verification accepts each time.
fn wb_sign_raw(
  a : Bytes,
  r : Bytes,
  pk : Bytes,
  msg : Bytes,
  torsion : EdPoint?,
) -> Bytes {
  let mut r_point = point_scalar_mult(point_base(), r)
  if torsion is Some(t) {
    r_point = point_add(r_point, t)
  }
  let cap_r = point_encode(r_point)
  let k = scalar_reduce64(sha512_bytes(ed_concat_bytes([cap_r, pk, msg])))
  let acc = FixedArray::make(64, 0L)
  for i = 0; i < 32; i = i + 1 {
    acc[i] = r[i].to_int64()
  }
  for i = 0; i < 32; i = i + 1 {
    let ki = k[i].to_int64()
    for j = 0; j < 32; j = j + 1 {
      acc[i + j] = acc[i + j] + ki * a[j].to_int64()
    }
  }
  ed_concat_bytes([cap_r, mod_l(acc)])
}

///|
/// The 8 points of small order, as canonical encodings.
let wb_small_order_hex : Array[String] = [
  "0100000000000000000000000000000000000000000000000000000000000000", "ecffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f",
  "0000000000000000000000000000000000000000000000000000000000000000", "0000000000000000000000000000000000000000000000000000000000000080",
  "26e8958fc2b227b045c3f489f2ef98f0d5dfac05d3c63339b13802886d53fc05", "26e8958fc2b227b045c3f489f2ef98f0d5dfac05d3c63339b13802886d53fc85",
  "c7176a703d4dd84fba3c0b760d10670f2a2053fa2c39ccc64ec7fd7792ac037a", "c7176a703d4dd84fba3c0b760d10670f2a2053fa2c39ccc64ec7fd7792ac03fa",
]

///|
test "ed25519 verify: each edge encoding gives its exact refusal, as public key and as R" {
  let seed = wb_rand32(b"edge-seed", 0)
  let pk = ed25519_public_key_from_seed(seed).unwrap()
  let sig = ed25519_sign(seed, b"m").unwrap()
  let s = ed_slice_bytes(sig, 32, 32)
  let as_key = fn(h : String) {
    wb_verdict(
      ed25519_verify_strict(hex_to_bytes_strict(h).unwrap(), b"m", sig),
    )
  }
  let as_r = fn(h : String) {
    wb_verdict(
      ed25519_verify_strict(
        pk,
        b"m",
        ed_concat_bytes([hex_to_bytes_strict(h).unwrap(), s]),
      ),
    )
  }
  for h in wb_small_order_hex {
    assert_eq(as_key(h), "small-order Ed25519 public key rejected")
    assert_eq(as_r(h), "small-order Ed25519 signature point R rejected")
    assert_true(
      ed25519_validate_public_key(hex_to_bytes_strict(h).unwrap()) is Err(_),
    )
  }
  // y = p, p + 1 and 2^255 - 1, each with and without the sign bit.
  let non_canonical = [
    "edffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f", "edffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
    "eeffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f", "eeffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
    "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f", "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
  ]
  for h in non_canonical {
    assert_eq(as_key(h), "non-canonical Ed25519 y coordinate >= p")
    assert_eq(as_r(h), "non-canonical Ed25519 y coordinate >= p")
  }
  // x = 0 with the sign bit set, for y = 1 and y = -1.
  let negative_zero = [
    "0100000000000000000000000000000000000000000000000000000000000080", "ecffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
  ]
  for h in negative_zero {
    assert_eq(as_key(h), "non-canonical Ed25519 negative zero x")
    assert_eq(as_r(h), "non-canonical Ed25519 negative zero x")
  }
  // y = 2 is not the y coordinate of a curve point.
  let off_curve = "0200000000000000000000000000000000000000000000000000000000000000"
  assert_eq(as_key(off_curve), "Ed25519 point not on curve")
  assert_eq(as_r(off_curve), "Ed25519 point not on curve")
  // Valid points of large order that are not the signer's: y = 3, B and -B.
  let wrong_points = [
    "0300000000000000000000000000000000000000000000000000000000000000", "5866666666666666666666666666666666666666666666666666666666666666",
    "58666666666666666666666666666666666666666666666666666666666666e6",
  ]
  for h in wrong_points {
    assert_eq(as_key(h), "Ed25519 signature verification failed")
    assert_eq(as_r(h), "Ed25519 signature verification failed")
  }
  assert_eq(wb_verdict(ed25519_verify_strict(pk, b"m", sig)), "OK")
}

///|
test "ed25519 verify: no cofactor multiplication for mixed-order public keys and R" {
  let torsion : Array[EdPoint] = []
  for h in wb_small_order_hex {
    torsion.push(point_decode_strict(hex_to_bytes_strict(h).unwrap()).unwrap())
  }
  let mut key_ok = 0
  let mut key_total = 0
  let mut r_ok = 0
  let mut r_total = 0
  for n = 0; n < 3; n = n + 1 {
    let h = sha512_bytes(wb_rand32(b"mixed-seed", n))
    let a = clamp_scalar(h)
    let prefix = ed_slice_bytes(h, 32, 32)
    let a_point = point_scalar_mult(point_base(), a)
    let pk_pure = point_encode(a_point)
    for ti = 0; ti < 8; ti = ti + 1 {
      let pk_mixed = point_encode(point_add(a_point, torsion[ti]))
      for m = 0; m < 4; m = m + 1 {
        let msg = wb_rand32(b"mixed-msg", n * 100 + ti * 10 + m)
        let r = scalar_reduce64(sha512_bytes(ed_concat_bytes([prefix, msg])))
        // The public key has the torsion component torsion[ti]. The clamped
        // scalar is a multiple of 8, so [S]B has none: the equation holds only
        // if [k]torsion[ti] is the identity.
        let sig_key = wb_sign_raw(a, r, pk_mixed, msg, None)
        let got_key = ed25519_verify_strict(pk_mixed, msg, sig_key) is Ok(_)
        // R has the torsion component torsion[ti], which nothing cancels.
        let sig_r = wb_sign_raw(a, r, pk_pure, msg, Some(torsion[ti]))
        let got_r = ed25519_verify_strict(pk_pure, msg, sig_r) is Ok(_)
        if ti == 0 {
          // torsion[0] is the identity: these are honest signatures.
          assert_true(got_key)
          assert_true(got_r)
        } else {
          key_total = key_total + 1
          r_total = r_total + 1
          if got_key {
            key_ok = key_ok + 1
          }
          if got_r {
            r_ok = r_ok + 1
          }
        }
      }
    }
  }
  // A cofactored verification accepts all of these. This one refuses each
  // signature with torsion in R, and refuses a mixed-order key unless k
  // cancels the torsion, which occurs for a fraction of the messages.
  assert_eq(r_ok, 0)
  assert_eq(r_total, 84)
  assert_true(key_ok > 0)
  assert_true(key_ok < key_total)
}

///|
test "ed25519: transcript of keys, signatures, verdicts and point operations equals the recorded digest" {
  let mut transcript = sha512_bytes(b"ed25519-transcript-v1")
  let record = fn(label : Bytes, value : Bytes) {
    transcript = sha512_bytes(ed_concat_bytes([transcript, label, value]))
  }
  let verdict = fn(r : Result[Unit, String]) { @utf8.encode(wb_verdict(r)) }
  // 1. Honest keys and signatures, then one flipped bit in A, R or S.
  for n = 0; n < 40; n = n + 1 {
    let seed = wb_rand32(b"t-seed", n)
    let msg = ed_slice_bytes(wb_rand32(b"t-msg", n), 0, n % 33)
    let pk = ed25519_public_key_from_seed(seed).unwrap()
    let sig = ed25519_sign(seed, msg).unwrap()
    record(b"pk", pk)
    record(b"sig", sig)
    record(b"honest", verdict(ed25519_verify_strict(pk, msg, sig)))
    for j = 0; j < 4; j = j + 1 {
      let r = wb_rand32(b"t-flip", n * 16 + j)
      let bit = (r[0].to_int() | (r[1].to_int() << 8)) % 256
      record(
        b"flip-r",
        verdict(ed25519_verify_strict(pk, msg, wb_flip_bit(sig, bit))),
      )
      record(
        b"flip-s",
        verdict(ed25519_verify_strict(pk, msg, wb_flip_bit(sig, 256 + bit))),
      )
      record(
        b"flip-a",
        verdict(ed25519_verify_strict(wb_flip_bit(pk, bit), msg, sig)),
      )
    }
  }
  // 2. Random 32-byte strings as a public key, as R, and as a point.
  let seed0 = wb_rand32(b"t-seed", 0)
  let pk0 = ed25519_public_key_from_seed(seed0).unwrap()
  let sig0 = ed25519_sign(seed0, b"m").unwrap()
  let s0 = ed_slice_bytes(sig0, 32, 32)
  for n = 0; n < 200; n = n + 1 {
    let b = wb_rand32(b"t-point", n)
    record(b"validate", verdict(ed25519_validate_public_key(b)))
    record(b"as-a", verdict(ed25519_verify_strict(b, b"m", sig0)))
    record(
      b"as-r",
      verdict(ed25519_verify_strict(pk0, b"m", ed_concat_bytes([b, s0]))),
    )
    match point_decode_strict(b) {
      Ok(p) => {
        record(b"decode", point_encode(p))
        record(b"double", point_encode(point_double(point_double(p))))
        record(b"add", point_encode(point_add(p, point_base())))
        if n < 40 {
          record(
            b"mult",
            point_encode(point_scalar_mult(p, wb_rand32(b"t-scalar", n))),
          )
        }
      }
      Err(e) => record(b"decode-err", @utf8.encode(e))
    }
  }
  // 3. Mixed-order public keys and R, for each pair of small-order points.
  let torsion : Array[EdPoint] = []
  for h in wb_small_order_hex {
    torsion.push(point_decode_strict(hex_to_bytes_strict(h).unwrap()).unwrap())
  }
  for n = 0; n < 2; n = n + 1 {
    let h = sha512_bytes(wb_rand32(b"t-mixed-seed", n))
    let a = clamp_scalar(h)
    let prefix = ed_slice_bytes(h, 32, 32)
    let a_point = point_scalar_mult(point_base(), a)
    for ti = 0; ti < 8; ti = ti + 1 {
      let pk_mixed = point_encode(point_add(a_point, torsion[ti]))
      record(b"mixed-pk", pk_mixed)
      record(b"mixed-validate", verdict(ed25519_validate_public_key(pk_mixed)))
      for tj = 0; tj < 8; tj = tj + 1 {
        for m = 0; m < 2; m = m + 1 {
          let msg = wb_rand32(b"t-mixed-msg", n * 1000 + ti * 100 + tj * 10 + m)
          let r = scalar_reduce64(sha512_bytes(ed_concat_bytes([prefix, msg])))
          let sig = wb_sign_raw(a, r, pk_mixed, msg, Some(torsion[tj]))
          record(b"mixed-sig", sig)
          record(b"mixed", verdict(ed25519_verify_strict(pk_mixed, msg, sig)))
        }
      }
    }
  }
  assert_eq(
    bytes_to_hex(transcript),
    "323cff55a1894c192b1e34bf0aa51b826b8012b2533eb79e3581a05869db434a" +
    "3fbe30a7593b1f7c5f94100b6edaf650a51cc25768f4d009dedd83b9cd532b4d",
  )
}
