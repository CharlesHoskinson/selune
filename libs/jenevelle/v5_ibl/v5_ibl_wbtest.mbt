///|
/// Comprehensive whitebox unit, acceptance, and negative-control test suite for
/// Jenevelle v5 IBL & PMREM environments (`SWB5-041`..`SWB5-048`, `WD-SF-008`).
/// Runs identically across `js`, `native`, and `wasm-gc`.

///|
fn t_approx_f(a : Float, b : Float, eps? : Double = 0.01) -> Bool {
  let d = a.to_double() - b.to_double()
  let ad = if d < 0.0 { -d } else { d }
  ad <= eps
}

///|
fn t_approx_d(a : Double, b : Double, eps? : Double = 1.0e-6) -> Bool {
  let d = a - b
  let ad = if d < 0.0 { -d } else { d }
  ad <= eps
}

///|
fn t_default_caps() -> EnvironmentCapabilities {
  {
    color_renderable: true,
    float_linear_filterable: true,
    storage_write_supported: true,
    max_cube_resolution: 512,
  }
}

///|
fn t_sun_chunk_manifest() -> (Bytes, EnvironmentChunkManifest, Array[ChunkRequestEvent]) {
  let payload = build_fixture_outdoor_sun_single_clamp()
  let digest = compute_sha256_bytes(payload)
  let manifest : EnvironmentChunkManifest = {
    chunk_id: "env.ibl.outdoor-sun-single-clamp.v5",
    filename: "outdoor_sun_single_clamp.hdr",
    expected_sha256: digest,
    expected_byte_length: payload.length(),
    deferred_only: true,
    required_after_phase: DeferredEnvironmentRequest,
    orientation: MinusYPlusX,
    exposure: 1.0,
  }
  let events : Array[ChunkRequestEvent] = [
    {
      chunk_id: "app.shell.core",
      filename: "loader.js",
      phase: InitialSsrResponse,
      seq: 1,
    },
    {
      chunk_id: manifest.chunk_id,
      filename: manifest.filename,
      phase: DeferredEnvironmentRequest,
      seq: 2,
    },
  ]
  (payload, manifest, events)
}

///|
test "SWB5-041: acceptance valid uncompressed, RLE, alternate axis, and outdoor sun single-channel clamp" {
  // 1. Small legacy uncompressed scanline fixture (4x2, -Y 2 +X 4)
  let raw_legacy = build_fixture_valid_uncompressed_legacy()
  let dec_legacy = match
    decode_rgbe_environment("valid_uncompressed_legacy", raw_legacy) {
    Ok(d) => d
    Err(e) => fail("expected legacy uncompressed fixture to decode, got \{e}")
  }
  assert_eq(dec_legacy.source.width, 4)
  assert_eq(dec_legacy.source.height, 2)
  assert_eq(dec_legacy.source.orientation, MinusYPlusX)
  assert_eq(dec_legacy.source.encoding_form, UncompressedFlat)
  assert_eq(dec_legacy.source.exposure, 1.0)
  assert_eq(dec_legacy.source.clamp_stats.clamped_count, 0)
  assert_eq(dec_legacy.source.linear_byte_length, 128L)
  assert_eq(dec_legacy.source.half_float_byte_length, 64L)
  assert_true(dec_legacy.source.validate() is Ok(_))
  assert_true(t_approx_f(dec_legacy.linear_rgba[0], Float::from_double(0.0)))
  assert_true(t_approx_f(dec_legacy.linear_rgba[3], Float::from_double(1.0)))
  assert_true(t_approx_f(dec_legacy.linear_rgba[4], Float::from_double(1.0)))
  assert_true(t_approx_f(dec_legacy.linear_rgba[9], Float::from_double(2.0)))
  assert_true(t_approx_f(dec_legacy.linear_rgba[14], Float::from_double(4.0)))
  assert_eq(dec_legacy.upload.half_rgba[3], V5_HALF_FLOAT_ONE_BITS)
  assert_true(
    audit_half_float_upload(dec_legacy.linear_rgba, dec_legacy.upload) is Ok(_),
  )

  // 2. Standard RLE fixture (8x4, -Y 4 +X 8, EXPOSURE=1.25, >128-byte header line)
  let raw_rle = build_fixture_valid_rle_standard()
  let dec_rle = match decode_rgbe_environment("valid_rle_standard", raw_rle) {
    Ok(d) => d
    Err(e) => fail("expected standard RLE fixture to decode, got \{e}")
  }
  assert_eq(dec_rle.source.width, 8)
  assert_eq(dec_rle.source.height, 4)
  assert_eq(dec_rle.source.orientation, MinusYPlusX)
  assert_eq(dec_rle.source.encoding_form, RunLengthEncoded)
  assert_true(t_approx_d(dec_rle.source.exposure, 1.25))
  assert_eq(dec_rle.source.clamp_stats.clamped_count, 0)
  assert_eq(dec_rle.linear_rgba.length(), 128)
  assert_true(
    audit_half_float_upload(dec_rle.linear_rgba, dec_rle.upload) is Ok(_),
  )

  // 3. Alternate legal axis fixture (+Y 2 -X 8)
  let raw_alt = build_fixture_valid_rle_plus_y_minus_x()
  let dec_alt = match
    decode_rgbe_environment("valid_rle_plus_y_minus_x", raw_alt) {
    Ok(d) => d
    Err(e) => fail("expected +Y -X RLE fixture to decode, got \{e}")
  }
  assert_eq(dec_alt.source.width, 8)
  assert_eq(dec_alt.source.height, 2)
  assert_eq(dec_alt.source.orientation, PlusYMinusX)
  assert_eq(dec_alt.source.encoding_form, RunLengthEncoded)
  assert_eq(dec_alt.source.clamp_stats.clamped_count, 0)
  assert_true(t_approx_f(dec_alt.linear_rgba[0], Float::from_double(0.0)))
  assert_true(t_approx_f(dec_alt.linear_rgba[1], Float::from_double(0.0)))
  assert_true(t_approx_f(dec_alt.linear_rgba[2], Float::from_double(2.0)))
  assert_true(t_approx_f(dec_alt.linear_rgba[60], Float::from_double(1.0)))
  assert_true(t_approx_f(dec_alt.linear_rgba[61], Float::from_double(0.0)))

  // 4. Outdoor sun fixture (8x4, -Y 4 +X 8): EXACTLY ONE finite component > 65504
  let raw_sun = build_fixture_outdoor_sun_single_clamp()
  let dec_sun = match
    decode_rgbe_environment("outdoor_sun_single_clamp", raw_sun) {
    Ok(d) => d
    Err(e) => fail("expected outdoor sun fixture to decode, got \{e}")
  }
  assert_eq(dec_sun.source.width, 8)
  assert_eq(dec_sun.source.height, 4)
  assert_eq(dec_sun.source.orientation, MinusYPlusX)
  assert_eq(dec_sun.source.encoding_form, RunLengthEncoded)
  let sun_r_idx = (1 * 8 + 3) * 4
  assert_true(dec_sun.linear_rgba[sun_r_idx].to_double() > 100000.0)
  assert_true(dec_sun.linear_rgba[sun_r_idx + 1].to_double() <= 65504.0)
  assert_true(dec_sun.linear_rgba[sun_r_idx + 2].to_double() <= 65504.0)
  let high_ok_idx = (1 * 8 + 4) * 4
  assert_true(dec_sun.linear_rgba[high_ok_idx].to_double() > 65000.0)
  assert_true(dec_sun.linear_rgba[high_ok_idx].to_double() <= 65504.0)
  assert_eq(dec_sun.source.clamp_stats.clamped_count, 1)
  assert_eq(dec_sun.source.clamp_stats.clamped_high_count, 1)
  assert_eq(dec_sun.source.clamp_stats.clamped_low_count, 0)
  assert_eq(dec_sun.source.clamp_stats.first_clamped_index, Some(sun_r_idx))
  assert_eq(dec_sun.upload.half_rgba[sun_r_idx], V5_HALF_FLOAT_MAX_BITS)
  assert_true(dec_sun.upload.half_rgba[sun_r_idx + 1] < V5_HALF_FLOAT_MAX_BITS)
  assert_true(dec_sun.upload.half_rgba[high_ok_idx] < V5_HALF_FLOAT_MAX_BITS)
  assert_true(
    audit_half_float_upload(dec_sun.linear_rgba, dec_sun.upload) is Ok(_),
  )
}

