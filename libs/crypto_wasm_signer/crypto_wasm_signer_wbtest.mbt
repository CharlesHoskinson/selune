///|
/// Comprehensive whitebox tests & adversarial negative controls for
/// `libs/crypto_wasm_signer/` (`WASM-SIGN-005`, `010`..`019`, `028`, `037`, `050`).

///|
fn must_hex_bytes(hex : String) -> Bytes {
  @codec.hex_to_bytes(hex) catch {
    _ => abort("invalid test hex: " + hex)
  }
}

///|
fn must_hex_fixed32(hex : String) -> FixedArray[Byte] {
  let b = must_hex_bytes(hex)
  if b.length() != 32 {
    abort("expected 32 bytes")
  }
  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = b[i]
  }
  out
}

///|
fn make_valid_test_entropy(seed : Int) -> FixedArray[Byte] {
  let ent = FixedArray::make(WS_ENTROPY_LEN, b'\x00')
  for i = 0; i < WS_ENTROPY_LEN; i = i + 1 {
    // Non-zero bytes <= 0x7F so every 32-byte BE candidate is strictly < p and < n.
    let v = ((i * 37 + seed * 53 + 17) % 120) + 1
    ent[i] = v.to_byte()
  }
  ent
}

///|
fn HomogPointSecp256k1::from_affine(
  p : @curve.AffinePointSecp256k1,
) -> HomogPointSecp256k1 {
  let pt = HomogPointSecp256k1::zero_alloc()
  @field.fe9_secp_from_fp(pt.x, p.x())
  @field.fe9_secp_from_fp(pt.y, p.y())
  @field.fe9_secp_set_u64(pt.z, 1UL)
  pt
}

///|
fn rcb_alg7_add_homog(
  out : HomogPointSecp256k1,
  p : HomogPointSecp256k1,
  q : HomogPointSecp256k1,
  ws : RcbHomogWs,
) -> Unit {
  let x1 = p.x
  let y1 = p.y
  let z1 = p.z
  let x2 = q.x
  let y2 = q.y
  let z2 = q.z
  let t0 = ws.t0
  let t1 = ws.t1
  let t2 = ws.t2
  let t3 = ws.t3
  let t4 = ws.t4
  let x3 = ws.x3
  let y3 = ws.y3
  let z3 = ws.z3

  @field.fe9_secp_mul(t0, x1, x2)
  @field.fe9_secp_mul(t1, y1, y2)
  @field.fe9_secp_mul(t2, z1, z2)
  @field.fe9_secp_add(t3, x1, y1)
  @field.fe9_secp_add(t4, x2, y2)
  @field.fe9_secp_mul(t3, t3, t4)
  @field.fe9_secp_add(t4, t0, t1)
  @field.fe9_secp_sub(t3, t3, t4)
  @field.fe9_secp_add(t4, y1, z1)
  @field.fe9_secp_add(x3, y2, z2)
  @field.fe9_secp_mul(t4, t4, x3)
  @field.fe9_secp_add(x3, t1, t2)
  @field.fe9_secp_sub(t4, t4, x3)
  @field.fe9_secp_add(x3, x1, z1)
  @field.fe9_secp_add(y3, x2, z2)
  @field.fe9_secp_mul(x3, x3, y3)
  @field.fe9_secp_add(y3, t0, t2)
  @field.fe9_secp_sub(y3, x3, y3)
  @field.fe9_secp_dbl(x3, t0)
  @field.fe9_secp_add(t0, x3, t0)
  @field.fe9_secp_mul21(t2, t2)
  @field.fe9_secp_add(z3, t1, t2)
  @field.fe9_secp_sub(t1, t1, t2)
  @field.fe9_secp_mul21(y3, y3)
  @field.fe9_secp_mul(x3, t4, y3)
  @field.fe9_secp_mul(t2, t3, t1)
  @field.fe9_secp_sub(x3, t2, x3)
  @field.fe9_secp_mul(y3, y3, t0)
  @field.fe9_secp_mul(t1, t1, z3)
  @field.fe9_secp_add(y3, t1, y3)
  @field.fe9_secp_mul(t0, t0, t3)
  @field.fe9_secp_mul(z3, z3, t4)
  @field.fe9_secp_add(z3, z3, t0)

  @field.fe9_secp_copy(out.x, x3)
  @field.fe9_secp_copy(out.y, y3)
  @field.fe9_secp_copy(out.z, z3)
}

///|
fn HomogPointSecp256k1::scale_homogeneous(
  self : HomogPointSecp256k1,
  lam : @field.FpSecp256k1,
) -> Result[Unit, Int] {
  if lam.is_zero_choice().to_bool() {
    return Err(ERR_ZERO_COMPONENT)
  }
  let lam_fe = @field.fe9_secp_zero()
  @field.fe9_secp_from_fp(lam_fe, lam)
  let res = self.scale_homogeneous_fe9(lam_fe)
  @field.fe9_secp_wipe(lam_fe)
  res
}

///|
fn scalar_mul_base_widened_384_blinded(
  k : @core.U256,
  r1_limbs : FixedArray[UInt],
  lambda1 : @field.FpSecp256k1,
  lambda2 : @field.FpSecp256k1,
) -> Result[@curve.AffinePointSecp256k1, Int] {
  let l1_fe = @field.fe9_secp_zero()
  let l2_fe = @field.fe9_secp_zero()
  @field.fe9_secp_from_fp(l1_fe, lambda1)
  @field.fe9_secp_from_fp(l2_fe, lambda2)
  let res = scalar_mul_base_widened_384_blinded_fe9(k, r1_limbs, l1_fe, l2_fe)
  @field.fe9_secp_wipe(l1_fe)
  @field.fe9_secp_wipe(l2_fe)
  res
}

///|
/// Helper linear-memory mock matching exact ABI offsets below HEAP_START.
priv struct MockLinearMem {
  buf : FixedArray[Byte]
}

///|
fn MockLinearMem::new() -> MockLinearMem {
  { buf: FixedArray::make(WS_TRANSCRIPT_PTR + 4096, b'\x00') }
}

///|
fn MockLinearMem::write_bytes(self : MockLinearMem, addr : Int, src : Bytes) -> Unit {
  for i = 0; i < src.length(); i = i + 1 {
    self.buf[addr + i] = src[i]
  }
}

///|
fn MockLinearMem::write_fixed(
  self : MockLinearMem,
  addr : Int,
  src : FixedArray[Byte],
) -> Unit {
  for i = 0; i < src.length(); i = i + 1 {
    self.buf[addr + i] = src[i]
  }
}

///|
///|
fn wb_bytes_from_fixed_slice(
  src : FixedArray[Byte],
  off : Int,
  len : Int,
) -> Bytes {
  let out = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    out[i] = src[off + i]
  }
  Bytes::from_array(out)
}

///|
fn HomogPointSecp256k1::is_valid_point(self : HomogPointSecp256k1) -> Bool {
  let x_zero = @field.fe9_secp_is_zero(self.x)
  let y_zero = @field.fe9_secp_is_zero(self.y)
  let z_zero = @field.fe9_secp_is_zero(self.z)
  if x_zero && y_zero && z_zero {
    return false
  }
  let lhs = @field.fe9_secp_zero()
  let rhs = @field.fe9_secp_zero()
  let tmp = @field.fe9_secp_zero()
  let z3 = @field.fe9_secp_zero()
  @field.fe9_secp_sqr(lhs, self.y)
  @field.fe9_secp_mul(lhs, lhs, self.z)
  @field.fe9_secp_sqr(rhs, self.x)
  @field.fe9_secp_mul(rhs, rhs, self.x)
  @field.fe9_secp_sqr(z3, self.z)
  @field.fe9_secp_mul(z3, z3, self.z)
  @field.fe9_secp_mul_small(tmp, z3, 7UL)
  @field.fe9_secp_add(rhs, rhs, tmp)
  let eq = @field.fe9_secp_eq(lhs, rhs)
  @field.fe9_secp_wipe(lhs)
  @field.fe9_secp_wipe(rhs)
  @field.fe9_secp_wipe(tmp)
  @field.fe9_secp_wipe(z3)
  eq
}

///|
fn HomogPointSecp256k1::proj_equiv(
  self : HomogPointSecp256k1,
  other : HomogPointSecp256k1,
) -> Bool {
  if !self.is_valid_point() || !other.is_valid_point() {
    return false
  }
  let z1_zero = @field.fe9_secp_is_zero(self.z)
  let z2_zero = @field.fe9_secp_is_zero(other.z)
  if z1_zero && z2_zero {
    return @field.fe9_secp_is_zero(self.x) &&
      @field.fe9_secp_is_zero(other.x) &&
      !@field.fe9_secp_is_zero(self.y) &&
      !@field.fe9_secp_is_zero(other.y)
  }
  if z1_zero || z2_zero {
    return false
  }
  let a = @field.fe9_secp_zero()
  let b = @field.fe9_secp_zero()
  @field.fe9_secp_mul(a, self.x, other.z)
  @field.fe9_secp_mul(b, other.x, self.z)
  let x_eq = @field.fe9_secp_eq(a, b)
  @field.fe9_secp_mul(a, self.y, other.z)
  @field.fe9_secp_mul(b, other.y, self.z)
  let y_eq = @field.fe9_secp_eq(a, b)
  @field.fe9_secp_wipe(a)
  @field.fe9_secp_wipe(b)
  x_eq && y_eq
}

///|
fn MockLinearMem::read_bytes(
  self : MockLinearMem,
  addr : Int,
  len : Int,
) -> Bytes {
  wb_bytes_from_fixed_slice(self.buf, addr, len)
}

///|
fn MockLinearMem::wipe_secret_arena(self : MockLinearMem) -> Unit {
  wipe_bytes_range(self.buf, WS_SECRET_BASE, WS_SECRET_LEN)
}

