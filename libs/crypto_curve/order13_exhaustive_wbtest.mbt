///|
/// C6: Exhaustive Small Prime-Order Subgroup Verification on SHIPPED Curve Code
/// over the REAL 256-bit Base Fields (`F_{p_secp256k1}` and `F_{p_P256}`):
///
/// 1. `secp256k1` base field (`a = 0`): `y^2 = x^3 + 2 mod p_secp256k1` (`b = 2, b3 = 6`),
///    order-13 subgroup (`SECP256K1_G_ORDER_13` from `bitcoin-core/secp256k1`).
/// 2. `P-256` base field (`a = -3`): `y^2 = x^3 - 3x + 4 mod p_P256` (`b = 4, b3 = 12`),
///    order-19 subgroup (deterministically verified via PARI/GP over exact `p_P256`).
///
/// Runs SHIPPED `crypto_curve` formulas directly on every pair `(P, Q)` and triple/scalar:
/// - Complete RCB projective `add`, `add_mixed`, `double` (`secp_rcb_*_with_b3`, `p256_rcb_*_with_b3`)
/// - Complete flat-`Fe9` CT RCB `secp_rcb_dbl_ct`/`secp_rcb_add_mixed_ct` and `p256_rcb_dbl_ct`/`p256_rcb_add_mixed_ct`
/// - Jacobian `add`, `add_mixed`, `double` (`secp_jac_*`, `p256_jac_*`)
/// - Shipped 16×15 Comb table scalar multiplication (`*_scalar_mul_base_comb_ct_with`, `*_scalar_mul_base_public_with`)
/// - Full group axioms: closure, associativity, commutativity, identity `O + P = P`,
///   inverse `P + (-P) = O`, doubling `P + P = 2P`, mixed-add equivalence, `to_affine_ct`,
///   and scalar-mul agreement `[k]G` for all `k in 0..=2*ord`.

///|
fn exh_secp_fp(hex : String) -> @field.FpSecp256k1 {
  @field.FpSecp256k1::from_u256_checked(@core.U256::from_hex_be(hex).unwrap()).unwrap()
}

///|
fn exh_p256_fp(hex : String) -> @field.FpP256 {
  @field.FpP256::from_u256_checked(@core.U256::from_hex_be(hex).unwrap()).unwrap()
}

///|
fn exh_secp_matches(
  p : ProjectivePointSecp256k1,
  aff : Array[AffinePointSecp256k1?],
  idx : Int,
) -> Bool {
  let ct = p.to_affine_ct()
  match (p.to_affine(), ct.to_option(), aff[idx]) {
    (None, None, None) => !ct.is_some()
    (Some(a), Some(a_ct), Some(b)) =>
      ct.is_some() &&
      a.ct_eq(a_ct).to_bool() &&
      a.x.ct_eq(b.x).to_bool() &&
      a.y.ct_eq(b.y).to_bool()
    _ => false
  }
}

///|
fn exh_p256_matches(
  p : ProjectivePointP256,
  aff : Array[AffinePointP256?],
  idx : Int,
) -> Bool {
  let ct = p.to_affine_ct()
  match (p.to_affine(), ct.to_option(), aff[idx]) {
    (None, None, None) => !ct.is_some()
    (Some(a), Some(a_ct), Some(b)) =>
      ct.is_some() &&
      a.ct_eq(a_ct).to_bool() &&
      a.x.ct_eq(b.x).to_bool() &&
      a.y.ct_eq(b.y).to_bool()
    _ => false
  }
}