///|
test "SWB5-041: negative control truncated, malformed, nonfinite inputs and sun clamp mutants" {
  assert_true(
    decode_rgbe_environment(
      "neg_truncated_rle_scanline",
      build_fixture_neg_truncated_rle_scanline(),
    )
    is Err(TruncatedScanline(..)),
  )
  assert_true(
    decode_rgbe_environment(
      "neg_truncated_uncompressed",
      build_fixture_neg_truncated_uncompressed(),
    )
    is Err(TruncatedScanline(..)),
  )
  assert_true(
    decode_rgbe_environment(
      "neg_malformed_magic",
      build_fixture_neg_malformed_magic(),
    )
    is Err(MalformedHeader(_)),
  )
  assert_true(
    decode_rgbe_environment(
      "neg_malformed_axis",
      build_fixture_neg_malformed_axis(),
    )
    is Err(InvalidAxisOrientation(_)),
  )
  assert_true(
    decode_rgbe_environment(
      "neg_malformed_rle_width",
      build_fixture_neg_malformed_rle_width(),
    )
    is Err(MalformedScanline(..)),
  )
  assert_true(
    decode_rgbe_environment(
      "neg_nonfinite_exposure",
      build_fixture_neg_nonfinite_exposure(),
    )
    is Err(InvalidExposure(_)),
  )

  let nan_f = Float::reinterpret_from_uint(0x7FC00000U)
  let pinf_f = Float::reinterpret_from_uint(0x7F800000U)
  let ninf_f = Float::reinterpret_from_uint(0xFF800000U)
  let zero_f = Float::from_double(0.0)
  assert_true(
    encode_linear_rgba_to_half_float([nan_f, zero_f, zero_f, zero_f])
    is Err(NonFiniteComponent(component_index=0, ..)),
  )
  assert_true(
    encode_linear_rgba_to_half_float([zero_f, pinf_f, zero_f, zero_f])
    is Err(NonFiniteComponent(component_index=1, ..)),
  )
  assert_true(
    encode_linear_rgba_to_half_float([zero_f, zero_f, ninf_f, zero_f])
    is Err(NonFiniteComponent(component_index=2, ..)),
  )

  let dec_sun = match
    decode_rgbe_environment(
      "outdoor_sun_single_clamp",
      build_fixture_outdoor_sun_single_clamp(),
    ) {
    Ok(d) => d
    Err(e) => fail("unexpected decode error on outdoor sun fixture: \{e}")
  }
  let sun_r_idx = (1 * 8 + 3) * 4

  // Mutant (a): omit clamp -> FP16 bit pattern becomes +Infinity (0x7C00)
  let unclamped_half = dec_sun.upload.half_rgba.copy()
  unclamped_half[sun_r_idx] = fp32_bits_to_half_bits_datautils(
    dec_sun.linear_rgba[sun_r_idx].reinterpret_as_uint(),
  )
  assert_eq(unclamped_half[sun_r_idx], 0x7C00U)
  let mutant_omit_clamp : HalfFloatUpload = {
    half_rgba: unclamped_half,
    upload_bytes: dec_sun.upload.upload_bytes,
    upload_sha256: dec_sun.upload.upload_sha256,
    clamp_stats: dec_sun.upload.clamp_stats,
  }
  assert_true(
    audit_half_float_upload(dec_sun.linear_rgba, mutant_omit_clamp)
    is Err(ClampAuditMismatch(_)),
  )

  // Mutant (b): report zero clamped channels despite clamping
  let zero_stats : HalfFloatClampStats = {
    ..dec_sun.upload.clamp_stats,
    clamped_count: 0,
    clamped_high_count: 0,
    first_clamped_index: None,
  }
  let mutant_zero_count : HalfFloatUpload = {
    ..dec_sun.upload,
    clamp_stats: zero_stats,
  }
  assert_true(
    audit_half_float_upload(dec_sun.linear_rgba, mutant_zero_count)
    is Err(ClampAuditMismatch(_)),
  )

  // Mutant (c): encoded size limit refusal negative control
  let tiny_limits : RgbeDecodeLimits = {
    ..RgbeDecodeLimits::default(),
    max_encoded_bytes: 16,
  }
  assert_true(
    decode_rgbe_environment(
      "outdoor_sun_single_clamp",
      build_fixture_outdoor_sun_single_clamp(),
      limits=tiny_limits,
    )
    is Err(EncodedSizeExceeded(..)),
  )
}