///|
test "RFC 6979 Appendix A.2.5 deterministic P-256 vector matches bit-for-bit (wbtest only)" {
  // RFC 6979 Appendix A.2.5: ECDSA, 256 bits (NIST P-256), SHA-256, message = "sample"
  let x_u = @core.U256::from_hex_be(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  ).unwrap()
  let digest_b = @codec.sha256_bytes(b"sample")
  let digest32 = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    digest32[i] = digest_b[i]
  }
  let k = rfc6979_sha256_core_internal(
    x_u,
    digest32,
    @field.p256_n(),
    None,
    0,
  ).unwrap()
  assert_eq(
    k.to_hex_be(),
    "a6e3c57dd01abe90086538398355dd4c3b17aa873382b0f24d6129493d8aad60",
  )
}

///|
test "HedgedRfc6979Sha256V1 matches independent HMAC-SHA256 reference and distinguishes absent vs zero vs nonzero a" {
  let d_u = @core.U256::from_hex_be(
    "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  ).unwrap()
  let digest_b = @codec.sha256_bytes(b"selune-hedged-nonce-test-v1")
  let digest32 = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    digest32[i] = digest_b[i]
  }
  let zero_a = FixedArray::make(32, b'\x00')
  let a1 = FixedArray::make(32, b'\x11')
  let a2 = FixedArray::make(32, b'\x22')

  // Production entry point strictly rejects all-zero `a`.
  assert_eq(
    derive_hedged_rfc6979_sha256_v1(d_u, digest32, zero_a),
    Err(ERR_ENTROPY_INVALID),
  )

  // Distinctness: absent `a` (97B) != zero `a` (129B) != `a1` (129B) != `a2` (129B).
  let k_det = rfc6979_sha256_core_internal(
    d_u,
    digest32,
    @field.secp256k1_n(),
    None,
    0,
  ).unwrap()
  let k_zero_a = rfc6979_sha256_core_internal(
    d_u,
    digest32,
    @field.secp256k1_n(),
    Some(zero_a),
    0,
  ).unwrap()
  let k_a1 = derive_hedged_rfc6979_sha256_v1(d_u, digest32, a1).unwrap()
  let k_a2 = derive_hedged_rfc6979_sha256_v1(d_u, digest32, a2).unwrap()

  assert_true(k_det != k_zero_a)
  assert_true(k_det != k_a1)
  assert_true(k_zero_a != k_a1)
  assert_true(k_a1 != k_a2)

  // Cross-check `k_a1` against independent `@codec.HmacSha256` reference implementation.
  let d_be = d_u.to_be_bytes()
  let h1 = ct_sub_if_ge_u256(
    @core.U256::from_be_bytes(digest_b).unwrap(),
    @field.secp256k1_n(),
  ).to_be_bytes()
  let a1_bytes = Bytes::make(32, b'\x11')
  let mut ref_v = Bytes::make(32, b'\x01')
  let mut ref_k = Bytes::make(32, b'\x00')
  let mac1 = @codec.HmacSha256::new(ref_k)
  mac1.update(ref_v)
  mac1.update_byte(b'\x00')
  mac1.update(d_be)
  mac1.update(h1)
  mac1.update(a1_bytes)
  ref_k = mac1.finalize_bytes()
  ref_v = @codec.hmac_sha256_bytes(ref_k, ref_v)
  let mac2 = @codec.HmacSha256::new(ref_k)
  mac2.update(ref_v)
  mac2.update_byte(b'\x01')
  mac2.update(d_be)
  mac2.update(h1)
  mac2.update(a1_bytes)
  ref_k = mac2.finalize_bytes()
  ref_v = @codec.hmac_sha256_bytes(ref_k, ref_v)
  ref_v = @codec.hmac_sha256_bytes(ref_k, ref_v)
  assert_eq(k_a1.to_be_bytes(), ref_v)
}

///|
test "BIP-340 official auxiliary-input test vectors 0..3 match bit-for-bit (and preserve high-S)" {
  // Official BIP-340 test vectors (seckey, pubkey, aux_rand, message, expected_sig)
  let vectors : Array[(String, String, String, String, String, Bool)] = [
    (
      "0000000000000000000000000000000000000000000000000000000000000003",
      "f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9",
      "0000000000000000000000000000000000000000000000000000000000000000",
      "0000000000000000000000000000000000000000000000000000000000000000",
      "e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca821525f66a4a85ea8b71e482a74f382d2ce5ebeee8fdb2172f477df4900d310536c0",
      false, // zero aux_rand rejected by production entropy gate
    ),
    (
      "b7e151628aed2a6abf7158809cf4f3c762e7160f38b4da56a784d9045190cfef",
      "dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659",
      "0000000000000000000000000000000000000000000000000000000000000001",
      "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89",
      "6896bd60eeae296db48a229ff71dfe071bde413e6d43f917dc8dcf8c78de33418906d11ac976abccb20b091292bff4ea897efcb639ea871cfa95f6de339e4b0a",
      true, // note: s starts with 0x89 > 0x7F -> high-S preserved (NO ECDSA low-S!)
    ),
    (
      "c90fdaa22168c234c4c6628b80dc1cd129024e088a67cc74020bbea63b14e5c9",
      "dd308afec5777e13121fa72b9cc1b7cc0139715309b086c960e18fd969774eb8",
      "c87aa53824b4d7ae2eb035a2b5bbbccc080e76cdc6d1692c4b0b62d798e6d906",
      "7e2d58d8b3bcdf1abadec7829054f90dda9805aab56c77333024b9d0a508b75c",
      "5831aaeed7b44bb74e5eab94ba9d4294c49bcf2a60728d8b4c200f50dd313c1bab745879a5ad954a72c45a91c3a51d3c7adea98d82f8481e0e1e03674a6f3fb7",
      true,
    ),
    (
      "0b432b2677937381aef05bb02a66ecd012773062cf3fa2549e44f58ed2401710",
      "25d1dff95105f5253c4022f628a996ad3a0d95fbf21d468a1b33f8c160d8f517",
      "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
      "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
      "7eb0509757e246f19449885651611cb965ecc1a187dd51b64fda1edc9637d5ec97582b9cb13db3933705b32ba982af5af25fd78881ebb32771fc5922efc66ea3",
      true,
    ),
  ]

  let r1_pub : FixedArray[UInt] = [0x12345678U, 0x9ABCDEF0U, 0x0F1E2D3CU, 0x77665544U]
  let r1_nonce : FixedArray[UInt] = [0x87654321U, 0x0FEDCBA9U, 0x3C2D1E0FU, 0x44556677U]
  let lam1_pub = @field.fe9_secp_zero()
  let lam2_pub = @field.fe9_secp_zero()
  let lam1_nonce = @field.fe9_secp_zero()
  let lam2_nonce = @field.fe9_secp_zero()
  @field.fe9_secp_from_fp(lam1_pub, @field.FpSecp256k1::from_u64(0x13579BDFUL))
  @field.fe9_secp_from_fp(lam2_pub, @field.FpSecp256k1::from_u64(0x2468ACE1UL))
  @field.fe9_secp_from_fp(lam1_nonce, @field.FpSecp256k1::from_u64(0x97531FDBUL))
  @field.fe9_secp_from_fp(lam2_nonce, @field.FpSecp256k1::from_u64(0x86420ECAUL))
  let d0_zero = ZeroShareScalar::from_one_based_u256(@core.U256::one()).unwrap()
  assert_true(d0_zero.is_zero_choice().to_bool())

  for vec in vectors {
    let (sk_hex, pk_hex, aux_hex, msg_hex, sig_hex, prod_admits) = vec
    let sk = must_hex_fixed32(sk_hex)
    let pk = must_hex_bytes(pk_hex)
    let aux = must_hex_fixed32(aux_hex)
    let msg = must_hex_bytes(msg_hex)
    let expected_sig = must_hex_bytes(sig_hex)

    // Core blinded BIP-340 (with independent pub/nonce 384-bit K, RCB randomization, zero share d0 = 0) matches official vector bit-for-bit!
    let sig_core = sign_bip340_with_draws_internal(
      sk, pk, msg, aux, r1_pub, lam1_pub, lam2_pub, r1_nonce, lam1_nonce, lam2_nonce,
      d0_zero,
    ).unwrap()
    assert_eq(sig_core, expected_sig)

    // Production entry point with 256B entropy buffer containing exact `aux` at [0..32)
    let ent = make_valid_test_entropy(7)
    copy_fixed_slice(ent, 0, aux, 0, 32)
    if prod_admits {
      let sig_prod = sign_bip340_blinded(sk, ent, pk, msg).unwrap()
      assert_eq(sig_prod, expected_sig)
    } else {
      assert_eq(
        sign_bip340_blinded(sk, ent, pk, msg),
        Err(ERR_ENTROPY_INVALID),
      )
    }
  }
}

