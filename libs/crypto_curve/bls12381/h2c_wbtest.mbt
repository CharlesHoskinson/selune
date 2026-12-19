///|
fn ascii(s : String) -> Bytes {
  let out : FixedArray[Byte] = FixedArray::make(s.length(), b'\x00')
  for i = 0; i < s.length(); i = i + 1 {
    out[i] = s[i].to_int().to_byte()
  }
  Bytes::from_array(out)
}

///|
/// The message of an RFC 9380 vector. The RFC prints the two long messages
/// in a short form; this function expands them.
fn rfc_msg(printed : String) -> Bytes {
  if printed.has_prefix("q128_") {
    ascii("q128_" + String::make(128, 'q'))
  } else if printed.has_prefix("a512_") {
    ascii("a512_" + String::make(512, 'a'))
  } else {
    ascii(printed)
  }
}

///|
test "sha256: known answers" {
  assert_eq(
    hex_of(sha256(b"")),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    hex_of(sha256(b"abc")),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    hex_of(
      sha256(b"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"),
    ),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
  // One million 'a', and lengths around the padding boundary.
  assert_eq(
    hex_of(sha256(Bytes::make(1000000, b'a'))),
    "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0",
  )
  assert_eq(
    hex_of(sha256(Bytes::make(55, b'a'))),
    "9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318",
  )
  assert_eq(
    hex_of(sha256(Bytes::make(56, b'a'))),
    "b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a",
  )
  assert_eq(
    hex_of(sha256(Bytes::make(64, b'a'))),
    "ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb",
  )
}

///|
test "expand_message_xmd: RFC 9380 appendix K.1 vectors" {
  let dst = ascii("QUUX-V01-CS02-with-expander-SHA256-128")
  assert_eq(
    hex_of(expand_message_xmd(b"", dst, 0x20)),
    "68a985b87eb6b46952128911f2a4412bbc302a9d759667f87f7a21d803f07235",
  )
  assert_eq(
    hex_of(expand_message_xmd(b"abc", dst, 0x20)),
    "d8ccab23b5985ccea865c6c97b6e5b8350e794e603b4b97902f53a8a0d605615",
  )
  assert_eq(
    hex_of(expand_message_xmd(b"", dst, 0x80)),
    "af84c27ccfd45d41914fdff5df25293e221afc53d8ad2ac06d5e3e29485dadbee0d121587713a3e0dd4d5e69e93eb7cd4f5df4cd103e188cf60cb02edc3edf18eda8576c412b18ffb658e3dd6ec849469b979d444cf7b26911a08e63cf31f9dcc541708d3491184472c2c29bb749d4286b004ceb5ee6b9a7fa5b646c993f0ced",
  )
}

///|
test "fp_from_be64 reduces a 512-bit integer" {
  let rng : Rng = { s: 64064UL }
  for i = 0; i < 100; i = i + 1 {
    let b = rng.bytes(64)
    assert_eq(
      fp_to_big(fp_from_be64(b, 0)),
      tb_mod(@bigint.BigInt::from_octets(b), tb_p),
    )
  }
  let ones = Bytes::make(64, b'\xff')
  assert_eq(
    fp_to_big(fp_from_be64(ones, 0)),
    tb_mod((tb_one << 512) - tb_one, tb_p),
  )
  assert_eq(fp_to_big(fp_from_be64(Bytes::make(64, b'\x00'), 0)), tb_zero)
}

///|
test "g1: RFC 9380 J.9.1 hash-to-curve vectors" {
  let dst = ascii("QUUX-V01-CS02-with-BLS12381G1_XMD:SHA-256_SSWU_RO_")
  assert_eq(rfc9380_g1_vectors.length(), 5)
  for entry in rfc9380_g1_vectors {
    let (printed, v) = entry
    let msg = rfc_msg(printed)
    let (u0, u1) = g1_hash_to_field(msg, dst)
    assert_eq(fp_hex(u0), v[2])
    assert_eq(fp_hex(u1), v[3])
    let (q0x, q0y) = g1_to_affine(g1_map_to_curve(u0)).unwrap()
    assert_eq(fp_hex(q0x), v[4])
    assert_eq(fp_hex(q0y), v[5])
    assert_true(g1_on_curve(q0x, q0y))
    let (q1x, q1y) = g1_to_affine(g1_map_to_curve(u1)).unwrap()
    assert_eq(fp_hex(q1x), v[6])
    assert_eq(fp_hex(q1y), v[7])
    let p = g1_hash_to_group(msg, dst).unwrap()
    let (px, py) = g1_to_affine(p).unwrap()
    assert_eq(fp_hex(px), v[0])
    assert_eq(fp_hex(py), v[1])
    assert_true(g1_in_subgroup(p))
  }
}

///|
test "g2: RFC 9380 J.10.1 hash-to-curve vectors" {
  let dst = ascii("QUUX-V01-CS02-with-BLS12381G2_XMD:SHA-256_SSWU_RO_")
  assert_eq(rfc9380_g2_vectors.length(), 5)
  for entry in rfc9380_g2_vectors {
    let (printed, v) = entry
    let msg = rfc_msg(printed)
    let (u0, u1) = g2_hash_to_field(msg, dst)
    assert_eq(fp_hex(u0.c0), v[4])
    assert_eq(fp_hex(u0.c1), v[5])
    assert_eq(fp_hex(u1.c0), v[6])
    assert_eq(fp_hex(u1.c1), v[7])
    let q0 = g2_map_to_curve(u0)
    let (q0x, q0y) = g2_to_affine(q0).unwrap()
    assert_eq(fp_hex(q0x.c0), v[8])
    assert_eq(fp_hex(q0x.c1), v[9])
    assert_eq(fp_hex(q0y.c0), v[10])
    assert_eq(fp_hex(q0y.c1), v[11])
    assert_true(g2_on_curve(q0x, q0y))
    let (q1x, q1y) = g2_to_affine(g2_map_to_curve(u1)).unwrap()
    assert_eq(fp_hex(q1x.c0), v[12])
    assert_eq(fp_hex(q1x.c1), v[13])
    assert_eq(fp_hex(q1y.c0), v[14])
    assert_eq(fp_hex(q1y.c1), v[15])
    let p = g2_hash_to_group(msg, dst).unwrap()
    let (px, py) = g2_to_affine(p).unwrap()
    assert_eq(fp_hex(px.c0), v[0])
    assert_eq(fp_hex(px.c1), v[1])
    assert_eq(fp_hex(py.c0), v[2])
    assert_eq(fp_hex(py.c1), v[3])
    assert_true(g2_in_subgroup(p))
  }
}

///|
/// `h_eff` of the G2 suite (RFC 9380, section 8.8.2).
const G2_H_EFF_HEX : String = "0bc69f08f2ee75b3584c6a0ea91b352888e2a8e9145ad7689986ff031508ffe1329c2f178731db956d82bf015d1212b02ec0ec69d7477c1ae954cbc06689f6a359894c0adebbf6b4e8020005aaa95551"

///|
test "g2: the fast cofactor clearing equals multiplication by h_eff" {
  let rng : Rng = { s: 7007UL }
  let h_eff = bytes_from_hex(G2_H_EFF_HEX)
  for i = 0; i < 3; i = i + 1 {
    // A point of E2 that is outside G2.
    let q = g2_map_to_curve(rng.fp2())
    assert_true(!g2_in_subgroup(q))
    let c = g2_clear_cofactor(q)
    assert_true(g2_equal(c, g2_mul_be(q, h_eff)))
    assert_true(g2_in_subgroup(c))
    // psi is an endomorphism of E2.
    let (x, y) = g2_to_affine(g2_psi(q)).unwrap()
    assert_true(g2_on_curve(x, y))
    assert_true(
      g2_equal(g2_psi(g2_add(q, g2_double(q))), g2_add(g2_psi(q), g2_psi(g2_double(q)))),
    )
  }
  assert_true(g2_is_zero(g2_clear_cofactor(g2_zero())))
}

///|
test "g1: cofactor clearing sends curve points to G1" {
  let rng : Rng = { s: 7117UL }
  for i = 0; i < 3; i = i + 1 {
    let q = g1_map_to_curve(rng.fp())
    assert_true(!g1_in_subgroup(q))
    assert_true(g1_in_subgroup(g1_clear_cofactor(q)))
  }
}

///|
test "hash to group: tag length limit and exceptional inputs" {
  let msg = b"\x3f"
  assert_true(g1_hash_to_group(msg, Bytes::make(255, b'\x12')) is Ok(_))
  assert_true(g2_hash_to_group(msg, Bytes::make(255, b'\x12')) is Ok(_))
  assert_eq(
    g1_hash_to_group(msg, Bytes::make(256, b'\x12')).map(g1_hex),
    Err("bls12_381 G1: domain separation tag is longer than 255 bytes"),
  )
  assert_eq(
    g2_hash_to_group(msg, Bytes::make(256, b'\x12')).map(g2_hex),
    Err("bls12_381 G2: domain separation tag is longer than 255 bytes"),
  )
  assert_true(g1_hash_to_group(b"", b"") is Ok(_))
  assert_true(g2_hash_to_group(b"", b"") is Ok(_))
  // u = 0 is the exceptional case of the SWU map (tv1 = 0).
  let (x, y) = g1_to_affine(g1_map_to_curve(fp_zero)).unwrap()
  assert_true(g1_on_curve(x, y))
  let (x2, y2) = g2_to_affine(g2_map_to_curve(fp2_zero)).unwrap()
  assert_true(g2_on_curve(x2, y2))
}