///|
test "SWB5-041: half-float bit-exact DataUtils.js parity and boundary clamp controls" {
  let cases : Array[(Double, UInt, Int)] = [
    (0.0, 0x0000U, 0),
    (1.0, 0x3C00U, 0),
    (-1.0, 0xBC00U, 0),
    (0.5, 0x3800U, 0),
    (2.0, 0x4000U, 0),
    (65504.0, 0x7BFFU, 0),
    (-65504.0, 0xFBFFU, 0),
    (65536.0, 0x7BFFU, 1),
    (102801.57, 0x7BFFU, 1),
    (-70000.0, 0xFBFFU, -1),
    (6.103515625e-5, 0x0400U, 0),
    (5.960464477539063e-8, 0x0001U, 0),
  ]
  for i = 0; i < cases.length(); i = i + 1 {
    let (v, expected_bits, expected_dir) = cases[i]
    let (bits, dir) = match to_half_float_checked(Float::from_double(v)) {
      Ok(pair) => pair
      Err(e) => fail("case \{i} failed unexpectedly: \{e}")
    }
    assert_eq(bits, expected_bits)
    assert_eq(dir, expected_dir)
  }
  assert_true(
    t_approx_f(from_half_float_bits(0x3C00U), Float::from_double(1.0), eps=0.0),
  )
  assert_true(
    t_approx_f(
      from_half_float_bits(0x7BFFU),
      Float::from_double(65504.0),
      eps=0.0,
    ),
  )
  assert_true(
    t_approx_f(
      from_half_float_bits(0xFBFFU),
      Float::from_double(-65504.0),
      eps=0.0,
    ),
  )
  assert_true(
    t_approx_f(
      from_half_float_bits(0x0400U),
      Float::from_double(6.103515625e-5),
      eps=1.0e-9,
    ),
  )

  let mixed = [
    Float::from_double(65504.0),
    Float::from_double(-65504.0),
    Float::from_double(80000.0),
    Float::from_double(-80000.0),
  ]
  let up = match encode_linear_rgba_to_half_float(mixed) {
    Ok(u) => u
    Err(e) => fail("unexpected failure on mixed finite pixel: \{e}")
  }
  assert_eq(up.clamp_stats.clamped_count, 2)
  assert_eq(up.clamp_stats.clamped_high_count, 1)
  assert_eq(up.clamp_stats.clamped_low_count, 1)
  assert_eq(up.clamp_stats.first_clamped_index, Some(2))
  assert_eq(up.half_rgba[0], 0x7BFFU)
  assert_eq(up.half_rgba[1], 0xFBFFU)
  assert_eq(up.half_rgba[2], 0x7BFFU)
  assert_eq(up.half_rgba[3], 0xFBFFU)
}

///|
test "SWB5-041: bit-exact SHA-256 parity with pinned Three.js HDRLoader and DataUtils.js:147-156" {
  let expected_positive : Array[(String, Bytes, String, String, String, Int)] = [
    (
      "valid_uncompressed_legacy",
      build_fixture_valid_uncompressed_legacy(),
      "8222180b50ed006154347de5300087f4ab2651654964a7533f41e372e265a019",
      "2c6631e3baf63265cc810921eb6063d25dafb35ace0a7ba417fffb6f63158786",
      "e62ba1fea9df2ab05264cb155942a2b27f191edf949e1075bb1957f0629f5381",
      0,
    ),
    (
      "valid_rle_standard",
      build_fixture_valid_rle_standard(),
      "ec4111f8f5380a5ecee6ba67859f13127cca70f595b6cb276f8beb5f6899e928",
      "b8ab02af953029b242f539538e13b20ff5cbd841f7464f5efb11fe8af9b46952",
      "07c3586a22e2b77f038b20e7f735a2e56e01a80a42d607838ac61049bf71807f",
      0,
    ),
    (
      "valid_rle_plus_y_minus_x",
      build_fixture_valid_rle_plus_y_minus_x(),
      "dc6087f51caca5c61c576e1447d09885afef1d3cfdde14d09675319e00fd1326",
      "96247e07ee0d92b3a21621b670b4b2b131a1a3db1c309af92cf49edf64c0a051",
      "9e02ab38c1a65c4a795caa3fed160bb2c8f11f65018030080b5200f2bdbc4e93",
      0,
    ),
    (
      "outdoor_sun_single_clamp",
      build_fixture_outdoor_sun_single_clamp(),
      "6b4c05829bf9cebe4da28f087d8e9c4d0a4e077e6f7d7db63739053830dfda62",
      "9597f3f62fe69e7533f507d27ebd185649de1514cde9b8ab20ef37e4d103897d",
      "b4086eb80d106bdaa076e5a1ad22e6d49cb0c6ecd9648e4e599c2e602d8e6411",
      1,
    ),
  ]
  for i = 0; i < expected_positive.length(); i = i + 1 {
    let (id, payload, exp_hdr, exp_lin, exp_half, exp_clamp) = expected_positive[i]
    let dec = match decode_rgbe_environment(id, payload) {
      Ok(d) => d
      Err(e) => fail("Three.js oracle fixture \{id} decode failed: \{e}")
    }
    assert_eq(dec.source.hdr_sha256, exp_hdr)
    assert_eq(dec.source.linear_sha256, exp_lin)
    assert_eq(dec.source.half_float_sha256, exp_half)
    assert_eq(dec.upload.upload_sha256, exp_half)
    assert_eq(dec.source.clamp_stats.clamped_count, exp_clamp)
  }

  let expected_negative : Array[(String, Bytes, String)] = [
    (
      "neg_truncated_rle_scanline",
      build_fixture_neg_truncated_rle_scanline(),
      "c89cade6de8a824e940673514ea52f6943b7de5fd26aa39f764c60d885d31900",
    ),
    (
      "neg_truncated_uncompressed",
      build_fixture_neg_truncated_uncompressed(),
      "12d9a882cfced4773a4c88149bb04b99e566eef5cabd29c291b5420fb099531f",
    ),
    (
      "neg_malformed_magic",
      build_fixture_neg_malformed_magic(),
      "7f222197d94da3b0feadecf800f2a390f9617525dfb92035005e08ce48800858",
    ),
    (
      "neg_malformed_axis",
      build_fixture_neg_malformed_axis(),
      "fa62481f34b53338bedff853dfd33bf83f922c3786a6c4a193afa55dd7820cfe",
    ),
    (
      "neg_malformed_rle_width",
      build_fixture_neg_malformed_rle_width(),
      "91fcfa5a2a5fb78e07adcd30f0d2bad3ef6000574d3c632e5d220907d34eb46f",
    ),
    (
      "neg_nonfinite_exposure",
      build_fixture_neg_nonfinite_exposure(),
      "287e3fd478a3e90f5a450ec04058152c994709794869a50077c5695748e9fcf8",
    ),
  ]
  for i = 0; i < expected_negative.length(); i = i + 1 {
    let (id, payload, exp_hdr) = expected_negative[i]
    assert_eq(compute_sha256_bytes(payload), exp_hdr)
    assert_true(decode_rgbe_environment(id, payload) is Err(_))
  }
}