///|
test "384-bit scalar blinding K = k + r1*n matches [k]G and kills 256-bit truncation & zero-r1 mutants" {
  let k = @core.U256::from_hex_be(
    "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
  ).unwrap()
  let k_fn = @field.FnSecp256k1::from_u256_checked(k).unwrap()
  let expected = @curve.scalar_mul_base_public_secp256k1(k_fn)
    .to_affine()
    .unwrap()

  let r1_cases : Array[FixedArray[UInt]] = [
    [1U, 0U, 0U, 0U],
    [0xFFFF_FFFFU, 0xFFFF_FFFFU, 0xFFFF_FFFFU, 0xFFFF_FFFFU],
    [0xCAFE_BABEU, 0xDEAD_BEEFU, 0x0123_4567U, 0x89AB_CDEFU],
  ]
  let lam1 = @field.FpSecp256k1::from_u64(999983UL)
  let lam2 = @field.FpSecp256k1::from_u64(777767UL)

  for r1 in r1_cases {
    let widened = WidenedScalar384::from_k_and_r1(k, r1).unwrap()
    // Prove high 128 bits are non-zero (genuinely unreduced > 256 bits).
    let hi_or = widened.limbs[8] |
      widened.limbs[9] |
      widened.limbs[10] |
      widened.limbs[11]
    assert_true(hi_or != 0U)

    // Full 384-bit fixed-width schedule matches [k]G.
    let got = scalar_mul_base_widened_384_blinded(k, r1, lam1, lam2).unwrap()
    assert_eq(got, expected)

    // NEGATIVE CONTROL (256-bit truncation mutant): dropping limbs[8..11] changes the curve point!
    let trunc_u = @core.U256::from_limbs(
      widened.limbs[0].to_uint64() | (widened.limbs[1].to_uint64() << 32),
      widened.limbs[2].to_uint64() | (widened.limbs[3].to_uint64() << 32),
      widened.limbs[4].to_uint64() | (widened.limbs[5].to_uint64() << 32),
      widened.limbs[6].to_uint64() | (widened.limbs[7].to_uint64() << 32),
    )
    let trunc_mod_n = ct_sub_if_ge_u256(trunc_u, @field.secp256k1_n())
    let trunc_fn = @field.FnSecp256k1::from_u256_checked(trunc_mod_n).unwrap()
    let mut_pt = @curve.scalar_mul_base_public_secp256k1(trunc_fn)
      .to_affine()
      .unwrap()
    assert_true(mut_pt != expected)
    widened.wipe()
  }

  // NEGATIVE CONTROL (zero r1 rejection): r1 == 0 fails closed!
  assert_true(
    match WidenedScalar384::from_k_and_r1(k, [0U, 0U, 0U, 0U]) {
      Err(code) => code == ERR_ZERO_COMPONENT
      Ok(_) => false
    },
  )
}

///|
test "Homogeneous RCB projective randomization covers finite, infinity, doubling, inverse pairs, and zero-lambda rejection" {
  let ws = RcbHomogWs::new()
  let g_aff = @curve.generator_secp256k1()
  let g_neg_aff = g_aff.neg()
  let lam1 = @field.FpSecp256k1::from_u64(0x1122_3344_5566_7788UL)
  let lam2 = @field.FpSecp256k1::from_u64(0x99AA_BBCC_DDEE_FF01UL)

  let g1 = HomogPointSecp256k1::from_affine(g_aff)
  let g2 = HomogPointSecp256k1::from_affine(g_aff)
  assert_eq(g2.scale_homogeneous(lam1), Ok(()))
  assert_true(g1.proj_equiv(g2))
  assert_eq(g2.to_affine(), Ok(g_aff))

  // Infinity (0 : 1 : 0) -> (0 : lam1 : 0) remains valid infinity and equivalent to O.
  let inf1 = HomogPointSecp256k1::identity()
  let inf2 = HomogPointSecp256k1::identity()
  assert_eq(inf2.scale_homogeneous(lam1), Ok(()))
  assert_true(inf2.is_valid_point())
  assert_true(inf1.proj_equiv(inf2))
  assert_eq(inf2.to_affine(), Err(ERR_ZERO_COMPONENT))

  // Complete RCB Alg 7 & Alg 9 on scaled points: G + O ~ G, O + G ~ G, O + O ~ O, G + G ~ 2G, G + (-G) ~ O.
  let out = HomogPointSecp256k1::zero_alloc()
  rcb_alg7_add_homog(out, g2, inf2, ws)
  assert_true(out.proj_equiv(g1))

  rcb_alg7_add_homog(out, inf2, g2, ws)
  assert_true(out.proj_equiv(g1))

  rcb_alg7_add_homog(out, inf2, inf2, ws)
  assert_true(out.proj_equiv(inf1))

  let dbl_out = HomogPointSecp256k1::zero_alloc()
  rcb_alg9_double_homog(dbl_out, g2, ws)
  rcb_alg7_add_homog(out, g2, g2, ws)
  assert_true(out.proj_equiv(dbl_out))
  let expected_2g = @curve.ProjectivePointSecp256k1::generator()
    .double()
    .to_affine()
    .unwrap()
  assert_eq(dbl_out.to_affine(), Ok(expected_2g))

  // Inverse pair: lam1*G + lam2*(-G) ~ O
  let g_neg = HomogPointSecp256k1::from_affine(g_neg_aff)
  assert_eq(g_neg.scale_homogeneous(lam2), Ok(()))
  rcb_alg7_add_homog(out, g2, g_neg, ws)
  assert_true(out.proj_equiv(inf1))

  // NEGATIVE CONTROL: zero lambda strictly rejected!
  assert_eq(
    g1.scale_homogeneous(@field.FpSecp256k1::zero()),
    Err(ERR_ZERO_COMPONENT),
  )

  // NEGATIVE CONTROL: degenerate origin (0, 0, 0) is NOT a valid projective point.
  let origin = HomogPointSecp256k1::zero_alloc()
  assert_false(origin.is_valid_point())

  g1.wipe()
  g2.wipe()
  inf1.wipe()
  inf2.wipe()
  out.wipe()
  dbl_out.wipe()
  g_neg.wipe()
  origin.wipe()
  ws.wipe()
}

///|
test "Masked ECDSA inversion + additive key sharing admits d0=0, d1=0, and kills missing-unblind mutant" {
  let d = @field.NonZeroScalarSecp256k1::from_u256_checked(
    @core.U256::from_u64(0x5A5A_1234_5678_9ABCUL),
  ).unwrap()
  let k = @field.NonZeroScalarSecp256k1::from_u256_checked(
    @core.U256::from_u64(0x3C3C_FEDC_BA98_7654UL),
  ).unwrap()
  let z = @field.FnSecp256k1::from_u64(0x7777_8888_9999_AAAAUL)
  let r = @field.NonZeroScalarSecp256k1::from_u256_checked(
    @core.U256::from_u64(0x1111_2222_3333_4444UL),
  ).unwrap()
  let b = @field.NonZeroScalarSecp256k1::from_u256_checked(
    @core.U256::from_u64(0x9876_5432_10FE_DCBAUL),
  ).unwrap()

  // Unmasked reference s_ref = k^(-1) * (z + r * d) mod n
  let s_ref = k.inv().to_fn().mul(z.add(r.to_fn().mul(d.to_fn())))

  // Case 1: d0 == 0 (accepted via 1-based candidate 1!)
  let d0_zero = ZeroShareScalar::from_one_based_u256(@core.U256::one()).unwrap()
  assert_true(d0_zero.is_zero_choice().to_bool())
  let s_case1 = compute_masked_ecdsa_s(k, d, z, r, b, d0_zero).unwrap()
  assert_eq(s_case1.to_fn(), s_ref)

  // Case 2: d0 == d (so d1 == 0!)
  let d_plus_1 = d.to_u256().adc(@core.U256::one(), 0UL).value
  let d0_eq_d = ZeroShareScalar::from_one_based_u256(d_plus_1).unwrap()
  let s_case2 = compute_masked_ecdsa_s(k, d, z, r, b, d0_eq_d).unwrap()
  assert_eq(s_case2.to_fn(), s_ref)

  // Case 3: d0 == n - 1 (candidate == n!)
  let d0_max = ZeroShareScalar::from_one_based_u256(@field.secp256k1_n()).unwrap()
  let s_case3 = compute_masked_ecdsa_s(k, d, z, r, b, d0_max).unwrap()
  assert_eq(s_case3.to_fn(), s_ref)

  // Reject cand == 0 and cand == n + 1
  assert_true(
    ZeroShareScalar::from_one_based_u256(@core.U256::zero()) is None,
  )
  let n_plus_1 = @field.secp256k1_n().adc(@core.U256::one(), 0UL).value
  assert_true(ZeroShareScalar::from_one_based_u256(n_plus_1) is None)

  // NEGATIVE CONTROL (missing inverse unblind mutant): dropping final `* b` yields wrong s!
  let u = b.to_fn().mul(k.to_fn())
  let v = u.inv_ct()
  let d0_fn = d0_max.to_fn_internal()
  let d1_fn = d.to_fn().sub(d0_fn)
  let s_unblinded_mutant = v.mul(z.add(r.to_fn().mul(d0_fn))).add(
    v.mul(r.to_fn()).mul(d1_fn),
  )
  assert_true(s_unblinded_mutant != s_ref)
}