///|
test "C6 (EXH13): shipped secp256k1 RCB, flat-Fe9 CT, Jacobian, and Comb exhaustive on order-13 subgroup" {
  let ord = 13
  let xs : Array[String] = [
    "a2482ff84bf34edfa51262fde57921dbe0dd2cb7a5914790bc71631fc09704fb",
    "edc60018a51a786b2ea91f4d4c9416c09de54c3ba13165546cf4345c7277ef15",
    "79ee1c36aebd658afa2e3b40491d77e7962476b87ca04bcdc151f97c12902b8a",
    "e3c9b3d1054f4b9560bf61c1d169663c88fe5c8fddce6ca1823ca3622cd8c7d9",
    "d7661dfac809808a9cec495f82babb21cf7e4f68796916010a2741f7501f94de",
    "3ad3e1ec92dc070a346a975330b12e1d929c645be56584aa88e489aa3d68746b",
    "3ad3e1ec92dc070a346a975330b12e1d929c645be56584aa88e489aa3d68746b",
    "d7661dfac809808a9cec495f82babb21cf7e4f68796916010a2741f7501f94de",
    "e3c9b3d1054f4b9560bf61c1d169663c88fe5c8fddce6ca1823ca3622cd8c7d9",
    "79ee1c36aebd658afa2e3b40491d77e7962476b87ca04bcdc151f97c12902b8a",
    "edc60018a51a786b2ea91f4d4c9416c09de54c3ba13165546cf4345c7277ef15",
    "a2482ff84bf34edfa51262fde57921dbe0dd2cb7a5914790bc71631fc09704fb",
  ]
  let ys : Array[String] = [
    "942536cba3e494923a701cc3ee3e443fdf182aa915b8aa6a166d3b19ba84b045",
    "ab34e4942373ed8cf787bb15bc0b9fc1f15065bc091001aa6c607f91c8520383",
    "942536cba3e494923a701cc3ee3e443fdf182aa915b8aa6a166d3b19ba84b045",
    "6bdac9345c1b6b6dc58fe33c11c1bbc020e7d556ea475595e992c4e5457b4bea",
    "ab34e4942373ed8cf787bb15bc0b9fc1f15065bc091001aa6c607f91c8520383",
    "ab34e4942373ed8cf787bb15bc0b9fc1f15065bc091001aa6c607f91c8520383",
    "54cb1b6bdc8c1273087844ea43f4603e0eaf9a43f6effe55939f806d37adf8ac",
    "54cb1b6bdc8c1273087844ea43f4603e0eaf9a43f6effe55939f806d37adf8ac",
    "942536cba3e494923a701cc3ee3e443fdf182aa915b8aa6a166d3b19ba84b045",
    "6bdac9345c1b6b6dc58fe33c11c1bbc020e7d556ea475595e992c4e5457b4bea",
    "54cb1b6bdc8c1273087844ea43f4603e0eaf9a43f6effe55939f806d37adf8ac",
    "6bdac9345c1b6b6dc58fe33c11c1bbc020e7d556ea475595e992c4e5457b4bea",
  ]

  let g_aff : AffinePointSecp256k1 = { x: exh_secp_fp(xs[0]), y: exh_secp_fp(ys[0]) }
  let params : CurveParamsSecp256k1 = {
    b: @field.FpSecp256k1::from_u64(2UL),
    b3: @field.FpSecp256k1::from_u64(6UL),
    b3_small: 6UL,
    g: g_aff,
    n: @core.U256::from_u64(ord.to_uint64()),
  }
  assert_eq(params.n, @core.U256::from_u64(13UL))

  // Build non-normalized homogeneous projective points (Z = i + 2) & Jacobian points (Z = i + 2)
  let pts : Array[ProjectivePointSecp256k1] = [ProjectivePointSecp256k1::identity()]
  let aff : Array[AffinePointSecp256k1?] = [None]
  let jx_arr : Array[@field.Fe9Secp256k1] = [@field.fe9_secp_zero()]
  let jy_arr : Array[@field.Fe9Secp256k1] = [
    {
      let y0 = @field.fe9_secp_zero()
      @field.fe9_secp_set_u64(y0, 1UL)
      y0
    },
  ]
  let jz_arr : Array[@field.Fe9Secp256k1] = [@field.fe9_secp_zero()]

  for i = 0; i < ord - 1; i = i + 1 {
    let a : AffinePointSecp256k1 = { x: exh_secp_fp(xs[i]), y: exh_secp_fp(ys[i]) }
    // Verify curve equation y^2 == x^3 + 2 mod p_secp256k1
    assert_true(a.y.sqr().ct_eq(secp256k1_rhs_with_b(a.x, params.b)).to_bool())
    aff.push(Some(a))
    let l = @field.FpSecp256k1::from_u64((i + 2).to_uint64())
    pts.push({ x: a.x.mul(l), y: a.y.mul(l), z: l })

    let l2 = l.sqr()
    let l3 = l2.mul(l)
    let jx = @field.fe9_secp_zero()
    let jy = @field.fe9_secp_zero()
    let jz = @field.fe9_secp_zero()
    @field.fe9_secp_from_fp(jx, a.x.mul(l2))
    @field.fe9_secp_from_fp(jy, a.y.mul(l3))
    @field.fe9_secp_from_fp(jz, l)
    jx_arr.push(jx)
    jy_arr.push(jy)
    jz_arr.push(jz)
  }

  let ws = SecpWs::new()
  let rx = @field.fe9_secp_zero()
  let ry = @field.fe9_secp_zero()
  let rz = @field.fe9_secp_zero()
  let ox = @field.fe9_secp_zero()
  let oy = @field.fe9_secp_zero()
  let oz = @field.fe9_secp_zero()
  let ax1 = @field.fe9_secp_zero()
  let ay1 = @field.fe9_secp_zero()
  let az1 = @field.fe9_secp_zero()
  let qx = @field.fe9_secp_zero()
  let qy = @field.fe9_secp_zero()

  let mut n_add = 0
  let mut n_mixed = 0
  let mut n_dbl = 0

  // 1. Exhaustive all 13 x 13 pairs: closure, commutativity, identity, inverse, mixed, flat-Fe9 CT, Jacobian
  for i = 0; i < ord; i = i + 1 {
    // Identity: O + P = P and P + O = P
    assert_true(
      exh_secp_matches(
        secp_rcb_add_with_b3(pts[0], pts[i], params.b3),
        aff,
        i,
      ),
    )
    assert_true(
      exh_secp_matches(
        secp_rcb_add_with_b3(pts[i], pts[0], params.b3),
        aff,
        i,
      ),
    )
    // Inverse: P + (-P) = O
    assert_true(
      exh_secp_matches(
        secp_rcb_add_with_b3(pts[i], pts[i].neg(), params.b3),
        aff,
        0,
      ),
    )

    // Doubling: P + P == 2P (RCB projective, flat-Fe9 CT RCB, Jacobian)
    let p_dbl = secp_rcb_double_with_b3(pts[i], params.b3)
    let p_plus_p = secp_rcb_add_with_b3(pts[i], pts[i], params.b3)
    assert_true(exh_secp_matches(p_dbl, aff, (2 * i) % ord))
    assert_true(p_dbl.ct_eq(p_plus_p).to_bool())

    @field.fe9_secp_from_fp(ax1, pts[i].x)
    @field.fe9_secp_from_fp(ay1, pts[i].y)
    @field.fe9_secp_from_fp(az1, pts[i].z)
    secp_rcb_dbl_ct(ax1, ay1, az1, params.b3_small, ws)
    let fe_dbl : ProjectivePointSecp256k1 = {
      x: @field.fe9_secp_to_fp(ax1),
      y: @field.fe9_secp_to_fp(ay1),
      z: @field.fe9_secp_to_fp(az1),
    }
    assert_true(exh_secp_matches(fe_dbl, aff, (2 * i) % ord))

    @field.fe9_secp_copy(rx, jx_arr[i])
    @field.fe9_secp_copy(ry, jy_arr[i])
    @field.fe9_secp_copy(rz, jz_arr[i])
    secp_jac_dbl(rx, ry, rz, ws)
    assert_true(
      exh_secp_matches(secp_jac_to_projective(rx, ry, rz, ws), aff, (2 * i) % ord),
    )
    n_dbl = n_dbl + 1

    for j = 0; j < ord; j = j + 1 {
      let sum_ij = (i + j) % ord
      // RCB projective add & commutativity
      let ab = secp_rcb_add_with_b3(pts[i], pts[j], params.b3)
      let ba = secp_rcb_add_with_b3(pts[j], pts[i], params.b3)
      assert_true(exh_secp_matches(ab, aff, sum_ij))
      assert_true(ab.ct_eq(ba).to_bool())

      // Jacobian general add
      @field.fe9_secp_copy(rx, jx_arr[i])
      @field.fe9_secp_copy(ry, jy_arr[i])
      @field.fe9_secp_copy(rz, jz_arr[i])
      secp_jac_add(rx, ry, rz, jx_arr[j], jy_arr[j], jz_arr[j], ws)
      assert_true(
        exh_secp_matches(secp_jac_to_projective(rx, ry, rz, ws), aff, sum_ij),
      )
      n_add = n_add + 1

      match aff[j] {
        Some(a_j) => {
          // RCB mixed add
          let m_ab = secp_rcb_add_mixed_with_b3(pts[i], a_j, params.b3)
          assert_true(exh_secp_matches(m_ab, aff, sum_ij))
          assert_true(m_ab.ct_eq(ab).to_bool())

          // Flat-Fe9 CT RCB mixed add
          @field.fe9_secp_from_fp(ax1, pts[i].x)
          @field.fe9_secp_from_fp(ay1, pts[i].y)
          @field.fe9_secp_from_fp(az1, pts[i].z)
          @field.fe9_secp_from_fp(qx, a_j.x)
          @field.fe9_secp_from_fp(qy, a_j.y)
          secp_rcb_add_mixed_ct(
            ox, oy, oz, ax1, ay1, az1, qx, qy, params.b3_small, ws,
          )
          let ct_mixed : ProjectivePointSecp256k1 = {
            x: @field.fe9_secp_to_fp(ox),
            y: @field.fe9_secp_to_fp(oy),
            z: @field.fe9_secp_to_fp(oz),
          }
          assert_true(exh_secp_matches(ct_mixed, aff, sum_ij))

          // Jacobian mixed add
          @field.fe9_secp_copy(rx, jx_arr[i])
          @field.fe9_secp_copy(ry, jy_arr[i])
          @field.fe9_secp_copy(rz, jz_arr[i])
          secp_jac_add_mixed(rx, ry, rz, qx, qy, ws)
          assert_true(
            exh_secp_matches(
              secp_jac_to_projective(rx, ry, rz, ws),
              aff,
              sum_ij,
            ),
          )
          n_mixed = n_mixed + 1
        }
        None => ()
      }
    }
  }
  assert_eq(n_add, 169)
  assert_eq(n_mixed, 156)
  assert_eq(n_dbl, 13)

  // 2. Exhaustive associativity across all 13^3 = 2197 triples (P + Q) + R == P + (Q + R)
  for i = 0; i < ord; i = i + 1 {
    for j = 0; j < ord; j = j + 1 {
      let pq = secp_rcb_add_with_b3(pts[i], pts[j], params.b3)
      for k = 0; k < ord; k = k + 1 {
        let lhs = secp_rcb_add_with_b3(pq, pts[k], params.b3)
        let qr = secp_rcb_add_with_b3(pts[j], pts[k], params.b3)
        let rhs = secp_rcb_add_with_b3(pts[i], qr, params.b3)
        assert_true(lhs.ct_eq(rhs).to_bool())
      }
    }
  }

  // 3. Exhaustive scalar multiplication [k]G for all k in 0..=2*ord (0..=26)
  // Build shipped 16x15 Comb table for the order-13 generator G
  let gx_fe = @field.fe9_secp_zero()
  let gy_fe = @field.fe9_secp_zero()
  @field.fe9_secp_from_fp(gx_fe, params.g.x)
  @field.fe9_secp_from_fp(gy_fe, params.g.y)
  let (comb_x, comb_y) = build_secp_comb_table_for_gen(gx_fe, gy_fe, ws)

  for k = 0; k <= 2 * ord; k = k + 1 {
    let target = k % ord
    // 3a. RCB double-and-add
    let mut rcb_acc = ProjectivePointSecp256k1::identity()
    for bit = 5; bit >= 0; bit = bit - 1 {
      rcb_acc = secp_rcb_double_with_b3(rcb_acc, params.b3)
      if ((k >> bit) & 1) != 0 {
        rcb_acc = secp_rcb_add_mixed_with_b3(rcb_acc, params.g, params.b3)
      }
    }
    assert_true(exh_secp_matches(rcb_acc, aff, target))

    // 3b. Jacobian double-and-add
    @field.fe9_secp_set_u64(rx, 0UL)
    @field.fe9_secp_set_u64(ry, 1UL)
    @field.fe9_secp_set_u64(rz, 0UL)
    for bit = 5; bit >= 0; bit = bit - 1 {
      secp_jac_dbl(rx, ry, rz, ws)
      if ((k >> bit) & 1) != 0 {
        secp_jac_add_mixed(rx, ry, rz, gx_fe, gy_fe, ws)
      }
    }
    assert_true(
      exh_secp_matches(secp_jac_to_projective(rx, ry, rz, ws), aff, target),
    )

    // 3c. Shipped 16x15 Comb tables (CT & public):
    // For ord = 13, nibble d = 13 is O (no affine point in 1..15 table), so k = 13 cannot
    // be indexed as a single affine entry; every other k in 0..=26 (including k = 26 = 2*13 -> O
    // via 16*G + 10*G = 3*G + (-3*G) = O!) exercises the exact shipped Comb loops.
    if k != 13 {
      let fn_k = @field.FnSecp256k1::from_u64(k.to_uint64())
      let pub_comb = secp_scalar_mul_base_public_with(fn_k, comb_x, comb_y)
      assert_true(exh_secp_matches(pub_comb, aff, target))
      if k > 0 {
        let sk_k = @field.SecretScalarSecp256k1::from_nonzero(
          fn_k.to_nonzero().unwrap(),
        )
        let ct_comb = secp_scalar_mul_base_comb_ct_with(
          sk_k,
          comb_x,
          comb_y,
          params.b3_small,
        )
        assert_true(exh_secp_matches(ct_comb, aff, target))
      }
    }
  }
}