///|
test "SWB5-042: acceptance diffuse irradiance constant normalization and directional impulse axis alignment" {
  // 1. Constant HDR yields exact analytic shared-pi normalization across all 6 cube axes
  let const_color = (1.5, 0.8, 0.4)
  let const_cube = match build_constant_cubemap(16, const_color) {
    Ok(c) => c
    Err(e) => fail("constant cubemap failed: \{e}")
  }
  let const_irr = match bake_diffuse_irradiance(const_cube, 8) {
    Ok(m) => m
    Err(e) => fail("diffuse irradiance failed: \{e}")
  }
  assert_true(const_irr.pi_normalization_shared)
  assert_eq(const_irr.sh_l2_coeffs.length(), 9)
  assert_true(is_valid_sha256_hex(const_irr.irradiance_sha256))
  assert_true(audit_diffuse_irradiance_constant(const_irr, const_color) is Ok(_))
  let diff_out = evaluate_diffuse_ibl_brdf(
    (0.5, 0.5, 0.5),
    sample_diffuse_irradiance(const_irr, 0.0, 1.0, 0.0),
  )
  assert_true(t_approx_d(diff_out.0, 0.75, eps=0.01))
  assert_true(t_approx_d(diff_out.1, 0.40, eps=0.01))
  assert_true(t_approx_d(diff_out.2, 0.20, eps=0.01))

  // 2. Directional impulse along +Y peaks strictly on +Y and is symmetric across orthogonal axes
  let imp_y = match
    build_directional_impulse_cubemap(16, (0.0, 1.0, 0.0), (20.0, 16.0, 12.0)) {
    Ok(c) => c
    Err(e) => fail("impulse +Y cubemap failed: \{e}")
  }
  let irr_y = match bake_diffuse_irradiance(imp_y, 8) {
    Ok(m) => m
    Err(e) => fail("impulse +Y irradiance failed: \{e}")
  }
  assert_true(audit_diffuse_irradiance_impulse(irr_y, PosY) is Ok(_))

  // 3. Directional impulse along +X peaks strictly on +X
  let imp_x = match
    build_directional_impulse_cubemap(16, (1.0, 0.0, 0.0), (20.0, 20.0, 20.0)) {
    Ok(c) => c
    Err(e) => fail("impulse +X cubemap failed: \{e}")
  }
  let irr_x = match bake_diffuse_irradiance(imp_x, 8) {
    Ok(m) => m
    Err(e) => fail("impulse +X irradiance failed: \{e}")
  }
  assert_true(audit_diffuse_irradiance_impulse(irr_x, PosX) is Ok(_))
}

///|
test "SWB5-042: negative control extra pi multiplication and reversed vertical axis detected" {
  // Mutant 1: radiance multiplied by an extraneous pi fails constant normalization audit
  let const_color = (1.5, 0.8, 0.4)
  let const_cube = match build_constant_cubemap(16, const_color) {
    Ok(c) => c
    Err(e) => fail("constant cubemap failed: \{e}")
  }
  let extra_pi_irr = match
    bake_diffuse_irradiance(const_cube, 8, extra_pi_mutant=true) {
    Ok(m) => m
    Err(e) => fail("extra-pi mutant bake failed: \{e}")
  }
  assert_true(!extra_pi_irr.pi_normalization_shared)
  assert_true(
    audit_diffuse_irradiance_constant(extra_pi_irr, const_color)
    is Err(InvalidProfile(_)),
  )

  // Mutant 2: reversed vertical axis flips +Y impulse onto -Y and fails orientation audit
  let imp_y = match
    build_directional_impulse_cubemap(16, (0.0, 1.0, 0.0), (20.0, 16.0, 12.0)) {
    Ok(c) => c
    Err(e) => fail("impulse +Y cubemap failed: \{e}")
  }
  let flipped_irr = match
    bake_diffuse_irradiance(imp_y, 8, flip_vertical_mutant=true) {
    Ok(m) => m
    Err(e) => fail("flipped-vertical mutant bake failed: \{e}")
  }
  assert_true(
    audit_diffuse_irradiance_impulse(flipped_irr, PosY)
    is Err(InvalidProfile(_)),
  )
}

///|
test "SWB5-043: acceptance specular PMREM uniform energy conservation and GGX impulse broadening" {
  let table = match build_ggx_sample_table(64) {
    Ok(t) => t
    Err(e) => fail("GGX sample table failed: \{e}")
  }
  assert_true(is_valid_sha256_hex(table.sample_table_sha256))

  // 1. Uniform panorama conserves energy across every specular mip level
  let uni_color = (0.75, 1.25, 0.5)
  let uni_cube = match build_constant_cubemap(16, uni_color) {
    Ok(c) => c
    Err(e) => fail("uniform cubemap failed: \{e}")
  }
  let uni_pmrem = match bake_specular_pmrem(uni_cube, 4, table) {
    Ok(p) => p
    Err(e) => fail("uniform PMREM bake failed: \{e}")
  }
  assert_eq(uni_pmrem.mip_count, 4)
  assert_true(is_valid_sha256_hex(uni_pmrem.pmrem_sha256))
  assert_true(audit_pmrem_uniform_energy(uni_pmrem, uni_color) is Ok(_))

  // 2. Bright HDR impulse broadens monotonically across increasing roughness levels
  let imp_dir = (0.0, 0.0, 1.0)
  let imp_cube = match
    build_directional_impulse_cubemap(16, imp_dir, (40.0, 30.0, 20.0), min_cos=0.98) {
    Ok(c) => c
    Err(e) => fail("impulse cubemap failed: \{e}")
  }
  let imp_pmrem = match bake_specular_pmrem(imp_cube, 4, table) {
    Ok(p) => p
    Err(e) => fail("impulse PMREM bake failed: \{e}")
  }
  let ramp = match audit_pmrem_roughness_ramp(imp_pmrem, imp_dir) {
    Ok(m) => m
    Err(e) => fail("roughness ramp audit failed: \{e}")
  }
  assert_eq(ramp.length(), 5)
  // Verify trace visibility on mid-roughness sample
  let (_, trace) = sample_pmrem_specular(imp_pmrem, 0.0, 0.0, 1.0, 0.5)
  assert_true(!trace.forced_mip_zero)
  assert_true(trace.requested_lod > 1.0 && trace.requested_lod < 2.0)
  assert_eq(trace.mip_low, 1)
  assert_eq(trace.mip_high, 2)

  // 3. Directional +Y impulse preserves right-handed PMREM orientation across roughness levels
  let imp_y_cube = match
    build_directional_impulse_cubemap(
      16,
      (0.0, 1.0, 0.0),
      (40.0, 30.0, 20.0),
      min_cos=0.98,
    ) {
    Ok(c) => c
    Err(e) => fail("impulse +Y cubemap failed: \{e}")
  }
  let imp_y_pmrem = match bake_specular_pmrem(imp_y_cube, 4, table) {
    Ok(p) => p
    Err(e) => fail("impulse +Y PMREM bake failed: \{e}")
  }
  assert_true(
    audit_pmrem_impulse_orientation(imp_y_pmrem, PosY, roughness=0.25) is Ok(_),
  )
}