///|
test "P-256 postprocess normalizes high-S, emits P1363 & strict DER, and kills negative controls" {
  // Construct a real valid P-256 signature using existing crypto_field/crypto_curve primitives
  let d_p256 = @field.NonZeroScalarP256::from_u256_checked(
    @core.U256::from_hex_be(
      "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
    ).unwrap(),
  ).unwrap()
  let pk_pt = @curve.scalar_mul_base_public_p256(d_p256.to_fn())
    .to_affine()
    .unwrap()
  let pk_uncomp = pk_pt.to_sec1_uncompressed()
  let pk_comp = pk_pt.to_sec1_compressed()
  let transcript = b"selune-p256-webcrypto-transcript-v1"
  let digest = @codec.sha256_digest(transcript)
  let z = @field.bits2int_mod_n_p256(digest)

  let k_p256 = @field.NonZeroScalarP256::from_u256_checked(
    @core.U256::from_hex_be(
      "a6e3c57dd01abe90086538398355dd4c3b17aa873382b0f24d6129493d8aad60",
    ).unwrap(),
  ).unwrap()
  let r_pt = @curve.scalar_mul_base_public_p256(k_p256.to_fn())
    .to_affine()
    .unwrap()
  let r_nz = @field.fp_to_fn_p256(r_pt.x()).to_nonzero().unwrap()
  let s_raw = k_p256.inv().to_fn().mul(z.add(r_nz.to_fn().mul(d_p256.to_fn())))
    .to_nonzero()
    .unwrap()
  let (s_low, _) = @field.normalize_low_s_p256(s_raw)
  let s_high = s_low.neg()
  assert_false(@field.is_low_s_p256(s_high))

  // Feed HIGH-S 64B P1363 raw signature -> must normalize to low-S and verify cleanly!
  let raw_high_sig = encode_p1363_64(r_nz.to_be_bytes(), s_high.to_be_bytes())
  let p1363_out = postprocess_p256_signature(
    P256TranscriptP1363,
    pk_uncomp,
    transcript,
    raw_high_sig,
  ).unwrap()
  assert_eq(p1363_out, encode_p1363_64(r_nz.to_be_bytes(), s_low.to_be_bytes()))
  assert_eq(
    verify_candidate_bytes(P256TranscriptP1363, pk_uncomp, transcript, p1363_out),
    WS_OK,
  )

  // Strict DER profile with compressed pubkey
  let der_out = postprocess_p256_signature(
    P256TranscriptStrictDer,
    pk_comp,
    transcript,
    raw_high_sig,
  ).unwrap()
  assert_true(der_out.length() >= 68 && der_out.length() <= 72)
  assert_eq(
    verify_candidate_bytes(P256TranscriptStrictDer, pk_comp, transcript, der_out),
    WS_OK,
  )

  // NEGATIVE CONTROL: corrupt signature byte rejected!
  let corrupt = FixedArray::make(64, b'\x00')
  for i = 0; i < 64; i = i + 1 {
    corrupt[i] = p1363_out[i]
  }
  corrupt[63] = (corrupt[63].to_int() ^ 1).to_byte()
  assert_eq(
    postprocess_p256_signature(
      P256TranscriptP1363,
      pk_uncomp,
      transcript,
      Bytes::from_array(corrupt),
    ),
    Err(ERR_VERIFY_FAILED),
  )

  // NEGATIVE CONTROL: zero r / zero s rejected with ERR_ZERO_COMPONENT!
  let zero_r = encode_p1363_64(Bytes::make(32, b'\x00'), s_low.to_be_bytes())
  assert_eq(
    postprocess_p256_signature(
      P256TranscriptP1363,
      pk_uncomp,
      transcript,
      zero_r,
    ),
    Err(ERR_ZERO_COMPONENT),
  )

  // NEGATIVE CONTROL: non-minimal DER padding rejected by strict DER verify!
  let bad_der : Bytes = [
    b'\x30', b'\x07', b'\x02', b'\x02', b'\x00', b'\x01', b'\x02', b'\x01', b'\x01',
  ]
  assert_eq(
    verify_candidate_bytes(P256TranscriptStrictDer, pk_comp, transcript, bad_der),
    ERR_ENCODING_FAILED,
  )
}

///|
test "WasmSignerEngine full end-to-end lifecycle across profiles 1..6, keygen, derive, fallback pool, and negative controls" {
  // 1. Keygen secp256k1 (ECDSA 33B compressed pubkey)
  let mem = MockLinearMem::new()
  let eng_kg = WasmSignerEngine::new()
  let ent_kg = make_valid_test_entropy(1)
  mem.write_fixed(WS_ENTROPY_PTR, ent_kg)
  let rc_kg = eng_kg.keygen_secp256k1_with_mem(
    3,
    fn(a) { mem.buf[a] },
    fn(a, b) { mem.buf[a] = b },
  )
  assert_eq(rc_kg, WS_OK)
  assert_eq(eng_kg.last_pubkey_len(), 33)
  // ENTROPY_PTR MUST be wiped to all-zero immediately after keygen consumes it!
  assert_eq(ct_or_reduce_slice(mem.buf, WS_ENTROPY_PTR, WS_ENTROPY_LEN), 0)
  let sk32 = mem.read_bytes(WS_SECRET_KEY_PTR, 32)
  let pk33 = mem.read_bytes(WS_PUBKEY_OUT_PTR, 33)

  // Calling derive_pubkey WITHOUT refilling ENTROPY_PTR MUST fail closed with ERR_ENTROPY_INVALID!
  assert_eq(
    eng_kg.derive_pubkey_with_mem(
      3,
      fn(a) { mem.buf[a] },
      fn(a, b) { mem.buf[a] = b },
    ),
    ERR_ENTROPY_INVALID,
  )

  // Refill fresh entropy (with primary lambda1 [48..80) = 0xFF..FF to exercise fallback [176..208))
  let ent_dp3 = make_valid_test_entropy(2)
  for i = 48; i < 80; i = i + 1 {
    ent_dp3[i] = b'\xFF'
  }
  mem.write_fixed(WS_ENTROPY_PTR, ent_dp3)
  let rc_dp3 = eng_kg.derive_pubkey_with_mem(
    3,
    fn(a) { mem.buf[a] },
    fn(a, b) { mem.buf[a] = b },
  )
  assert_eq(rc_dp3, WS_OK)
  assert_eq(ct_or_reduce_slice(mem.buf, WS_ENTROPY_PTR, WS_ENTROPY_LEN), 0)
  assert_eq(mem.read_bytes(WS_PUBKEY_OUT_PTR, 33), pk33)

  mem.write_fixed(WS_ENTROPY_PTR, make_valid_test_entropy(19))
  let rc_dp6 = eng_kg.derive_pubkey_with_mem(
    6,
    fn(a) { mem.buf[a] },
    fn(a, b) { mem.buf[a] = b },
  )
  assert_eq(rc_dp6, WS_OK)
  assert_eq(ct_or_reduce_slice(mem.buf, WS_ENTROPY_PTR, WS_ENTROPY_LEN), 0)
  assert_eq(eng_kg.last_pubkey_len(), 32)
  let pk32 = mem.read_bytes(WS_PUBKEY_OUT_PTR, 32)

  // 2. Profile 3 (Secp256k1TranscriptP1363) + single-attempt enforcement + clear wipe
  let eng3 = WasmSignerEngine::new()
  let mem3 = MockLinearMem::new()
  let msg = b"selune-linear-wasm-transcript-profile-3"
  mem3.write_bytes(WS_SECRET_KEY_PTR, sk32)
  mem3.write_fixed(WS_ENTROPY_PTR, make_valid_test_entropy(3))
  mem3.write_bytes(WS_SENTINEL_PTR, Bytes::make(64, b'\xA5'))
  mem3.write_bytes(WS_PUBKEY_IN_PTR, pk33)
  mem3.write_bytes(WS_TRANSCRIPT_PTR, msg)

  assert_eq(eng3.begin(3, 33, msg.length(), 256, 0), WS_OK)
  assert_eq(eng3.state(), WS_STATE_BEGUN)
  assert_eq(
    eng3.sign_once_with_mem(fn(a) { mem3.buf[a] }, fn(a, b) { mem3.buf[a] = b }),
    WS_OK,
  )
  assert_eq(eng3.state(), WS_STATE_SIGNED_VERIFIED)
  assert_eq(eng3.last_sig_len(), 64)
  assert_eq(
    verify_candidate_with_mem(3, 33, msg.length(), 64, fn(a) { mem3.buf[a] }),
    WS_OK,
  )

  // Second sign_once and second begin MUST fail with ERR_SINGLE_ATTEMPT_VIOLATION (-10)
  assert_eq(
    eng3.sign_once_with_mem(fn(a) { mem3.buf[a] }, fn(a, b) { mem3.buf[a] = b }),
    ERR_SINGLE_ATTEMPT_VIOLATION,
  )
  assert_eq(eng3.begin(3, 33, msg.length(), 256, 0), ERR_SINGLE_ATTEMPT_VIOLATION)

  // Clear wipes secret arena & locks out further calls; CLEARED (3) stays terminal!
  assert_eq(eng3.clear(), WS_OK)
  mem3.wipe_secret_arena()
  assert_eq(eng3.state(), WS_STATE_CLEARED)
  assert_eq(eng3.last_sig_len(), 0)
  assert_eq(ct_or_reduce_slice(mem3.buf, WS_SECRET_BASE, WS_SECRET_LEN), 0)
  assert_eq(eng3.begin(3, 33, msg.length(), 256, 0), ERR_SINGLE_ATTEMPT_VIOLATION)
  assert_eq(eng3.state(), WS_STATE_CLEARED)
  assert_eq(
    eng3.sign_once_with_mem(fn(a) { mem3.buf[a] }, fn(a, b) { mem3.buf[a] = b }),
    ERR_SINGLE_ATTEMPT_VIOLATION,
  )
  assert_eq(eng3.state(), WS_STATE_CLEARED)

  // 3. Profile 4 (Secp256k1TranscriptStrictDer): out-of-range slot [64..96) fails closed
  //    and valid fresh 256B entropy signs & round-trips strict DER!
  let eng4_bad = WasmSignerEngine::new()
  let mem4_bad = MockLinearMem::new()
  let ent4_bad = make_valid_test_entropy(4)
  for i = 64; i < 96; i = i + 1 {
    ent4_bad[i] = b'\xFF'
  }
  mem4_bad.write_bytes(WS_SECRET_KEY_PTR, sk32)
  mem4_bad.write_fixed(WS_ENTROPY_PTR, ent4_bad)
  mem4_bad.write_bytes(WS_PUBKEY_IN_PTR, pk33)
  mem4_bad.write_bytes(WS_TRANSCRIPT_PTR, msg)
  assert_eq(eng4_bad.begin(4, 33, msg.length(), 256, 0), WS_OK)
  assert_eq(
    eng4_bad.sign_once_with_mem(
      fn(a) { mem4_bad.buf[a] },
      fn(a, b) { mem4_bad.buf[a] = b },
    ),
    ERR_ENTROPY_INVALID,
  )
  assert_eq(ct_or_reduce_slice(mem4_bad.buf, WS_ENTROPY_PTR, WS_ENTROPY_LEN), 0)

  let eng4 = WasmSignerEngine::new()
  let mem4 = MockLinearMem::new()
  let ent4 = make_valid_test_entropy(4)
  mem4.write_bytes(WS_SECRET_KEY_PTR, sk32)
  mem4.write_fixed(WS_ENTROPY_PTR, ent4)
  mem4.write_bytes(WS_PUBKEY_IN_PTR, pk33)
  mem4.write_bytes(WS_TRANSCRIPT_PTR, msg)
  assert_eq(eng4.begin(4, 33, msg.length(), 256, 0), WS_OK)
  assert_eq(
    eng4.sign_once_with_mem(fn(a) { mem4.buf[a] }, fn(a, b) { mem4.buf[a] = b }),
    WS_OK,
  )
  assert_eq(ct_or_reduce_slice(mem4.buf, WS_ENTROPY_PTR, WS_ENTROPY_LEN), 0)
  let der_len = eng4.last_sig_len()
  assert_true(der_len >= 68 && der_len <= 72)
  assert_eq(
    verify_candidate_with_mem(4, 33, msg.length(), der_len, fn(a) { mem4.buf[a] }),
    WS_OK,
  )

  // 4. Profile 5 (Secp256k1Cip49Digest): requires prehash flag bit 0, does NOT re-hash 32B digest!
  let digest32 = @codec.sha256_bytes(b"cip49-authorized-digest-input")
  // Missing prehash flag rejected:
  let eng5_noflag = WasmSignerEngine::new()
  assert_eq(eng5_noflag.begin(5, 33, 32, 256, 0), ERR_UNAUTHORIZED_PREHASH)
  // Prehash flag on P-256 rejected:
  let eng1_badflag = WasmSignerEngine::new()
  assert_eq(eng1_badflag.begin(1, 65, 10, 0, WS_FLAG_PREHASH_CAP), ERR_UNAUTHORIZED_PREHASH)
  // Valid profile 5 with prehash flag bit 0:
  let eng5 = WasmSignerEngine::new()
  let mem5 = MockLinearMem::new()
  mem5.write_bytes(WS_SECRET_KEY_PTR, sk32)
  mem5.write_fixed(WS_ENTROPY_PTR, make_valid_test_entropy(5))
  mem5.write_bytes(WS_PUBKEY_IN_PTR, pk33)
  mem5.write_bytes(WS_DIGEST_IN_PTR, digest32)
  assert_eq(eng5.begin(5, 33, 32, 256, WS_FLAG_PREHASH_CAP), WS_OK)
  assert_eq(
    eng5.sign_once_with_mem(fn(a) { mem5.buf[a] }, fn(a, b) { mem5.buf[a] = b }),
    WS_OK,
  )
  let cip49_sig = mem5.read_bytes(WS_SIG_OUT_PTR, 64)
  assert_true(@ecdsa.verify_secp256k1_cip49_typed(pk33, digest32, cip49_sig).is_valid())
  // Prove digest was NOT re-hashed: verifying against SHA-256(digest32) MUST fail!
  let double_hashed = @codec.sha256_bytes(digest32)
  assert_false(
    @ecdsa.verify_secp256k1_cip49_typed(pk33, double_hashed, cip49_sig).is_valid(),
  )

  // 5. Profile 6 (Bip340Message32)
  let eng6 = WasmSignerEngine::new()
  let mem6 = MockLinearMem::new()
  let msg32 = @codec.sha256_bytes(b"bip340-32-byte-message")
  mem6.write_bytes(WS_SECRET_KEY_PTR, sk32)
  mem6.write_fixed(WS_ENTROPY_PTR, make_valid_test_entropy(6))
  mem6.write_bytes(WS_PUBKEY_IN_PTR, pk32)
  mem6.write_bytes(WS_DIGEST_IN_PTR, msg32)
  assert_eq(eng6.begin(6, 32, 32, 256, 0), WS_OK)
  assert_eq(
    eng6.sign_once_with_mem(fn(a) { mem6.buf[a] }, fn(a, b) { mem6.buf[a] = b }),
    WS_OK,
  )
  assert_eq(
    verify_candidate_with_mem(6, 32, 32, 64, fn(a) { mem6.buf[a] }),
    WS_OK,
  )

  // 6. NEGATIVE CONTROL: wrong pubkey mismatch rejected with ERR_KEY_MISMATCH
  let eng_badpk = WasmSignerEngine::new()
  let mem_badpk = MockLinearMem::new()
  let wrong_pk33 = @curve.generator_secp256k1().to_sec1_compressed()
  mem_badpk.write_bytes(WS_SECRET_KEY_PTR, sk32)
  mem_badpk.write_fixed(WS_ENTROPY_PTR, make_valid_test_entropy(9))
  mem_badpk.write_bytes(WS_PUBKEY_IN_PTR, wrong_pk33)
  mem_badpk.write_bytes(WS_TRANSCRIPT_PTR, msg)
  assert_eq(eng_badpk.begin(3, 33, msg.length(), 256, 0), WS_OK)
  assert_eq(
    eng_badpk.sign_once_with_mem(
      fn(a) { mem_badpk.buf[a] },
      fn(a, b) { mem_badpk.buf[a] = b },
    ),
    ERR_KEY_MISMATCH,
  )

  // 7. NEGATIVE CONTROL: exhausted rejection-sampling pool -> ERR_ENTROPY_INVALID
  let eng_exh = WasmSignerEngine::new()
  let mem_exh = MockLinearMem::new()
  let ent_exh = FixedArray::make(256, b'\xFF')
  mem_exh.write_bytes(WS_SECRET_KEY_PTR, sk32)
  mem_exh.write_fixed(WS_ENTROPY_PTR, ent_exh)
  mem_exh.write_bytes(WS_PUBKEY_IN_PTR, pk33)
  mem_exh.write_bytes(WS_TRANSCRIPT_PTR, msg)
  assert_eq(eng_exh.begin(3, 33, msg.length(), 256, 0), WS_OK)
  assert_eq(
    eng_exh.sign_once_with_mem(
      fn(a) { mem_exh.buf[a] },
      fn(a, b) { mem_exh.buf[a] = b },
    ),
    ERR_ENTROPY_INVALID,
  )

  // 8. NEGATIVE CONTROL: short entropy & transcript > 1 MiB rejected in begin
  assert_eq(WasmSignerEngine::new().begin(3, 33, 10, 255, 0), ERR_ENTROPY_INVALID)
  assert_eq(
    WasmSignerEngine::new().begin(3, 33, WS_TRANSCRIPT_MAX + 1, 256, 0),
    ERR_INVALID_REQUEST,
  )
  assert_eq(WasmSignerEngine::new().begin(99, 33, 10, 256, 0), ERR_UNSUPPORTED_PROFILE)
}