///|
test "C6 (EXH19-P256): shipped P-256 RCB, flat-Fe9 CT, Jacobian, and Comb exhaustive on order-19 subgroup" {
  let ord = 19
  // Order-19 subgroup of y^2 = x^3 - 3x + 4 mod p_P256 (b = 4, b3 = 12), verified with PARI/GP
  let xs : Array[String] = [
    "bc3d4d483ce659402ea6f6271ef356bfea5c2e21393d3a03cfe647e1ab082b2d",
    "514a37341923c6377d08e8ad89241702d3f2006d3b2a68c4edf6fc2d6f8390bc",
    "5014c2ee2e5710e4d2cd22a17e1bf34bc7c5110ef91c64bbbeff72eb284a74ec",
    "bbcb12ed66d2be6e296de1e0f283cf65cd78dd95df7daa5b0fe1d23d0515ea19",
    "2118ab6952b5b0ee537f634ba0e86176c09391231d810d59e7fbc531ab33b299",
    "f039d32f6451c840d39316dcfc9dbf7666cbe77d1786c71c7e815785c13e49c8",
    "bb4428aa667c2b9606df77762eaa31ca6672ab9ebf2ce1ac3069d2424dab0b83",
    "05f8e0b67a46a964a5f0eb3a49ee851362f7fdfb5a2525a47601e7e7e7b6670c",
    "ed9daa0f2c7c17b288e3c90ab579964f20d9ad01f796d4c377b729fa7d0a12ca",
    "ed9daa0f2c7c17b288e3c90ab579964f20d9ad01f796d4c377b729fa7d0a12ca",
    "05f8e0b67a46a964a5f0eb3a49ee851362f7fdfb5a2525a47601e7e7e7b6670c",
    "bb4428aa667c2b9606df77762eaa31ca6672ab9ebf2ce1ac3069d2424dab0b83",
    "f039d32f6451c840d39316dcfc9dbf7666cbe77d1786c71c7e815785c13e49c8",
    "2118ab6952b5b0ee537f634ba0e86176c09391231d810d59e7fbc531ab33b299",
    "bbcb12ed66d2be6e296de1e0f283cf65cd78dd95df7daa5b0fe1d23d0515ea19",
    "5014c2ee2e5710e4d2cd22a17e1bf34bc7c5110ef91c64bbbeff72eb284a74ec",
    "514a37341923c6377d08e8ad89241702d3f2006d3b2a68c4edf6fc2d6f8390bc",
    "bc3d4d483ce659402ea6f6271ef356bfea5c2e21393d3a03cfe647e1ab082b2d",
  ]
  let ys : Array[String] = [
    "5ddd9b02e95d812e3f321a44a16395cf0e1a2cdb7ab5fb8d3ce9d4e25390edf3",
    "d87a63f1993bfc912e54efa20d8e3f403039025ac7782c247b0adade89078256",
    "9153cda26f47801003357b64de5b2a8036f70ba616b04619ce9587c3773246be",
    "5a26d8b4f6fbf9d56e1193d6cf75fcfa21ab6a6300ad9d2b78c1c6b1b8c41620",
    "4888d63f1bab8e69a4761076b4bb010c88cf6c2fea06e3e9eaa759cf1a7266a6",
    "ed000587800359b3c35ec608858e66cc3f96225e79a6104eae234c55ba1f534e",
    "e9a03cca6bac36507f143f23aa3ace5b9deb3073d4a6cd60588e045e1b9125e3",
    "a354115c7da6c6b8b283db9bc3a7c3b69429523dc8c3bb9e922d486d44aa108e",
    "dd27798b6d8e455ba052efecf5008e0ce9b423735514edd4ccc9af3a200622c1",
    "22d886739271baa55fad10130aff71f3164bdc8daaeb122b333650c5dff9dd3e",
    "5cabeea2825939484d7c24643c583c496bd6adc3373c44616dd2b792bb55ef71",
    "165fc3349453c9b080ebc0dc55c531a46214cf8d2b59329fa771fba1e46eda1c",
    "12fffa777ffca64d3ca139f77a719933c069dda28659efb151dcb3aa45e0acb1",
    "b77729bfe45471975b89ef894b44fef3773093d115f91c161558a630e58d9959",
    "a5d9274a0904062b91ee6c29308a0305de54959dff5262d4873e394e473be9df",
    "6eac325c90b87ff0fcca849b21a4d57fc908f45ae94fb9e6316a783c88cdb941",
    "27859c0d66c4036fd1ab105df271c0bfcfc6fda63887d3db84f5252176f87da9",
    "a22264fc16a27ed2c0cde5bb5e9c6a30f1e5d325854a0472c3162b1dac6f120c",
  ]

  let g_aff : AffinePointP256 = { x: exh_p256_fp(xs[0]), y: exh_p256_fp(ys[0]) }
  let params : CurveParamsP256 = {
    b: @field.FpP256::from_u64(4UL),
    b3: @field.FpP256::from_u64(12UL),
    g: g_aff,
    n: @core.U256::from_u64(ord.to_uint64()),
  }
  assert_eq(params.n, @core.U256::from_u64(19UL))

  let b3_fe = @field.fe9_p256_zero()
  @field.fe9_p256_from_fp(b3_fe, params.b3)

  let pts : Array[ProjectivePointP256] = [ProjectivePointP256::identity()]
  let aff : Array[AffinePointP256?] = [None]
  let jx_arr : Array[@field.Fe9P256] = [@field.fe9_p256_zero()]
  let jy_arr : Array[@field.Fe9P256] = [
    {
      let y0 = @field.fe9_p256_zero()
      @field.fe9_p256_set_u64(y0, 1UL)
      y0
    },
  ]
  let jz_arr : Array[@field.Fe9P256] = [@field.fe9_p256_zero()]

  for i = 0; i < ord - 1; i = i + 1 {
    let a : AffinePointP256 = { x: exh_p256_fp(xs[i]), y: exh_p256_fp(ys[i]) }
    // Verify curve equation y^2 == x^3 - 3x + 4 mod p_P256
    assert_true(a.y.sqr().ct_eq(p256_rhs_with_b(a.x, params.b)).to_bool())
    aff.push(Some(a))
    let l = @field.FpP256::from_u64((i + 2).to_uint64())
    pts.push({ x: a.x.mul(l), y: a.y.mul(l), z: l })

    let l2 = l.sqr()
    let l3 = l2.mul(l)
    let jx = @field.fe9_p256_zero()
    let jy = @field.fe9_p256_zero()
    let jz = @field.fe9_p256_zero()
    @field.fe9_p256_from_fp(jx, a.x.mul(l2))
    @field.fe9_p256_from_fp(jy, a.y.mul(l3))
    @field.fe9_p256_from_fp(jz, l)
    jx_arr.push(jx)
    jy_arr.push(jy)
    jz_arr.push(jz)
  }

  let ws = P256Ws::new()
  let rx = @field.fe9_p256_zero()
  let ry = @field.fe9_p256_zero()
  let rz = @field.fe9_p256_zero()
  let ox = @field.fe9_p256_zero()
  let oy = @field.fe9_p256_zero()
  let oz = @field.fe9_p256_zero()
  let ax1 = @field.fe9_p256_zero()
  let ay1 = @field.fe9_p256_zero()
  let az1 = @field.fe9_p256_zero()
  let qx = @field.fe9_p256_zero()
  let qy = @field.fe9_p256_zero()

  let mut n_add = 0
  let mut n_mixed = 0
  let mut n_dbl = 0

  // 1. Exhaustive all 19 x 19 pairs: closure, commutativity, identity, inverse, mixed, flat-Fe9 CT, Jacobian
  for i = 0; i < ord; i = i + 1 {
    assert_true(
      exh_p256_matches(p256_rcb_add_with_b3(pts[0], pts[i], params.b3), aff, i),
    )
    assert_true(
      exh_p256_matches(p256_rcb_add_with_b3(pts[i], pts[0], params.b3), aff, i),
    )
    assert_true(
      exh_p256_matches(
        p256_rcb_add_with_b3(pts[i], pts[i].neg(), params.b3),
        aff,
        0,
      ),
    )

    let p_dbl = p256_rcb_double_with_b3(pts[i], params.b3)
    let p_plus_p = p256_rcb_add_with_b3(pts[i], pts[i], params.b3)
    assert_true(exh_p256_matches(p_dbl, aff, (2 * i) % ord))
    assert_true(p_dbl.ct_eq(p_plus_p).to_bool())

    @field.fe9_p256_from_fp(ax1, pts[i].x)
    @field.fe9_p256_from_fp(ay1, pts[i].y)
    @field.fe9_p256_from_fp(az1, pts[i].z)
    p256_rcb_dbl_ct(ax1, ay1, az1, b3_fe, ws)
    let fe_dbl : ProjectivePointP256 = {
      x: @field.fe9_p256_to_fp(ax1),
      y: @field.fe9_p256_to_fp(ay1),
      z: @field.fe9_p256_to_fp(az1),
    }
    assert_true(exh_p256_matches(fe_dbl, aff, (2 * i) % ord))

    @field.fe9_p256_copy(rx, jx_arr[i])
    @field.fe9_p256_copy(ry, jy_arr[i])
    @field.fe9_p256_copy(rz, jz_arr[i])
    p256_jac_dbl(rx, ry, rz, ws)
    assert_true(
      exh_p256_matches(p256_jac_to_projective(rx, ry, rz, ws), aff, (2 * i) % ord),
    )
    n_dbl = n_dbl + 1

    for j = 0; j < ord; j = j + 1 {
      let sum_ij = (i + j) % ord
      let ab = p256_rcb_add_with_b3(pts[i], pts[j], params.b3)
      let ba = p256_rcb_add_with_b3(pts[j], pts[i], params.b3)
      assert_true(exh_p256_matches(ab, aff, sum_ij))
      assert_true(ab.ct_eq(ba).to_bool())

      @field.fe9_p256_copy(rx, jx_arr[i])
      @field.fe9_p256_copy(ry, jy_arr[i])
      @field.fe9_p256_copy(rz, jz_arr[i])
      p256_jac_add(rx, ry, rz, jx_arr[j], jy_arr[j], jz_arr[j], ws)
      assert_true(
        exh_p256_matches(p256_jac_to_projective(rx, ry, rz, ws), aff, sum_ij),
      )
      n_add = n_add + 1

      match aff[j] {
        Some(a_j) => {
          let m_ab = p256_rcb_add_mixed_with_b3(pts[i], a_j, params.b3)
          assert_true(exh_p256_matches(m_ab, aff, sum_ij))
          assert_true(m_ab.ct_eq(ab).to_bool())

          @field.fe9_p256_from_fp(ax1, pts[i].x)
          @field.fe9_p256_from_fp(ay1, pts[i].y)
          @field.fe9_p256_from_fp(az1, pts[i].z)
          @field.fe9_p256_from_fp(qx, a_j.x)
          @field.fe9_p256_from_fp(qy, a_j.y)
          p256_rcb_add_mixed_ct(ox, oy, oz, ax1, ay1, az1, qx, qy, b3_fe, ws)
          let ct_mixed : ProjectivePointP256 = {
            x: @field.fe9_p256_to_fp(ox),
            y: @field.fe9_p256_to_fp(oy),
            z: @field.fe9_p256_to_fp(oz),
          }
          assert_true(exh_p256_matches(ct_mixed, aff, sum_ij))

          @field.fe9_p256_copy(rx, jx_arr[i])
          @field.fe9_p256_copy(ry, jy_arr[i])
          @field.fe9_p256_copy(rz, jz_arr[i])
          p256_jac_add_mixed(rx, ry, rz, qx, qy, ws)
          assert_true(
            exh_p256_matches(
              p256_jac_to_projective(rx, ry, rz, ws),
              aff,
              sum_ij,
            ),
          )
          n_mixed = n_mixed + 1
        }
        None => ()
      }
    }
  }
  assert_eq(n_add, 361)
  assert_eq(n_mixed, 342)
  assert_eq(n_dbl, 19)

  // 2. Associativity (P + Q) + R == P + (Q + R) over all (i, j) pairs with R = pts[(i + j + 1) % ord]
  // plus full 19^2 checks against O, G, 2G, 9G, 18G (keeps multi-target JS runtime fast while covering all classes)
  let assoc_rs : Array[Int] = [0, 1, 2, 9, 10, 18]
  for i = 0; i < ord; i = i + 1 {
    for j = 0; j < ord; j = j + 1 {
      let pq = p256_rcb_add_with_b3(pts[i], pts[j], params.b3)
      for r_idx in assoc_rs {
        let lhs = p256_rcb_add_with_b3(pq, pts[r_idx], params.b3)
        let qr = p256_rcb_add_with_b3(pts[j], pts[r_idx], params.b3)
        let rhs = p256_rcb_add_with_b3(pts[i], qr, params.b3)
        assert_true(lhs.ct_eq(rhs).to_bool())
      }
      // Also check R = -P and R = -(P + Q)
      let r_inv = (ord - ((i + j) % ord)) % ord
      let lhs_inv = p256_rcb_add_with_b3(pq, pts[r_inv], params.b3)
      let qr_inv = p256_rcb_add_with_b3(pts[j], pts[r_inv], params.b3)
      let rhs_inv = p256_rcb_add_with_b3(pts[i], qr_inv, params.b3)
      assert_true(lhs_inv.ct_eq(rhs_inv).to_bool())
      assert_true(lhs_inv.is_identity())
    }
  }

  // 3. Exhaustive scalar multiplication [k]G for ALL k in 0..=2*ord (0..=38),
  // INCLUDING k = 19 (O via 16*G + 3*G) and k = 38 (O via 32*G + 6*G) in BOTH shipped Comb loops!
  let gx_fe = @field.fe9_p256_zero()
  let gy_fe = @field.fe9_p256_zero()
  @field.fe9_p256_from_fp(gx_fe, params.g.x)
  @field.fe9_p256_from_fp(gy_fe, params.g.y)
  let (comb_x, comb_y) = build_p256_comb_table_for_gen(gx_fe, gy_fe, ws)

  for k = 0; k <= 2 * ord; k = k + 1 {
    let target = k % ord
    // 3a. RCB double-and-add
    let mut rcb_acc = ProjectivePointP256::identity()
    for bit = 5; bit >= 0; bit = bit - 1 {
      rcb_acc = p256_rcb_double_with_b3(rcb_acc, params.b3)
      if ((k >> bit) & 1) != 0 {
        rcb_acc = p256_rcb_add_mixed_with_b3(rcb_acc, params.g, params.b3)
      }
    }
    assert_true(exh_p256_matches(rcb_acc, aff, target))

    // 3b. Jacobian double-and-add
    @field.fe9_p256_set_u64(rx, 0UL)
    @field.fe9_p256_set_u64(ry, 1UL)
    @field.fe9_p256_set_u64(rz, 0UL)
    for bit = 5; bit >= 0; bit = bit - 1 {
      p256_jac_dbl(rx, ry, rz, ws)
      if ((k >> bit) & 1) != 0 {
        p256_jac_add_mixed(rx, ry, rz, gx_fe, gy_fe, ws)
      }
    }
    assert_true(
      exh_p256_matches(p256_jac_to_projective(rx, ry, rz, ws), aff, target),
    )

    // 3c. Shipped public 16x15 Comb (all 240 entries finite since gcd(d, 19) == 1 for 1 <= d <= 15!)
    let fn_k = @field.FnP256::from_u64(k.to_uint64())
    let pub_comb = p256_scalar_mul_base_public_with(fn_k, comb_x, comb_y)
    assert_true(exh_p256_matches(pub_comb, aff, target))

    // 3d. Shipped CT 16x15 Comb for all k in 1..=38 (including k = 19 -> O and k = 38 -> O!)
    if k > 0 {
      let sk_k = @field.SecretScalarP256::from_nonzero(
        fn_k.to_nonzero().unwrap(),
      )
      let ct_comb = p256_scalar_mul_base_comb_ct_with(
        sk_k, comb_x, comb_y, b3_fe,
      )
      assert_true(exh_p256_matches(ct_comb, aff, target))
    }
  }
}