///|
test "SWB5-043: negative control mip-zero roughness sampler and flipped-axis PMREM mutant fail" {
  let table = match build_ggx_sample_table(64) {
    Ok(t) => t
    Err(e) => fail("GGX sample table failed: \{e}")
  }
  let imp_dir = (0.0, 0.0, 1.0)
  let imp_cube = match
    build_directional_impulse_cubemap(
      16,
      imp_dir,
      (40.0, 30.0, 20.0),
      min_cos=0.98,
    ) {
    Ok(c) => c
    Err(e) => fail("impulse cubemap failed: \{e}")
  }
  let imp_pmrem = match bake_specular_pmrem(imp_cube, 4, table) {
    Ok(p) => p
    Err(e) => fail("impulse PMREM bake failed: \{e}")
  }
  let (_, trace_mut) = sample_pmrem_specular(
    imp_pmrem,
    0.0,
    0.0,
    1.0,
    0.75,
    force_mip_zero_mutant=true,
  )
  assert_true(trace_mut.forced_mip_zero)
  assert_eq(trace_mut.mip_low, 0)
  assert_eq(trace_mut.mip_high, 0)
  assert_true(
    audit_pmrem_roughness_ramp(imp_pmrem, imp_dir, force_mip_zero_mutant=true)
    is Err(InvalidProfile(_)),
  )

  // Flipped vertical axis mutant moves +Y impulse onto -Y and fails orientation audit
  let imp_y_cube = match
    build_directional_impulse_cubemap(
      16,
      (0.0, 1.0, 0.0),
      (40.0, 30.0, 20.0),
      min_cos=0.98,
    ) {
    Ok(c) => c
    Err(e) => fail("impulse +Y cubemap failed: \{e}")
  }
  let imp_y_pmrem = match bake_specular_pmrem(imp_y_cube, 4, table) {
    Ok(p) => p
    Err(e) => fail("impulse +Y PMREM bake failed: \{e}")
  }
  assert_true(
    audit_pmrem_impulse_orientation(
      imp_y_pmrem,
      PosY,
      roughness=0.25,
      flip_vertical_mutant=true,
    )
    is Err(InvalidProfile(_)),
  )
}

///|
test "SWB5-044: acceptance split-sum BRDF LUT generation, bounds, endpoints, and deterministic SHA-256" {
  let lut = match bake_split_sum_brdf_lut(resolution=32, sample_count=128) {
    Ok(l) => l
    Err(e) => fail("BRDF LUT bake failed: \{e}")
  }
  assert_eq(lut.resolution, 32)
  assert_eq(lut.upload_bytes.length(), 32 * 32 * 4)
  assert_true(is_valid_sha256_hex(lut.lut_sha256))
  // Deterministic replay produces exact same SHA-256
  let lut2 = match bake_split_sum_brdf_lut(resolution=32, sample_count=128) {
    Ok(l) => l
    Err(e) => fail("BRDF LUT replay failed: \{e}")
  }
  assert_eq(lut.lut_sha256, lut2.lut_sha256)
  // Pinned deterministic 32x32x128 RG16F BRDF LUT reference checksum verified across js, native, wasm-gc
  assert_eq(
    lut.lut_sha256,
    "2ea31d65c8d603abdb084155053279084ded1ca4572ef651a603825f8e6925f5",
  )
  assert_true(audit_brdf_lut_sweep(lut) is Ok(_))

  // Split-sum specular evaluation check at head-on smooth mirror with F0 = (0.04, 0.04, 0.04)
  let (s, b) = sample_brdf_lut(lut, 0.98, 0.04)
  let spec = evaluate_ibl_specular_split_sum(
    (2.0, 2.0, 2.0),
    (0.04, 0.04, 0.04),
    s,
    b,
  )
  assert_true(spec.0 > 0.07 && spec.0 < 0.12)
}

///|
test "SWB5-044: negative control swapped view-angle/roughness coordinates and energy violation detected" {
  let lut = match bake_split_sum_brdf_lut(resolution=32, sample_count=128) {
    Ok(l) => l
    Err(e) => fail("BRDF LUT bake failed: \{e}")
  }
  assert_true(
    audit_brdf_lut_sweep(lut, swap_axes_mutant=true) is Err(InvalidProfile(_)),
  )
  // Energy-violating LUT mutant (scale + bias = 1.4 > 1.01) detected
  let bad_linear = lut.scale_bias_linear.copy()
  bad_linear[0] = Float::from_double(0.75)
  bad_linear[1] = Float::from_double(0.65)
  let bad_lut : BrdfLutTable = { ..lut, scale_bias_linear: bad_linear }
  assert_true(audit_brdf_lut_sweep(bad_lut) is Err(InvalidProfile(_)))
}

///|
test "SWB5-045: acceptance atomic EnvironmentCache generation publication and lookup via v5_proofs::generation_equal" {
  let (payload, manifest, events) = t_sun_chunk_manifest()
  let cache0 = match
    EnvironmentCache::new(
      device_generation=1,
      scene_ticket=1,
      memory_budget_bytes=1048576L,
    ) {
    Ok(c) => c
    Err(e) => fail("cache init failed: \{e}")
  }
  let (cache1, bundle1) = match
    cache0.admit_and_bake_deferred_chunk(
      manifest~,
      events~,
      payload~,
      capabilities=t_default_caps(),
      backend=WebGpu,
      cube_resolution=16,
      irradiance_resolution=8,
      specular_mip_count=4,
      brdf_lut_resolution=16,
      sample_count=32,
      lut_sample_count=64,
    ) {
    Ok(pair) => pair
    Err(e) => fail("gen-1 bake failed: \{e}")
  }
  assert_eq(cache1.active_mode, BakedHdr)
  assert_eq(bundle1.abi_unit_irradiance, 11)
  assert_eq(bundle1.abi_unit_pmrem, 12)
  assert_eq(bundle1.abi_unit_brdf_lut, 13)
  assert_true(is_valid_sha256_hex(bundle1.bundle_sha256))
  assert_true(bundle1.key.matches_device_generation(1))
  assert_true(!bundle1.key.matches_device_generation(2))
  assert_true(
    cache1.lookup_active_bundle(requested_device_generation=1) is Ok(Some(_)),
  )

  // Distinct generation keys differ whenever any identity field changes
  let d1 = bundle1.key.canonical_digest()
  let k_webgl = match
    EnvironmentGenerationKey::new(
      hdr_sha256=bundle1.key.hdr_sha256,
      orientation=bundle1.key.orientation,
      exposure=bundle1.key.exposure,
      cube_resolution=bundle1.key.cube_resolution,
      sample_table_sha256=bundle1.key.sample_table_sha256,
      brdf_lut_sha256=bundle1.key.brdf_lut_sha256,
      backend=WebGl2,
      device_generation=1,
    ) {
    Ok(k) => k
    Err(e) => fail("key build failed: \{e}")
  }
  assert_true(k_webgl.canonical_digest() != d1)

  // Device replacement retires gen 1 and admits complete bake on gen 2
  let cache_gen2 = match
    cache1.on_device_replaced(new_device_generation=2, new_scene_ticket=2) {
    Ok(c) => c
    Err(e) => fail("device replacement failed: \{e}")
  }
  assert_eq(cache_gen2.active_mode, AnalyticHemisphereFallback)
  assert_eq(cache_gen2.active_bundle, None)
  let (cache_gen2_baked, bundle2) = match
    cache_gen2.admit_and_bake_deferred_chunk(
      manifest~,
      events~,
      payload~,
      capabilities=t_default_caps(),
      backend=WebGpu,
      cube_resolution=16,
      irradiance_resolution=8,
      specular_mip_count=4,
      brdf_lut_resolution=16,
      sample_count=32,
      lut_sample_count=64,
    ) {
    Ok(pair) => pair
    Err(e) => fail("gen-2 bake failed: \{e}")
  }
  assert_eq(cache_gen2_baked.active_mode, BakedHdr)
  assert_eq(bundle2.key.device_generation, 2)
  assert_true(bundle2.bundle_sha256 != bundle1.bundle_sha256)
  assert_true(
    cache_gen2_baked.lookup_active_bundle(requested_device_generation=2)
    is Ok(Some(_)),
  )
}