///|
test "BIP-340 wrong-parity mutant and entropy all-zero slice matrix fail closed" {
  // BIP-340 vector 1 has odd R.y (or verify a nonce whose R.y is odd and confirm un-negated k' fails verify!)
  let sk = must_hex_fixed32(
    "b7e151628aed2a6abf7158809cf4f3c762e7160f38b4da56a784d9045190cfef",
  )
  let pk = must_hex_bytes(
    "dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659",
  )
  let msg = must_hex_bytes(
    "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89",
  )

  // Find an explicit reduced nonce k' where R = [k']G has ODD affine Y (k' = 1 => G.y ends in 0xB8 even; try small k')
  let d_prime_u = u256_from_be_fixed(sk, 0)
  let d_prime_nz = @field.NonZeroScalarSecp256k1::from_u256_checked(d_prime_u).unwrap()
  let p_pt = @curve.scalar_mul_base_public_secp256k1(d_prime_nz.to_fn())
    .to_affine()
    .unwrap()
  let d_eff = @field.NonZeroScalarSecp256k1::ct_select(
    p_pt.y().is_odd_choice(),
    d_prime_nz.neg(),
    d_prime_nz,
  )
  let mut odd_k_u = @core.U256::from_u64(1UL)
  let mut found_odd = false
  for cand = 1UL; cand < 32UL; cand = cand + 1UL {
    let cu = @core.U256::from_u64(cand)
    let pt = @curve.scalar_mul_base_public_secp256k1(
        @field.FnSecp256k1::from_u256_checked(cu).unwrap(),
      )
      .to_affine()
      .unwrap()
    if pt.y().is_odd_choice().to_bool() {
      odd_k_u = cu
      found_odd = true
      break
    }
  }
  assert_true(found_odd)
  let k_nz = @field.NonZeroScalarSecp256k1::from_u256_checked(odd_k_u).unwrap()
  let r_pt = @curve.scalar_mul_base_public_secp256k1(k_nz.to_fn())
    .to_affine()
    .unwrap()
  assert_true(r_pt.y().is_odd_choice().to_bool())
  let rx_bytes = r_pt.x().to_be_bytes()
  let rx_fixed = FixedArray::make(32, b'\x00')
  let pk_fixed = FixedArray::make(32, b'\x00')
  let msg_fixed = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    rx_fixed[i] = rx_bytes[i]
    pk_fixed[i] = pk[i]
    msg_fixed[i] = msg[i]
  }
  let e = bip340_derive_challenge_e(rx_fixed, pk_fixed, msg_fixed)
  let d0 = ZeroShareScalar::from_one_based_u256(@core.U256::from_u64(42UL)).unwrap()

  // Clean counterpart: negates k_nz when R.y is odd -> verifies!
  let s_good = compute_shared_bip340_s(k_nz.neg(), d_eff, e, d0)
  let sig_good = encode_p1363_64(rx_bytes, s_good.to_be_bytes())
  assert_eq(verify_candidate_bytes(Bip340Message32, pk, msg, sig_good), WS_OK)

  // NEGATIVE CONTROL (wrong BIP-340 parity mutant): fails to negate k_nz -> rejected!
  let s_bad_parity = compute_shared_bip340_s(k_nz, d_eff, e, d0)
  let sig_bad_parity = encode_p1363_64(rx_bytes, s_bad_parity.to_be_bytes())
  assert_eq(
    verify_candidate_bytes(Bip340Message32, pk, msg, sig_bad_parity),
    ERR_VERIFY_FAILED,
  )

  // All-zero required entropy slice matrix: every disjoint slice covering [0..256)
  // zeroed -> ERR_ENTROPY_INVALID!
  let slices : Array[(Int, Int)] = [
    (0, 32),
    (32, 16),
    (48, 16),
    (64, 32),
    (96, 32),
    (128, 32),
    (160, 32),
    (192, 32),
    (224, 32),
  ]
  for pair in slices {
    let (off, len) = pair
    let ent = make_valid_test_entropy(12)
    wipe_bytes_range(ent, off, len)
    assert_eq(sign_bip340_blinded(sk, ent, pk, msg), Err(ERR_ENTROPY_INVALID))
  }
}

///|
test "Regression: ephemeral keygen consumes ENTROPY_PTR, independent [d]G/[k]G blinds, full draw wipe, and terminal CLEARED" {
  // 1. Keygen followed by begin + sign_once WITHOUT refilling ENTROPY_PTR MUST return ERR_ENTROPY_INVALID (-16).
  let mem = MockLinearMem::new()
  let eng = WasmSignerEngine::new()
  let ent_kg = make_valid_test_entropy(31)
  mem.write_fixed(WS_ENTROPY_PTR, ent_kg)
  assert_eq(
    eng.keygen_secp256k1_with_mem(
      3,
      fn(a) { mem.buf[a] },
      fn(a, b) { mem.buf[a] = b },
    ),
    WS_OK,
  )
  assert_eq(ct_or_reduce_slice(mem.buf, WS_ENTROPY_PTR, WS_ENTROPY_LEN), 0)
  let sk_ephem = mem.read_bytes(WS_SECRET_KEY_PTR, 32)
  let pk_ephem = mem.read_bytes(WS_PUBKEY_OUT_PTR, 33)
  let msg = b"ephemeral-refill-regression-msg"
  mem.write_bytes(WS_PUBKEY_IN_PTR, pk_ephem)
  mem.write_bytes(WS_TRANSCRIPT_PTR, msg)
  assert_eq(eng.begin(3, 33, msg.length(), 256, 0), WS_OK)
  assert_eq(
    eng.sign_once_with_mem(fn(a) { mem.buf[a] }, fn(a, b) { mem.buf[a] = b }),
    ERR_ENTROPY_INVALID,
  )

  // 2. With an independent fresh entropy refill after keygen, hedging_a != secret_key and signing succeeds!
  let mem2 = MockLinearMem::new()
  let eng2 = WasmSignerEngine::new()
  let ent_kg2 = make_valid_test_entropy(37)
  mem2.write_fixed(WS_ENTROPY_PTR, ent_kg2)
  assert_eq(
    eng2.keygen_secp256k1_with_mem(
      3,
      fn(a) { mem2.buf[a] },
      fn(a, b) { mem2.buf[a] = b },
    ),
    WS_OK,
  )
  let sk2 = mem2.read_bytes(WS_SECRET_KEY_PTR, 32)
  let pk2 = mem2.read_bytes(WS_PUBKEY_OUT_PTR, 33)
  let ent_sign2 = make_valid_test_entropy(41)
  // Confirm hedging_a [0..32) differs from secret key sk2!
  assert_false(ct_eq_fixed_and_bytes(ent_sign2, 0, sk2, 32))
  mem2.write_fixed(WS_ENTROPY_PTR, ent_sign2)
  mem2.write_bytes(WS_PUBKEY_IN_PTR, pk2)
  mem2.write_bytes(WS_TRANSCRIPT_PTR, msg)
  assert_eq(eng2.begin(3, 33, msg.length(), 256, 0), WS_OK)
  assert_eq(
    eng2.sign_once_with_mem(fn(a) { mem2.buf[a] }, fn(a, b) { mem2.buf[a] = b }),
    WS_OK,
  )
  assert_eq(ct_or_reduce_slice(mem2.buf, WS_ENTROPY_PTR, WS_ENTROPY_LEN), 0)

  // 3. Independent [d]G vs [k]G blinding draws & complete mutable limb buffer wipe.
  let draws = draw_signing_blinding(make_valid_test_entropy(59)).unwrap()
  assert_true(
    draws.r1_nonce_limbs[0] != draws.r1_pub_limbs[0] ||
    draws.r1_nonce_limbs[1] != draws.r1_pub_limbs[1],
  )
  assert_false(@field.fe9_secp_eq(draws.lambda1_nonce, draws.lambda1_pub))
  assert_false(@field.fe9_secp_eq(draws.lambda2_nonce, draws.lambda2_pub))
  assert_false(@field.fe9_secp_is_zero(draws.lambda1_nonce))
  assert_false(@field.fe9_secp_is_zero(draws.lambda2_nonce))
  assert_false(@field.fe9_secp_is_zero(draws.lambda1_pub))
  assert_false(@field.fe9_secp_is_zero(draws.lambda2_pub))
  draws.wipe()
  assert_eq(ct_or_reduce_slice(draws.hedging_a, 0, 32), 0)
  assert_eq(
    draws.r1_nonce_limbs[0] |
    draws.r1_nonce_limbs[1] |
    draws.r1_nonce_limbs[2] |
    draws.r1_nonce_limbs[3],
    0U,
  )
  assert_eq(
    draws.r1_pub_limbs[0] |
    draws.r1_pub_limbs[1] |
    draws.r1_pub_limbs[2] |
    draws.r1_pub_limbs[3],
    0U,
  )
  assert_true(@field.fe9_secp_is_zero(draws.lambda1_nonce))
  assert_true(@field.fe9_secp_is_zero(draws.lambda2_nonce))
  assert_true(@field.fe9_secp_is_zero(draws.lambda1_pub))
  assert_true(@field.fe9_secp_is_zero(draws.lambda2_pub))
  assert_eq(
    draws.inv_mask_b_limbs[0] |
    draws.inv_mask_b_limbs[1] |
    draws.inv_mask_b_limbs[2] |
    draws.inv_mask_b_limbs[3],
    0UL,
  )
  assert_eq(
    draws.share_d0_limbs[0] |
    draws.share_d0_limbs[1] |
    draws.share_d0_limbs[2] |
    draws.share_d0_limbs[3],
    0UL,
  )

  let pdraws = draw_pubkey_blinding(make_valid_test_entropy(61)).unwrap()
  assert_false(@field.fe9_secp_is_zero(pdraws.lambda1))
  assert_false(@field.fe9_secp_is_zero(pdraws.lambda2))
  pdraws.wipe()
  assert_true(@field.fe9_secp_is_zero(pdraws.lambda1))
  assert_true(@field.fe9_secp_is_zero(pdraws.lambda2))

  // 4. CLEARED (3) stays terminal on clear(); begin(); state() == 3.
  let eng_clear = WasmSignerEngine::new()
  assert_eq(eng_clear.clear(), WS_OK)
  assert_eq(eng_clear.state(), WS_STATE_CLEARED)
  assert_eq(eng_clear.begin(3, 33, 10, 256, 0), ERR_SINGLE_ATTEMPT_VIOLATION)
  assert_eq(eng_clear.state(), WS_STATE_CLEARED)

  // 5. ABI secret wipe range matches WS_SECRET_BASE/WS_SECRET_LEN constants.
  assert_true(@prove.abi_secret_wipe_range_ok(WS_SECRET_BASE, WS_SECRET_LEN))
  assert_true(@prove.abi_layout_disjoint_and_bounded())
  ignore(sk_ephem)
}

///|
test "WasmSignerEngine P-256 profiles 1 and 2 run end-to-end with entropy_len=0" {
  let d_p256 = @field.NonZeroScalarP256::from_u256_checked(
    @core.U256::from_hex_be(
      "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
    ).unwrap(),
  ).unwrap()
  let pk_uncomp = @curve.scalar_mul_base_public_p256(d_p256.to_fn())
    .to_affine()
    .unwrap()
    .to_sec1_uncompressed()
  let transcript = b"selune-engine-p256-e2e"
  let digest = @codec.sha256_digest(transcript)
  let z = @field.bits2int_mod_n_p256(digest)
  let k_p256 = @field.NonZeroScalarP256::from_u256_checked(
    @core.U256::from_u64(0x123456789ABCDEFUL),
  ).unwrap()
  let r_nz = @field.fp_to_fn_p256(
      @curve.scalar_mul_base_public_p256(k_p256.to_fn()).to_affine().unwrap().x(),
    )
    .to_nonzero()
    .unwrap()
  let s_nz = k_p256.inv().to_fn().mul(z.add(r_nz.to_fn().mul(d_p256.to_fn())))
    .to_nonzero()
    .unwrap()
  let raw_p1363 = encode_p1363_64(r_nz.to_be_bytes(), s_nz.to_be_bytes())

  for prof_id in [1, 2] {
    let eng = WasmSignerEngine::new()
    let mem = MockLinearMem::new()
    mem.write_bytes(WS_PUBKEY_IN_PTR, pk_uncomp)
    mem.write_bytes(WS_TRANSCRIPT_PTR, transcript)
    mem.write_bytes(WS_RAW_SIG_IN_PTR, raw_p1363)
    assert_eq(eng.begin(prof_id, 65, transcript.length(), 0, 0), WS_OK)
    assert_eq(
      eng.sign_once_with_mem(fn(a) { mem.buf[a] }, fn(a, b) { mem.buf[a] = b }),
      WS_OK,
    )
    let sig_len = eng.last_sig_len()
    if prof_id == 1 {
      assert_eq(sig_len, 64)
    } else {
      assert_true(sig_len >= 68 && sig_len <= 72)
    }
    assert_eq(
      verify_candidate_with_mem(
        prof_id,
        65,
        transcript.length(),
        sig_len,
        fn(a) { mem.buf[a] },
      ),
      WS_OK,
    )
    assert_eq(eng.clear(), WS_OK)
  }
}