///|
test "SWB5-045: negative control stale generation publication, digest-only old-gen lookup, and partial bake refused" {
  let (payload, manifest, events) = t_sun_chunk_manifest()
  let cache0 = match
    EnvironmentCache::new(
      device_generation=1,
      scene_ticket=1,
      memory_budget_bytes=1048576L,
    ) {
    Ok(c) => c
    Err(e) => fail("cache init failed: \{e}")
  }
  let (cache1, bundle1) = match
    cache0.admit_and_bake_deferred_chunk(
      manifest~,
      events~,
      payload~,
      capabilities=t_default_caps(),
      backend=WebGpu,
      cube_resolution=16,
      irradiance_resolution=8,
      specular_mip_count=4,
      brdf_lut_resolution=16,
      sample_count=32,
      lut_sample_count=64,
    ) {
    Ok(pair) => pair
    Err(e) => fail("gen-1 bake failed: \{e}")
  }
  // Device loss advances active generation from 1 -> 2
  let cache2 = match
    cache1.on_device_replaced(new_device_generation=2, new_scene_ticket=1) {
    Ok(c) => c
    Err(e) => fail("device replacement failed: \{e}")
  }
  let staged_old : StagedEnvironmentRecord = {
    plan: bundle1.plan,
    staged_faces: 6,
    staged_specular_mips: bundle1.pmrem.mip_count,
    irradiance_staged: true,
    brdf_lut_staged: true,
  }
  // Late completion from generation 1 MUST be refused by v5_proofs::generation_equal
  assert_true(
    cache2.publish_complete_bundle(bundle=bundle1, staged=staged_old)
    is Err(StaleGeneration(expected=2, actual=1)),
  )
  // Digest-only lookup of gen-1 bundle under gen-2 MUST be refused by v5_proofs::generation_equal
  assert_true(
    cache1.lookup_active_bundle(requested_device_generation=2)
    is Err(StaleGeneration(expected=2, actual=1)),
  )
  // Partial staged bake (missing LUT) MUST be refused even on current generation
  let partial_staged : StagedEnvironmentRecord = {
    ..staged_old,
    brdf_lut_staged: false,
  }
  assert_true(
    cache0.publish_complete_bundle(bundle=bundle1, staged=partial_staged)
    is Err(IncompleteBake(_)),
  )
}

///|
test "SWB5-046: acceptance deterministic analytic hemisphere fallback for absent and refused HDR" {
  let fallback = AnalyticHemisphereProfile::default_profile()
  let cache_absent = match
    EnvironmentCache::new(
      device_generation=1,
      scene_ticket=1,
      memory_budget_bytes=1048576L,
      fallback~,
    ) {
    Ok(c) => c
    Err(e) => fail("cache init failed: \{e}")
  }
  let cache_refused = cache_absent.record_refusal(
    input_digest=compute_sha256_bytes(build_fixture_neg_truncated_rle_scanline()),
    reason="truncated_rle_scanline",
  )

  let (mode_a, rgb_a) = match
    cache_absent.resolve_active_diffuse_lighting(0.0, 1.0, 0.0) {
    Ok(p) => p
    Err(e) => fail("absent fallback lighting failed: \{e}")
  }
  let (mode_r, rgb_r) = match
    cache_refused.resolve_active_diffuse_lighting(0.0, 1.0, 0.0) {
    Ok(p) => p
    Err(e) => fail("refused fallback lighting failed: \{e}")
  }
  assert_eq(mode_a, AnalyticHemisphereFallback)
  assert_eq(mode_r, AnalyticHemisphereFallback)
  assert_eq(rgb_a, rgb_r)
  assert_true(t_approx_d(rgb_a.0, 0.62) && t_approx_d(rgb_a.1, 0.72) && t_approx_d(rgb_a.2, 0.88))

  // Valid HDR activates only after complete bake
  let (payload, manifest, events) = t_sun_chunk_manifest()
  let (cache_hdr, _) = match
    cache_absent.admit_and_bake_deferred_chunk(
      manifest~,
      events~,
      payload~,
      capabilities=t_default_caps(),
      backend=WebGpu,
      cube_resolution=16,
      irradiance_resolution=8,
      specular_mip_count=4,
      brdf_lut_resolution=16,
      sample_count=32,
      lut_sample_count=64,
    ) {
    Ok(pair) => pair
    Err(e) => fail("valid HDR bake failed: \{e}")
  }
  let (mode_h, rgb_h) = match
    cache_hdr.resolve_active_diffuse_lighting(0.0, 1.0, 0.0) {
    Ok(p) => p
    Err(e) => fail("baked HDR lighting failed: \{e}")
  }
  assert_eq(mode_h, BakedHdr)
  assert_true(rgb_h.0 + rgb_h.1 + rgb_h.2 > 0.1)
}

///|
test "SWB5-046: negative control blank HDR map and blank/invalid hemisphere profile refused" {
  // Blank (0,0,0) map presented as valid HDR is detected and refused
  assert_true(
    audit_active_environment_not_blank(BakedHdr, (0.0, 0.0, 0.0))
    is Err(InvalidProfile(_)),
  )
  // NaN lighting sample is detected and refused
  assert_true(
    audit_active_environment_not_blank(BakedHdr, (0.0 / 0.0, 0.5, 0.5))
    is Err(InvalidProfile(_)),
  )
  // Blank zero-radiance analytic hemisphere profile is refused
  assert_true(
    AnalyticHemisphereProfile::new(
      profile_id="blank_mutant",
      sky_color_linear=(0.0, 0.0, 0.0),
      ground_color_linear=(0.0, 0.0, 0.0),
      intensity=1.0,
    )
    is Err(InvalidProfile(_)),
  )
  // Non-unit up_axis is refused
  assert_true(
    AnalyticHemisphereProfile::new(
      profile_id="bad_up",
      sky_color_linear=(0.5, 0.5, 0.5),
      ground_color_linear=(0.2, 0.2, 0.2),
      intensity=1.0,
      up_axis=(0.0, 2.0, 0.0),
    )
    is Err(InvalidProfile(_)),
  )
}