///|
test "SF-01: WASM RFC 6979 branchless fixed window skips natural P-256 first-candidate rejection and rejects arbitrary orders" {
  assert_eq(HEDGED_RFC6979_FIXED_EXTRA_ROUNDS, 4)

  let x_one = @core.U256::one()
  let dig_u = @core.U256::from_hex_be(
    "0000000000000000000000000000000000000000000000000000000094695db3",
  ).unwrap()
  let digest32 = FixedArray::make(32, b'\x00')
  u256_to_be_fixed(dig_u, digest32, 0)

  // Independently confirm DRBG step 0 produces the rejected candidate >= p256_n.
  let v = FixedArray::make(32, b'\x01')
  let k = FixedArray::make(32, b'\x00')
  let seed = FixedArray::make(97, b'\x00')
  u256_to_be_fixed(x_one, seed, 33)
  u256_to_be_fixed(dig_u, seed, 65)
  copy_fixed_slice(seed, 0, v, 0, 32)
  seed[32] = b'\x00'
  ws_hmac_sha256_k32(k, seed, 97, k)
  ws_hmac_sha256_k32(k, v, 32, v)
  copy_fixed_slice(seed, 0, v, 0, 32)
  seed[32] = b'\x01'
  ws_hmac_sha256_k32(k, seed, 97, k)
  ws_hmac_sha256_k32(k, v, 32, v)
  ws_hmac_sha256_k32(k, v, 32, v)
  let rejected_cand0 = u256_from_be_fixed(v, 0)
  assert_eq(
    rejected_cand0.to_hex_be(),
    "ffffffff9ce94cb75a9d00b77d5e9bfb28c75875e806fcd298a4c856499489c4",
  )
  assert_false(@core.ct_lt_u256(rejected_cand0, @field.p256_n()).to_bool())

  // Branchless fixed-window derivation must skip rejected_cand0 and emit exact step-1 candidate.
  let k0 = rfc6979_sha256_core_internal(
    x_one,
    digest32,
    @field.p256_n(),
    None,
    0,
  ).unwrap()
  assert_not_eq(k0.to_hex_be(), rejected_cand0.to_hex_be())
  assert_eq(
    k0.to_hex_be(),
    "3568cf63ebe2ada21805fe18189ea4b7212d1fe8cf877a7375b97154b5ada988",
  )
  // retry_idx=1 and retry_idx=2 confirm `accepted` did not increment on rejected step 0.
  let k1 = rfc6979_sha256_core_internal(
    x_one,
    digest32,
    @field.p256_n(),
    None,
    1,
  ).unwrap()
  assert_eq(
    k1.to_hex_be(),
    "848559d3ade62332edff8132394d0ee85fa9388675b91a19a6936cad1015806e",
  )
  let k2 = rfc6979_sha256_core_internal(
    x_one,
    digest32,
    @field.p256_n(),
    None,
    2,
  ).unwrap()
  assert_eq(
    k2.to_hex_be(),
    "155805b6d358e1a2786cb568eadc9acb05eeb15a0e973f0b964c7984590fc7b4",
  )

  // Arbitrary / unsupported orders MUST be rejected with ERR_INVALID_REQUEST.
  let bad_orders : Array[@core.U256] = [
    @core.U256::zero(),
    @core.U256::one(),
    @core.U256::from_u64(0x12345UL),
    @field.p256_n().sbb(@core.U256::one(), 0UL).value,
    @field.secp256k1_n().sbb(@core.U256::one(), 0UL).value,
  ]
  for bad_order in bad_orders {
    assert_eq(
      rfc6979_sha256_core_internal(x_one, digest32, bad_order, None, 0),
      Err(ERR_INVALID_REQUEST),
    )
  }
}

///|
test "R7: 384-bit signed all-bits comb table (256 affine points) matches independent curve arithmetic" {
  assert_eq(k_comb6x64_subtables.length(), COMB6X64_SUBTABLES)
  for j = 0; j < COMB6X64_SUBTABLES; j = j + 1 {
    assert_eq(
      k_comb6x64_subtables[j].length(),
      COMB6X64_ENTRIES_PER_SUBTABLE * COMB6X64_POINT_BYTES,
    )
  }
  // Compute 2^(64*r) mod n for r = 0..5 via repeated squaring in FnSecp256k1.
  let two = @field.FnSecp256k1::from_u64(2UL)
  let mut p64 = @field.FnSecp256k1::one()
  for _i = 0; _i < 64; _i = _i + 1 {
    p64 = p64.mul(two)
  }
  let mut p8 = @field.FnSecp256k1::one()
  for _i = 0; _i < 8; _i = _i + 1 {
    p8 = p8.mul(two)
  }
  let teeth : Array[@field.FnSecp256k1] = [
    @field.FnSecp256k1::one(),
    p64,
    p64.mul(p64),
    p64.mul(p64).mul(p64),
    p64.mul(p64).mul(p64).mul(p64),
    p64.mul(p64).mul(p64).mul(p64).mul(p64),
  ]

  let px = @field.fe9_secp_zero()
  let py = @field.fe9_secp_zero()
  let neg_y = @field.fe9_secp_zero()
  let mut scale = @field.FnSecp256k1::one()
  for j = 0; j < COMB6X64_SUBTABLES; j = j + 1 {
    for e = 0; e < COMB6X64_ENTRIES_PER_SUBTABLE; e = e + 1 {
      let mut s = teeth[5]
      for r = 0; r < 5; r = r + 1 {
        if ((e >> r) & 1) == 1 {
          s = s.add(teeth[r])
        } else {
          s = s.sub(teeth[r])
        }
      }
      s = s.mul(scale)
      assert_false(s.is_zero_choice().to_bool())
      let expected = @curve.scalar_mul_base_public_secp256k1(s)
        .to_affine()
        .unwrap()
      // Positive lookup
      comb6x64_ct_lookup_affine(j, e, 0UL, px, py, neg_y)
      let got_pos = @curve.AffinePointSecp256k1::from_coords_checked(
        @field.fe9_secp_to_fp(px),
        @field.fe9_secp_to_fp(py),
      ).unwrap()
      assert_eq(got_pos, expected)
      // Negative lookup (branchless y negation)
      comb6x64_ct_lookup_affine(
        j,
        e,
        0xFFFF_FFFF_FFFF_FFFFUL,
        px,
        py,
        neg_y,
      )
      let got_neg = @curve.AffinePointSecp256k1::from_coords_checked(
        @field.fe9_secp_to_fp(px),
        @field.fe9_secp_to_fp(py),
      ).unwrap()
      assert_eq(got_neg, expected.neg())
    }
    scale = scale.mul(p8)
  }
  @field.fe9_secp_wipe(px)
  @field.fe9_secp_wipe(py)
  @field.fe9_secp_wipe(neg_y)
}

///|
test "R7: complete RCB Alg 8 mixed addition handles O+Q, lam*Q+Q, lam*(-Q)+Q, and aliasing" {
  let ws = RcbHomogWs::new()
  let g_aff = @curve.generator_secp256k1()
  let g_neg_aff = g_aff.neg()
  let gx = @field.fe9_secp_zero()
  let gy = @field.fe9_secp_zero()
  @field.fe9_secp_from_fp(gx, g_aff.x())
  @field.fe9_secp_from_fp(gy, g_aff.y())
  let lam1 = @field.FpSecp256k1::from_u64(0x1357_9BDF_2468_ACE0UL)
  let lam2 = @field.FpSecp256k1::from_u64(0xFEDC_BA98_7654_3211UL)

  // 1. Randomized O + G == G (including out aliasing p!)
  let acc = HomogPointSecp256k1::identity()
  assert_eq(acc.scale_homogeneous(lam1), Ok(()))
  rcb_alg8_add_mixed_homog(acc, acc, gx, gy, ws)
  assert_eq(acc.to_affine(), Ok(g_aff))

  // 2. Randomized G + G == 2G (complete doubling case!)
  assert_eq(acc.scale_homogeneous(lam2), Ok(()))
  rcb_alg8_add_mixed_homog(acc, acc, gx, gy, ws)
  let expected_2g = @curve.ProjectivePointSecp256k1::generator()
    .double()
    .to_affine()
    .unwrap()
  assert_eq(acc.to_affine(), Ok(expected_2g))

  // 3. Randomized (-G) + G == O (complete inverse pair!)
  let neg_pt = HomogPointSecp256k1::from_affine(g_neg_aff)
  assert_eq(neg_pt.scale_homogeneous(lam1), Ok(()))
  rcb_alg8_add_mixed_homog(neg_pt, neg_pt, gx, gy, ws)
  assert_true(neg_pt.is_valid_point())
  assert_true(neg_pt.proj_equiv(HomogPointSecp256k1::identity()))
  assert_eq(neg_pt.to_affine(), Err(ERR_ZERO_COMPONENT))

  // 4. Subsequent O + G recovers G cleanly
  rcb_alg8_add_mixed_homog(neg_pt, neg_pt, gx, gy, ws)
  assert_eq(neg_pt.to_affine(), Ok(g_aff))

  acc.wipe()
  neg_pt.wipe()
  @field.fe9_secp_wipe(gx)
  @field.fe9_secp_wipe(gy)
  ws.wipe()
}

///|
test "R7: 384-bit blinded comb parity across boundary k, even/odd K, max r1=2^128-1, and SafeGCD30 inv(0)=0" {
  let n = @field.secp256k1_n()
  let n_minus_1 = n.sbb(@core.U256::one(), 0UL).value
  let n_minus_2 = n_minus_1.sbb(@core.U256::one(), 0UL).value
  let k_cases : Array[@core.U256] = [
    @core.U256::one(),
    @core.U256::from_u64(2UL),
    @core.U256::from_u64(3UL),
    n_minus_2,
    n_minus_1,
    @core.U256::from_hex_be(
      "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
    ).unwrap(),
  ]
  let r1_cases : Array[FixedArray[UInt]] = [
    [1U, 0U, 0U, 0U],
    [2U, 0U, 0U, 0U],
    [0xFFFF_FFFFU, 0xFFFF_FFFFU, 0xFFFF_FFFFU, 0xFFFF_FFFFU],
    [0xFFFF_FFFEU, 0xFFFF_FFFFU, 0xFFFF_FFFFU, 0xFFFF_FFFFU],
  ]
  let lam1 = @field.FpSecp256k1::from_u64(0x9E37_79B9_7F4A_7C15UL)
  let lam2 = @field.FpSecp256k1::from_u64(0xBF58_476D_1CE4_E5B9UL)

  for k in k_cases {
    let k_fn = @field.FnSecp256k1::from_u256_checked(k).unwrap()
    let expected = @curve.scalar_mul_base_public_secp256k1(k_fn)
      .to_affine()
      .unwrap()
    for r1 in r1_cases {
      let got = scalar_mul_base_widened_384_blinded(k, r1, lam1, lam2).unwrap()
      assert_eq(got, expected)
    }
  }

  // SafeGCD30 inv(0) == 0 fail-closed checks on both Fp (Fe9) and Fn.
  let z_in = @field.fe9_secp_zero()
  let z_out = @field.fe9_secp_zero()
  @field.fe9_secp_set_u64(z_out, 12345UL)
  @field.fe9_secp_inv_ct(z_out, z_in)
  assert_true(@field.fe9_secp_is_zero(z_out))
  assert_true(@field.FnSecp256k1::zero().inv_ct().is_zero_choice().to_bool())
}

///|
test "R1-14: bitsliced Boyar-Peralta AES-256 FIPS-197 C.3 + AES-256-GCM in-WASM envelope unwrap KATs and negative controls" {
  // 1. Spot-check Boyar-Peralta S-box corners + FIPS 197 Appendix C.3 AES-256 block vector
  assert_eq(aes_sbox_byte(b'\x00'), b'\x63')
  assert_eq(aes_sbox_byte(b'\x01'), b'\x7c')
  assert_eq(aes_sbox_byte(b'\x53'), b'\xed')
  assert_eq(aes_sbox_byte(b'\xFF'), b'\x16')

  let fips_key = must_hex_fixed32(
    "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f",
  )
  let fips_pt_b = must_hex_bytes("00112233445566778899aabbccddeeff")
  let fips_pt = FixedArray::make(16, b'\x00')
  for i = 0; i < 16; i = i + 1 {
    fips_pt[i] = fips_pt_b[i]
  }
  let rk = FixedArray::make(240, b'\x00')
  let fips_ct = FixedArray::make(16, b'\x00')
  aes256_expand_key(fips_key, rk)
  aes256_encrypt_block(rk, fips_pt, fips_ct)
  assert_eq(
    wb_bytes_from_fixed_slice(fips_ct, 0, 16),
    must_hex_bytes("8ea2b7ca516745bfeafc49904b496089"),
  )

  // 2. OpenSSL/NIST AES-256-GCM authenticated unwrap via linear-memory WasmSignerEngine
  let key_b = must_hex_bytes(
    "feffe9928665731c6d6a8f9467308308feffe9928665731c6d6a8f9467308308",
  )
  let iv_b = must_hex_bytes("cafebabefacedbaddecaf888")
  let aad_b = must_hex_bytes(
    "7b22646f6d61696e223a2253454c554e452d454e56454c4f50452d4141442d5631222c2265706f6368223a312c226b65794964223a226b31227d",
  )
  let ct_valid = must_hex_bytes(
    "8a3fb6b2e879b60d50057b010cdaa908e3be60e8237afafc5af7d7e726cf96375dd33ec423bfab64e0ed586681697434",
  )
  let expected_pt = must_hex_bytes(
    "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  )

  let mem = MockLinearMem::new()
  let eng = WasmSignerEngine::new()
  mem.write_bytes(WS_ENVELOPE_KEY_PTR, key_b)
  mem.write_bytes(WS_ENVELOPE_IV_PTR, iv_b)
  mem.write_bytes(WS_ENVELOPE_CT_PTR, ct_valid)
  mem.write_bytes(WS_ENVELOPE_AAD_PTR, aad_b)
  let rc = eng.unwrap_secp256k1_envelope_with_mem(
    aad_b.length(),
    fn(a) { mem.buf[a] },
    fn(a, b) { mem.buf[a] = b },
  )
  assert_eq(rc, WS_OK)
  assert_eq(mem.read_bytes(WS_SECRET_KEY_PTR, 32), expected_pt)
  // Envelope input slots MUST be zeroed immediately upon unwrap!
  assert_eq(
    ct_or_reduce_slice(
      mem.buf,
      WS_ENVELOPE_KEY_PTR,
      WS_ENVELOPE_SCRATCH_END - WS_ENVELOPE_KEY_PTR,
    ),
    0,
  )

  // End-to-end sign using the unwrapped in-memory scalar directly (zero JS copy!)
  let d_u = @core.U256::from_be_bytes(expected_pt).unwrap()
  let pk33 = @curve.scalar_mul_base_public_secp256k1(
      @field.FnSecp256k1::from_u256_checked(d_u).unwrap(),
    )
    .to_affine()
    .unwrap()
    .to_sec1_compressed()
  let digest32 = @codec.sha256_bytes(b"r1-14-in-wasm-unwrap-sign-check")
  mem.write_fixed(WS_ENTROPY_PTR, make_valid_test_entropy(14))
  mem.write_bytes(WS_PUBKEY_IN_PTR, pk33)
  mem.write_bytes(WS_DIGEST_IN_PTR, digest32)
  assert_eq(eng.begin(5, 33, 32, 256, WS_FLAG_PREHASH_CAP), WS_OK)
  assert_eq(
    eng.sign_once_with_mem(fn(a) { mem.buf[a] }, fn(a, b) { mem.buf[a] = b }),
    WS_OK,
  )
  let sig64 = mem.read_bytes(WS_SIG_OUT_PTR, 64)
  assert_true(@ecdsa.verify_secp256k1_cip49_typed(pk33, digest32, sig64).is_valid())
  assert_eq(eng.clear(), WS_OK)
  // Post-clear unwrap MUST fail closed with ERR_SINGLE_ATTEMPT_VIOLATION
  assert_eq(
    eng.unwrap_secp256k1_envelope_with_mem(
      aad_b.length(),
      fn(a) { mem.buf[a] },
      fn(a, b) { mem.buf[a] = b },
    ),
    ERR_SINGLE_ATTEMPT_VIOLATION,
  )

  // 3. Negative control: tampered tag -> ERR_ENVELOPE_AUTH_FAILED & SECRET_KEY_PTR zeroed!
  let bad_tag_arr = FixedArray::make(48, b'\x00')
  for i = 0; i < 48; i = i + 1 {
    bad_tag_arr[i] = ct_valid[i]
  }
  bad_tag_arr[47] = (bad_tag_arr[47].to_int() ^ 1).to_byte()
  let mem_bt = MockLinearMem::new()
  let eng_bt = WasmSignerEngine::new()
  mem_bt.write_bytes(WS_SECRET_KEY_PTR, Bytes::make(32, b'\xAA'))
  mem_bt.write_bytes(WS_ENVELOPE_KEY_PTR, key_b)
  mem_bt.write_bytes(WS_ENVELOPE_IV_PTR, iv_b)
  mem_bt.write_fixed(WS_ENVELOPE_CT_PTR, bad_tag_arr)
  mem_bt.write_bytes(WS_ENVELOPE_AAD_PTR, aad_b)
  assert_eq(
    eng_bt.unwrap_secp256k1_envelope_with_mem(
      aad_b.length(),
      fn(a) { mem_bt.buf[a] },
      fn(a, b) { mem_bt.buf[a] = b },
    ),
    ERR_ENVELOPE_AUTH_FAILED,
  )
  assert_eq(ct_or_reduce_slice(mem_bt.buf, WS_SECRET_KEY_PTR, 32), 0)
  assert_eq(eng_bt.state(), WS_STATE_FAILED)

  // 4. Negative control: tampered AAD -> ERR_ENVELOPE_AUTH_FAILED
  let bad_aad_arr = FixedArray::make(aad_b.length(), b'\x00')
  for i = 0; i < aad_b.length(); i = i + 1 {
    bad_aad_arr[i] = aad_b[i]
  }
  bad_aad_arr[0] = (bad_aad_arr[0].to_int() ^ 1).to_byte()
  let mem_ba = MockLinearMem::new()
  let eng_ba = WasmSignerEngine::new()
  mem_ba.write_bytes(WS_ENVELOPE_KEY_PTR, key_b)
  mem_ba.write_bytes(WS_ENVELOPE_IV_PTR, iv_b)
  mem_ba.write_bytes(WS_ENVELOPE_CT_PTR, ct_valid)
  mem_ba.write_fixed(WS_ENVELOPE_AAD_PTR, bad_aad_arr)
  assert_eq(
    eng_ba.unwrap_secp256k1_envelope_with_mem(
      aad_b.length(),
      fn(a) { mem_ba.buf[a] },
      fn(a, b) { mem_ba.buf[a] = b },
    ),
    ERR_ENVELOPE_AUTH_FAILED,
  )

  // 5. Negative control: authenticated ciphertext decrypting to 0 or secp256k1.n -> ERR_KEY_MISMATCH
  for bad_scalar_ct in [
    must_hex_bytes(
      "8b1cf3d561d27be251263e66857164e7e29d258faad137135bd49280af645bd8f3bda06773e81058d6ef4adf6191ecf0",
    ),
    must_hex_bytes(
      "74e30c2a9e2d841daed9c1997a8e9b195833f96905999728e406cc0c7f521a99e8da0455cf1655dd1322aac70b834cf5",
    ),
  ] {
    let mem_bs = MockLinearMem::new()
    let eng_bs = WasmSignerEngine::new()
    mem_bs.write_bytes(WS_ENVELOPE_KEY_PTR, key_b)
    mem_bs.write_bytes(WS_ENVELOPE_IV_PTR, iv_b)
    mem_bs.write_bytes(WS_ENVELOPE_CT_PTR, bad_scalar_ct)
    mem_bs.write_bytes(WS_ENVELOPE_AAD_PTR, aad_b)
    assert_eq(
      eng_bs.unwrap_secp256k1_envelope_with_mem(
        aad_b.length(),
        fn(a) { mem_bs.buf[a] },
        fn(a, b) { mem_bs.buf[a] = b },
      ),
      ERR_KEY_MISMATCH,
    )
    assert_eq(ct_or_reduce_slice(mem_bs.buf, WS_SECRET_KEY_PTR, 32), 0)
  }
}