///|
test "SWB5-047: acceptance EnvironmentPlan and EnvironmentCache budget admission via v5_proofs::fits_byte_budget" {
  let key = match
    EnvironmentGenerationKey::new(
      hdr_sha256=compute_sha256_bytes(build_fixture_valid_rle_standard()),
      orientation=MinusYPlusX,
      exposure=1.25,
      cube_resolution=64,
      sample_table_sha256=compute_sha256_utf8("sample_tbl_v1"),
      brdf_lut_sha256=compute_sha256_utf8("brdf_lut_v1"),
      backend=WebGl2,
      device_generation=1,
    ) {
    Ok(k) => k
    Err(e) => fail("unexpected error: \{e}")
  }
  let caps_no_filter : EnvironmentCapabilities = {
    color_renderable: true,
    float_linear_filterable: false,
    storage_write_supported: false,
    max_cube_resolution: 256,
  }
  // irr=12288, specular 7 mips=262128, lut=16384 -> exact total = 290800 bytes
  let exact_total = 290800L
  let plan = match
    EnvironmentPlan::preflight(
      key~,
      scene_ticket=3,
      capabilities=caps_no_filter,
      irradiance_resolution=16,
      specular_mip_count=7,
      brdf_lut_resolution=64,
      used_budget_bytes=0L,
      memory_budget_bytes=exact_total,
    ) {
    Ok(p) => p
    Err(e) => fail("expected exact-budget preflight to pass, got \{e}")
  }
  assert_eq(plan.total_allocation_bytes, exact_total)
  assert_eq(plan.sampling_mode, ManualBilinearFilter)
  assert_true(audit_environment_plan_mip_accounting(plan) is Ok(_))
}

///|
test "SWB5-047: negative control over-budget preserves active HDR, overflow refused, and free-mip mutant caught" {
  let key = match
    EnvironmentGenerationKey::new(
      hdr_sha256=compute_sha256_bytes(build_fixture_valid_rle_standard()),
      orientation=MinusYPlusX,
      exposure=1.25,
      cube_resolution=64,
      sample_table_sha256=compute_sha256_utf8("sample_tbl_v1"),
      brdf_lut_sha256=compute_sha256_utf8("brdf_lut_v1"),
      backend=WebGl2,
      device_generation=1,
    ) {
    Ok(k) => k
    Err(e) => fail("unexpected error: \{e}")
  }
  let caps = t_default_caps()
  let exact_total = 290800L

  // 1. 1 byte over budget refused by v5_proofs::fits_byte_budget
  assert_true(
    EnvironmentPlan::preflight(
      key~,
      scene_ticket=3,
      capabilities=caps,
      irradiance_resolution=16,
      specular_mip_count=7,
      brdf_lut_resolution=64,
      used_budget_bytes=1L,
      memory_budget_bytes=exact_total,
    )
    is Err(MipAllocationBudgetExceeded(..)),
  )

  // 2. 32-bit Int wraparound refused safely by v5_proofs::fits_byte_budget
  assert_true(
    EnvironmentPlan::preflight(
      key~,
      scene_ticket=3,
      capabilities=caps,
      irradiance_resolution=16,
      specular_mip_count=7,
      brdf_lut_resolution=64,
      used_budget_bytes=2147483640L,
      memory_budget_bytes=2147483647L,
    )
    is Err(MipAllocationBudgetExceeded(..)),
  )

  // 3. Int64 domain overflow refused
  assert_true(
    EnvironmentPlan::preflight(
      key~,
      scene_ticket=3,
      capabilities=caps,
      irradiance_resolution=16,
      specular_mip_count=7,
      brdf_lut_resolution=64,
      used_budget_bytes=9223372036854775800L,
      memory_budget_bytes=9223372036854775807L,
    )
    is Err(ArithmeticOverflow(_)),
  )

  // 4. Mutant plan counting mip level 1 as 0 bytes (free) caught by audit_environment_plan_mip_accounting
  let valid_plan = match
    EnvironmentPlan::preflight(
      key~,
      scene_ticket=3,
      capabilities=caps,
      irradiance_resolution=16,
      specular_mip_count=7,
      brdf_lut_resolution=64,
      used_budget_bytes=0L,
      memory_budget_bytes=exact_total,
    ) {
    Ok(p) => p
    Err(e) => fail("unexpected error: \{e}")
  }
  let bad_mips = valid_plan.specular_mip_bytes.copy()
  bad_mips[1] = 0L
  let free_mip_mutant : EnvironmentPlan = {
    ..valid_plan,
    specular_mip_bytes: bad_mips,
  }
  assert_true(
    audit_environment_plan_mip_accounting(free_mip_mutant)
    is Err(InvalidBudget(_)),
  )

  // 5. Over-budget request against live EnvironmentCache preserves original active HDR untouched
  let (payload, manifest, events) = t_sun_chunk_manifest()
  let cache0 = match
    EnvironmentCache::new(
      device_generation=1,
      scene_ticket=1,
      memory_budget_bytes=65536L,
    ) {
    Ok(c) => c
    Err(e) => fail("cache init failed: \{e}")
  }
  // Small bake fits inside 65536B (irr=8 -> 3072B, spec res=16 4 mips -> 16320B, lut=16 -> 1024B => 20416B)
  let (cache1, bundle1) = match
    cache0.admit_and_bake_deferred_chunk(
      manifest~,
      events~,
      payload~,
      capabilities=caps,
      backend=WebGpu,
      cube_resolution=16,
      irradiance_resolution=8,
      specular_mip_count=4,
      brdf_lut_resolution=16,
      sample_count=32,
      lut_sample_count=64,
    ) {
    Ok(pair) => pair
    Err(e) => fail("in-budget bake failed: \{e}")
  }
  assert_eq(cache1.used_budget_bytes, 20416L)
  // Large bake (res=64 -> >260KB) exceeds 65536B budget; must fail while keeping bundle1 active
  let res_over = cache1.admit_and_bake_deferred_chunk(
    manifest~,
    events~,
    payload~,
    capabilities=caps,
    backend=WebGpu,
    cube_resolution=64,
    irradiance_resolution=16,
    specular_mip_count=7,
    brdf_lut_resolution=64,
    sample_count=32,
    lut_sample_count=64,
  )
  assert_true(res_over is Err(MipAllocationBudgetExceeded(..)))
  assert_eq(cache1.active_bundle, Some(bundle1))
}

///|
test "SWB5-048: acceptance deferred HDR chunk identity verification and post-hydration bake admission" {
  let (payload, manifest, events) = t_sun_chunk_manifest()
  let verified = match verify_deferred_chunk_bytes(manifest, payload) {
    Ok(v) => v
    Err(e) => fail("deferred chunk verification failed: \{e}")
  }
  assert_eq(verified.verified_sha256, manifest.expected_sha256)
  assert_true(audit_deferred_chunk_request_order(manifest, events) is Ok(_))

  let cache0 = match
    EnvironmentCache::new(
      device_generation=1,
      scene_ticket=1,
      memory_budget_bytes=1048576L,
    ) {
    Ok(c) => c
    Err(e) => fail("cache init failed: \{e}")
  }
  let (cache1, bundle) = match
    cache0.admit_and_bake_deferred_chunk(
      manifest~,
      events~,
      payload~,
      capabilities=t_default_caps(),
      backend=WebGpu,
      cube_resolution=16,
      irradiance_resolution=8,
      specular_mip_count=4,
      brdf_lut_resolution=16,
      sample_count=32,
      lut_sample_count=64,
    ) {
    Ok(pair) => pair
    Err(e) => fail("end-to-end deferred chunk bake failed: \{e}")
  }
  assert_eq(cache1.active_mode, BakedHdr)
  assert_eq(bundle.source.hdr_sha256, manifest.expected_sha256)
  assert_eq(bundle.source.clamp_stats.clamped_count, 1)

  // N10-B deferred manifest contract check (`jenevelle-v5-deferred-manifest/1`, content-addressed path)
  let n10_path = "/assets/v5/deferred/outdoor-sun." +
    manifest.expected_sha256 +
    ".hdr"
  assert_true(
    verify_n10_deferred_ibl_manifest_entry(
      manifest_schema="jenevelle-v5-deferred-manifest/1",
      entry_kind="ibl_pmrem",
      entry_path=n10_path,
      expected_sha256=manifest.expected_sha256,
      expected_size_bytes=payload.length(),
      payload~,
    )
    is Ok(_),
  )
}

///|
test "SWB5-048: negative control mutated chunk with original filename and eager SSR/hydration preload refused" {
  let (payload, manifest, events) = t_sun_chunk_manifest()
  let cache0 = match
    EnvironmentCache::new(
      device_generation=1,
      scene_ticket=1,
      memory_budget_bytes=1048576L,
    ) {
    Ok(c) => c
    Err(e) => fail("cache init failed: \{e}")
  }

  // 1. Mutated chunk retaining original filename & byte length refused BEFORE decode/bake
  let mutated_arr = FixedArray::make(payload.length(), b'\x00')
  for i = 0; i < payload.length(); i = i + 1 {
    mutated_arr[i] = payload[i]
  }
  mutated_arr[payload.length() - 1] = (mutated_arr[payload.length() - 1].to_int() ^ 0xFF).to_byte()
  let mutated = Bytes::from_array(mutated_arr)
  assert_true(
    cache0.admit_and_bake_deferred_chunk(
      manifest~,
      events~,
      payload=mutated,
      capabilities=t_default_caps(),
      backend=WebGpu,
      cube_resolution=16,
      irradiance_resolution=8,
      specular_mip_count=4,
      brdf_lut_resolution=16,
      sample_count=32,
      lut_sample_count=64,
    )
    is Err(ChunkDigestMismatch(..)),
  )

  // 2. N10-B deferred manifest entry with tampered payload or non-content-addressed path refused
  let n10_path = "/assets/v5/deferred/outdoor-sun." +
    manifest.expected_sha256 +
    ".hdr"
  assert_true(
    verify_n10_deferred_ibl_manifest_entry(
      manifest_schema="jenevelle-v5-deferred-manifest/1",
      entry_kind="ibl_pmrem",
      entry_path=n10_path,
      expected_sha256=manifest.expected_sha256,
      expected_size_bytes=payload.length(),
      payload=mutated,
    )
    is Err(ChunkDigestMismatch(..)),
  )
  assert_true(
    verify_n10_deferred_ibl_manifest_entry(
      manifest_schema="jenevelle-v5-deferred-manifest/1",
      entry_kind="ibl_pmrem",
      entry_path="/assets/v5/eager/outdoor-sun.hdr",
      expected_sha256=manifest.expected_sha256,
      expected_size_bytes=payload.length(),
      payload~,
    )
    is Err(InvalidChunkManifest(_)),
  )

  // 3. Eager preload during InitialSsrResponse refused by request-order audit
  let eager_events : Array[ChunkRequestEvent] = [
    {
      chunk_id: manifest.chunk_id,
      filename: manifest.filename,
      phase: InitialSsrResponse,
      seq: 1,
    },
    {
      chunk_id: manifest.chunk_id,
      filename: manifest.filename,
      phase: DeferredEnvironmentRequest,
      seq: 2,
    },
  ]
  assert_true(
    cache0.admit_and_bake_deferred_chunk(
      manifest~,
      events=eager_events,
      payload~,
      capabilities=t_default_caps(),
      backend=WebGpu,
      cube_resolution=16,
      irradiance_resolution=8,
      specular_mip_count=4,
      brdf_lut_resolution=16,
      sample_count=32,
      lut_sample_count=64,
    )
    is Err(UnexpectedEagerChunkRequest(..)),
  )
}

///|
test "N04-A: canonical cube face order and complete 10-fixture catalog verification" {
  let faces = canonical_cube_face_order()
  assert_eq(faces.length(), 6)
  assert_eq(faces[0], PosX)
  assert_eq(faces[1], NegX)
  assert_eq(faces[2], PosY)
  assert_eq(faces[3], NegY)
  assert_eq(faces[4], PosZ)
  assert_eq(faces[5], NegZ)
  assert_eq(PosX.direction_for_st(0.5, -0.25), (1.0, 0.25, -0.5))
  assert_eq(NegZ.direction_for_st(0.5, 0.25), (-0.5, -0.25, -1.0))

  let catalog = v5_rgbe_fixture_catalog()
  assert_eq(catalog.length(), 10)
  let mut pos_count = 0
  let mut neg_count = 0
  for i = 0; i < catalog.length(); i = i + 1 {
    let spec = catalog[i]
    assert_true(is_valid_sha256_hex(spec.payload_sha256))
    let res = decode_rgbe_environment(spec.fixture_id, spec.payload)
    if spec.expect_valid {
      pos_count = pos_count + 1
      let dec = match res {
        Ok(d) => d
        Err(e) => fail("positive fixture \{spec.fixture_id} failed: \{e}")
      }
      assert_eq(dec.source.width, spec.expected_width)
      assert_eq(dec.source.height, spec.expected_height)
      assert_eq(Some(dec.source.orientation), spec.expected_orientation)
      assert_eq(Some(dec.source.encoding_form), spec.expected_encoding)
      assert_true(t_approx_d(dec.source.exposure, spec.expected_exposure))
      assert_eq(
        dec.source.clamp_stats.clamped_count,
        spec.expected_clamped_count,
      )
      assert_eq(dec.source.hdr_sha256, spec.payload_sha256)
    } else {
      neg_count = neg_count + 1
      assert_true(res is Err(_))
    }
  }
  assert_eq(pos_count, 4)
  assert_eq(neg_count, 6)
}
