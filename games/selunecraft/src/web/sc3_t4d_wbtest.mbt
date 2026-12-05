///|
fn json_obj(pairs : Array[(String, Json)]) -> Json {
  let m : Map[String, Json] = Map([])
  for p in pairs {
    m[p.0] = p.1
  }
  Json::object(m)
}

///|
fn json_vec3(x : Double, y : Double, z : Double) -> Json {
  Json::array([Json::number(x), Json::number(y), Json::number(z)])
}

///|
fn citrine_meta_json() -> Json {
  json_obj([
    ("schema", Json::string("selunecraft-tri6-v1")),
    ("name", Json::string("CitrineSolarOrb")),
    ("units", Json::string("m")),
    ("unit_scale", Json::number(1.0)),
    ("up_axis", Json::string("+Y")),
    ("origin", Json::string("core_center")),
    ("triangles", Json::number(96.0)),
    ("vertices", Json::number(288.0)),
    ("floats", Json::number(1728.0)),
    ("stride_bytes", Json::number(24.0)),
    ("bounds_min", json_vec3(-0.342, -0.159806, -0.317097)),
    ("bounds_max", json_vec3(0.342, 0.159806, 0.317097)),
  ])
}

///|
fn lunar_meta_json() -> Json {
  json_obj([
    ("schema", Json::string("selunecraft-tri6-v1")),
    ("name", Json::string("BluishWhiteLunarOrb")),
    ("units", Json::string("m")),
    ("unit_scale", Json::number(1.0)),
    ("up_axis", Json::string("+Y")),
    ("origin", Json::string("core_center")),
    ("triangles", Json::number(104.0)),
    ("vertices", Json::number(312.0)),
    ("floats", Json::number(1872.0)),
    ("stride_bytes", Json::number(24.0)),
    ("bounds_min", json_vec3(-0.34, -0.17, -0.315243)),
    ("bounds_max", json_vec3(0.34, 0.17, 0.315243)),
  ])
}

///|
fn make_unit_tri_buf(tris : Int32) -> FixedArray[Float] {
  let out = FixedArray::make(tris * 18, 0.0F)
  for t in 0..<tris {
    let base = t * 18
    // Vertex 0: (0, 0, 0), rgb (0.5, 0.5, 0.5)
    out[base + 0] = 0.0F
    out[base + 1] = 0.0F
    out[base + 2] = 0.0F
    out[base + 3] = 0.5F
    out[base + 4] = 0.5F
    out[base + 5] = 0.5F
    // Vertex 1: (0.2, 0, 0), rgb (0.5, 0.5, 0.5)
    out[base + 6] = 0.2F
    out[base + 7] = 0.0F
    out[base + 8] = 0.0F
    out[base + 9] = 0.5F
    out[base + 10] = 0.5F
    out[base + 11] = 0.5F
    // Vertex 2: (0, 0.2, 0), rgb (0.5, 0.5, 0.5)
    out[base + 12] = 0.0F
    out[base + 13] = 0.2F
    out[base + 14] = 0.0F
    out[base + 15] = 0.5F
    out[base + 16] = 0.5F
    out[base + 17] = 0.5F
  }
  out
}

///|
fn append_one_triangle(src : FixedArray[Float]) -> FixedArray[Float] {
  let n = src.length()
  let out = FixedArray::make(n + 18, 0.0F)
  for i in 0..<n {
    out[i] = src[i]
  }
  // Small triangle strictly inside orb bounds so bounds_min / bounds_max stay identical.
  out[n + 0] = 0.0F
  out[n + 1] = 0.0F
  out[n + 2] = 0.0F
  out[n + 3] = 0.9F
  out[n + 4] = 0.8F
  out[n + 5] = 0.5F
  out[n + 6] = 0.05F
  out[n + 7] = 0.0F
  out[n + 8] = 0.0F
  out[n + 9] = 0.9F
  out[n + 10] = 0.8F
  out[n + 11] = 0.5F
  out[n + 12] = 0.0F
  out[n + 13] = 0.05F
  out[n + 14] = 0.0F
  out[n + 15] = 0.9F
  out[n + 16] = 0.8F
  out[n + 17] = 0.5F
  out
}

///|
fn remove_one_triangle(src : FixedArray[Float]) -> FixedArray[Float] {
  let n = src.length() - 18
  let out = FixedArray::make(n, 0.0F)
  for i in 0..<n {
    out[i] = src[i]
  }
  out
}

///|
fn build_full_release_inventory(
  omit_member? : String = "",
  duplicate_member? : String = "",
  bad_provenance_member? : String = "",
) -> Json {
  let digest = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  let entries : Array[Json] = []
  let req = v3_required_inventory()
  for pair in req {
    let card_id = pair.0
    let member_id = pair.1
    if omit_member.length() > 0 && member_id == omit_member {
      continue
    }
    let prov = if bad_provenance_member == member_id {
      Json::string("ripped-third-party")
    } else {
      Json::string("original-asset")
    }
    let is_vfx = card_id == "SC3-DA-014" ||
      card_id == "SC3-DA-015" ||
      card_id == "SC3-DA-016" ||
      card_id == "SC3-DA-017" ||
      card_id == "SC3-DA-018" ||
      card_id == "SC3-DA-019" ||
      card_id == "SC3-DA-020"
    let def_key = if is_vfx { "effect_def" } else { "package" }
    let def_val = if is_vfx {
      Json::string("vfx/" + member_id + ".json")
    } else {
      Json::string("assets/models/" + member_id + "/" + member_id + ".glb")
    }
    let entry = json_obj([
      ("card_id", Json::string(card_id)),
      ("member_id", Json::string(member_id)),
      (def_key, def_val),
      ("digest", Json::string("sha256:" + digest)),
      ("provenance", prov),
      ("receipts_passed", Json::boolean(true)),
      ("bounds_ok", Json::boolean(true)),
    ])
    entries.push(entry)
    if duplicate_member == member_id {
      entries.push(entry)
    }
  }
  json_obj([("version", Json::number(3.0)), ("entries", Json::array(entries))])
}

///|
test "SC3-D-001 scale and axis contract" {
  let solar_buf = moonglow_mesh_raw(1)
  let solar_card = citrine_solar_orb_card()
  // Acceptance: 1 block = 1.0 m and +Y up
  assert_eq(check_asset(citrine_meta_json(), solar_buf, solar_card), Ok(()))

  // Negative control 1: centimetres with +Y up -> WrongScale
  let cm_meta = json_obj([
    ("schema", Json::string("selunecraft-tri6-v1")),
    ("units", Json::string("cm")),
    ("unit_scale", Json::number(0.01)),
    ("up_axis", Json::string("+Y")),
    ("triangles", Json::number(96.0)),
    ("bounds_min", json_vec3(-0.342, -0.159806, -0.317097)),
    ("bounds_max", json_vec3(0.342, 0.159806, 0.317097)),
  ])
  assert_eq(check_asset(cm_meta, solar_buf, solar_card), Err(WrongScale))

  // Negative control 2: metres with +Z up -> WrongAxis
  let z_up_meta = json_obj([
    ("schema", Json::string("selunecraft-tri6-v1")),
    ("units", Json::string("m")),
    ("unit_scale", Json::number(1.0)),
    ("up_axis", Json::string("+Z")),
    ("triangles", Json::number(96.0)),
    ("bounds_min", json_vec3(-0.342, -0.159806, -0.317097)),
    ("bounds_max", json_vec3(0.342, 0.159806, 0.317097)),
  ])
  assert_eq(check_asset(z_up_meta, solar_buf, solar_card), Err(WrongAxis))
}

///|
test "SC3-D-002 texel density contract" {
  // 1.0 m x 1.0 m quad (2 triangles) on a 256 x 256 atlas.
  let pos : Array[Double] = [
    0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.0,
    0.0, 1.0, 0.0,
  ]
  let make_uv = fn(texels : Double) -> Array[Double] {
    let s = texels / 256.0
    [0.0, 0.0, s, 0.0, s, s, 0.0, 0.0, s, s, 0.0, s]
  }
  // Acceptance: 16, 15, and 17 texels per block
  for target in [15.0, 16.0, 17.0] {
    let d = texel_density(make_uv(target), pos, 256, 256)
    assert_true((d - target).abs() < 1.0e-9)
    match check_texel_density(make_uv(target), pos, 256, 256) {
      Ok(measured) => assert_true((measured - target).abs() < 1.0e-9)
      Err(_) => fail("expected texel density \{target} to pass")
    }
  }
  // Negative control: 14 and 18 texels per block
  assert_eq(
    check_texel_density(make_uv(14.0), pos, 256, 256),
    Err(TexelDensityOutOfRange),
  )
  assert_eq(
    check_texel_density(make_uv(18.0), pos, 256, 256),
    Err(TexelDensityOutOfRange),
  )
}

///|
test "SC3-D-003 triangle budgets and shipping Moonglow meshes" {
  // Verify shipping Moonglow exports and compatibility alias
  assert_eq(mc_moonglow_mesh(1).length(), 1728)
  assert_eq(mc_moonglow_mesh(2).length(), 1872)
  assert_eq(mc_moonglow_mesh(0).length(), 0)
  assert_eq(mc_moonglow_mesh(99).length(), 0)
  assert_eq(mc_moonmote_mesh(1).length(), 1728)
  assert_eq(mc_moonmote_mesh(2).length(), 1872)

  let solar_buf = moonglow_mesh_raw(1)
  let lunar_buf = moonglow_mesh_raw(2)
  assert_eq(solar_buf.length(), 96 * 18)
  assert_eq(lunar_buf.length(), 104 * 18)

  // Acceptance: exact shipping orbs pass at their card budgets (96 and 104)
  assert_eq(
    check_asset(citrine_meta_json(), solar_buf, citrine_solar_orb_card()),
    Ok(()),
  )
  assert_eq(
    check_asset(lunar_meta_json(), lunar_buf, bluish_white_lunar_orb_card()),
    Ok(()),
  )

  // Same Citrine Solar Orb with 1 extra triangle (97 > 96) fails with OverBudget(97, 96)
  let solar_97 = append_one_triangle(solar_buf)
  let meta_97 = json_obj([
    ("schema", Json::string("selunecraft-tri6-v1")),
    ("triangles", Json::number(97.0)),
    ("vertices", Json::number(291.0)),
    ("floats", Json::number(1746.0)),
    ("bounds_min", json_vec3(-0.342, -0.159806, -0.317097)),
    ("bounds_max", json_vec3(0.342, 0.159806, 0.317097)),
  ])
  assert_eq(
    check_asset(meta_97, solar_97, citrine_solar_orb_card()),
    Err(OverBudget(97, 96)),
  )

  // Negative control: creature of 6,000 triangles against budget of 1,500 reports both numbers
  let big_buf = make_unit_tri_buf(6000)
  let big_meta = json_obj([
    ("schema", Json::string("selunecraft-tri6-v1")),
    ("triangles", Json::number(6000.0)),
    ("bounds_min", json_vec3(0.0, 0.0, 0.0)),
    ("bounds_max", json_vec3(0.2, 0.2, 0.0)),
  ])
  let creature_card = AssetCard::new(
    "SC3-DA-TEST",
    RigidGround,
    1500,
    (-1.0, 0.0, -1.0),
    (1.0, 2.0, 1.0),
    bounds_tolerance=0.1,
  )
  assert_eq(
    check_asset(big_meta, big_buf, creature_card),
    Err(OverBudget(6000, 1500)),
  )
}

///|
test "SC3-D-004 runtime package format" {
  // Acceptance 1: static orb package (.glb + .tri6.bin + .tri6.json)
  let orb_files = [
    "CitrineSolarOrb.glb", "CitrineSolarOrb.tri6.bin", "CitrineSolarOrb.tri6.json",
  ]
  assert_eq(check_package(orb_files, StaticFloating), Ok(()))

  // Acceptance 2: rigid-part GlowSheep (.glb + part .tri6.bin + versioned .parts.json)
  let sheep_files = [
    "glowsheep.glb", "glowsheep.body.tri6.bin", "glowsheep.head.tri6.bin", "glowsheep.parts.json",
  ]
  assert_eq(check_package(sheep_files, RigidGround), Ok(()))
  let sheep_manifest = json_obj([
    ("version", Json::number(1.0)),
    (
      "parts",
      Json::array([
        json_obj([
          ("name", Json::string("body")),
          ("parent", Json::null()),
          ("rest_offset", json_vec3(0.0, 0.4, 0.0)),
          ("file", Json::string("glowsheep.body.tri6.bin")),
        ]),
        json_obj([
          ("name", Json::string("head")),
          ("parent", Json::string("body")),
          ("rest_offset", json_vec3(0.0, 0.42, 0.56)),
          ("file", Json::string("glowsheep.head.tri6.bin")),
        ]),
      ]),
    ),
    (
      "clips",
      Json::array([
        json_obj([
          ("name", Json::string("idle")),
          ("frame_count", Json::number(90.0)),
        ]),
      ]),
    ),
  ])
  assert_eq(check_parts_manifest(sheep_manifest, sheep_files), Ok(()))

  // Negative control: rigid-part export without its parts manifest -> BadPackage
  let sheep_no_manifest = [
    "glowsheep.glb", "glowsheep.body.tri6.bin", "glowsheep.head.tri6.bin",
  ]
  match check_package(sheep_no_manifest, RigidGround) {
    Err(BadPackage(msg)) => assert_true(msg.contains("parts.json"))
    _ => fail("expected BadPackage for missing manifest")
  }

  // Missing .glb source also rejected
  match
    check_package(
      ["CitrineSolarOrb.tri6.bin", "CitrineSolarOrb.tri6.json"],
      StaticFloating,
    ) {
    Err(BadPackage(msg)) => assert_true(msg.contains(".glb"))
    _ => fail("expected BadPackage for missing .glb")
  }
}

///|
test "SC3-D-006 twin pole colour tokens and shipping Moonglow palettes" {
  // Acceptance: actual shipping Citrine Solar Orb and Bluish-White Lunar Orb palettes
  let solar_colors = match extract_palette_hex(moonglow_mesh_raw(1)) {
    Ok(c) => c
    Err(_) => fail("unexpected solar palette extraction error")
  }
  let lunar_colors = match extract_palette_hex(moonglow_mesh_raw(2)) {
    Ok(c) => c
    Err(_) => fail("unexpected lunar palette extraction error")
  }
  assert_eq(solar_colors.length(), 4)
  assert_eq(lunar_colors.length(), 6)
  assert_eq(check_palette(solar_colors, Solar), Ok(()))
  assert_eq(check_palette(lunar_colors, Lunar), Ok(()))

  // Negative control 1: lunar orb using moonglow aquamarine #38E8C6 -> BannedColour
  assert_eq(
    check_palette([0xF0F5FC, 0x38E8C6], Lunar),
    Err(BannedColour(0x38E8C6)),
  )
  // Negative control 2: lunar orb using amethyst/purple #B79CFF -> BannedColour
  assert_eq(
    check_palette([0xBAE6FD, 0xB79CFF], Lunar),
    Err(BannedColour(0xB79CFF)),
  )
  // Negative control 3: solar orb using fire-red #FF4500 or hostile pink #FF758F -> BannedColour
  assert_eq(
    check_palette([0xFBBF24, 0xFF4500], Solar),
    Err(BannedColour(0xFF4500)),
  )
  assert_eq(
    check_palette([0xFDE68A, 0xFF758F], Solar),
    Err(BannedColour(0xFF758F)),
  )
}

///|
test "SC3-D-009 model origins" {
  // Acceptance 1: grounded GlowSheep at foot plane centre (y_min = 0)
  let sheep_meta = json_obj([
    ("origin", Json::string("base_center")),
    ("bounds_min", json_vec3(-0.45, 0.0, -0.45)),
    ("bounds_max", json_vec3(0.45, 1.10, 0.70)),
  ])
  assert_eq(check_origin(sheep_meta, RigidGround), Ok(()))

  // Acceptance 2: floating Lunar Orb at core centre (shards/wake excluded via core_bounds)
  assert_eq(check_origin(citrine_meta_json(), StaticFloating), Ok(()))
  assert_eq(check_origin(lunar_meta_json(), StaticFloating), Ok(()))
  let lunar_core_meta = json_obj([
    ("origin", Json::string("core_center")),
    ("core_bounds_min", json_vec3(-0.13, -0.17, -0.13)),
    ("core_bounds_max", json_vec3(0.13, 0.17, 0.13)),
    ("bounds_min", json_vec3(-0.34, -0.17, -0.50)),
    ("bounds_max", json_vec3(0.34, 0.17, 0.315)),
  ])
  assert_eq(check_origin(lunar_core_meta, StaticFloating), Ok(()))

  // Negative control: GlowSheep with origin at the head (y in [-1.1, 0.0]) -> WrongOrigin
  let sheep_head_origin = json_obj([
    ("origin", Json::string("head")),
    ("bounds_min", json_vec3(-0.45, -1.10, -0.45)),
    ("bounds_max", json_vec3(0.45, 0.0, 0.70)),
  ])
  match check_origin(sheep_head_origin, RigidGround) {
    Err(WrongOrigin(_)) => ()
    _ => fail("expected WrongOrigin for head-origin sheep")
  }
  // Even without the string tag, foot plane not at y = 0 is rejected
  let sheep_shifted = json_obj([
    ("bounds_min", json_vec3(-0.45, -1.10, -0.45)),
    ("bounds_max", json_vec3(0.45, 0.0, 0.70)),
  ])
  match check_origin(sheep_shifted, RigidGround) {
    Err(WrongOrigin(_)) => ()
    _ => fail("expected WrongOrigin for shifted sheep bounds")
  }
}

///|
test "SC3-D-010 import matches export metadata" {
  let solar_buf = moonglow_mesh_raw(1)
  let solar_meta = citrine_meta_json()
  let solar_card = citrine_solar_orb_card()

  // Acceptance: recomputed count and bounds equal .tri6.json
  assert_eq(check_asset(solar_meta, solar_buf, solar_card), Ok(()))

  // Negative control 1: 1 triangle removed (95 tris, still under 96 card budget!) with metadata unchanged
  let fewer_buf = remove_one_triangle(solar_buf)
  assert_eq(fewer_buf.length(), 95 * 18)
  assert_eq(
    check_asset(solar_meta, fewer_buf, solar_card),
    Err(MetadataMismatch("triangles")),
  )

  // Negative control 2: 1 vertex moved past recorded bounds with metadata unchanged
  let moved_buf = moonglow_mesh_raw(1)
  moved_buf[0] = 0.39F // past recorded max_x = 0.342, still inside card 0.40
  assert_eq(
    check_asset(solar_meta, moved_buf, solar_card),
    Err(MetadataMismatch("bounds_max")),
  )
}

///|
test "SC3-D-011 viewmodel layout" {
  // Acceptance: Moonsteel spear viewmodel in tri6 layout (multiple of 18 floats) with grip pivot at origin
  let spear_ok : FixedArray[Float] = [
    // Shaft triangle spanning y = -0.30 (butt) through origin (0,0,0) to y = +0.95 (blade tip)
    -0.03F, -0.30F, -0.03F, 0.41F, 0.55F, 0.78F,
    0.03F, -0.30F, 0.03F, 0.41F, 0.55F, 0.78F,
    0.00F, 0.95F, 0.00F, 0.73F, 0.94F, 1.00F,
    // Spearhead facet
    -0.08F, 0.70F, 0.00F, 0.73F, 0.94F, 1.00F,
    0.08F, 0.70F, 0.00F, 0.73F, 0.94F, 1.00F,
    0.00F, 1.00F, 0.00F, 0.73F, 0.94F, 1.00F,
  ]
  assert_eq(spear_ok.length() % 18, 0)
  assert_eq(check_viewmodel(spear_ok), Ok(()))

  // Also verify existing shipping gear sword mesh passes check_viewmodel
  let sword_buf = mc_gear_mesh(12)
  let sword_raw = FixedArray::make(sword_buf.length(), 0.0F)
  for i in 0..<sword_buf.length() {
    sword_raw[i] = sword_buf.get(i)
  }
  assert_eq(check_viewmodel(sword_raw), Ok(()))

  // Negative control 1: viewmodel with pivot at the blade tip (all geometry in [-1.30, 0.0]) -> BadViewmodel
  let spear_tip_pivot : FixedArray[Float] = [
    -0.03F, -1.30F, -0.03F, 0.41F, 0.55F, 0.78F,
    0.03F, -1.30F, 0.03F, 0.41F, 0.55F, 0.78F,
    0.00F, 0.00F, 0.00F, 0.73F, 0.94F, 1.00F,
  ]
  match check_viewmodel(spear_tip_pivot) {
    Err(BadViewmodel(_)) => ()
    _ => fail("expected BadViewmodel for blade-tip pivot")
  }

  // Negative control 2: buffer length not a multiple of 18 floats -> BadViewmodel
  let bad_len = FixedArray::make(12, 0.1F)
  match check_viewmodel(bad_len) {
    Err(BadViewmodel(_)) => ()
    _ => fail("expected BadViewmodel for non-18-stride buffer")
  }
}

///|
test "SC3-D-012 release inventory check" {
  // Acceptance: complete v3 inventory with every concrete asset, variant, and effect
  let full_inv = build_full_release_inventory()
  assert_eq(check_release(full_inv), Ok(()))

  // Negative control 1: missing small UmbraSlime variant while large UmbraSlime is present
  let missing_small = build_full_release_inventory(
    omit_member="umbraslime_small",
  )
  match check_release(missing_small) {
    Err(errs) => {
      let mut named = false
      for e in errs {
        if e.contains("umbraslime_small") {
          named = true
        }
      }
      assert_true(named)
    }
    Ok(_) => fail("expected missing umbraslime_small to fail release check")
  }

  // Negative control 2: duplicate entry violates 'exactly one shipping entry'
  let dup_inv = build_full_release_inventory(
    duplicate_member="citrine_solar_orb",
  )
  match check_release(dup_inv) {
    Err(errs) => {
      let mut saw_dup = false
      for e in errs {
        if e.contains("duplicate") && e.contains("citrine_solar_orb") {
          saw_dup = true
        }
      }
      assert_true(saw_dup)
    }
    Ok(_) => fail("expected duplicate entry to fail release check")
  }

  // Negative control 3: non-original provenance fails
  let bad_prov = build_full_release_inventory(
    bad_provenance_member="bluish_white_lunar_orb",
  )
  match check_release(bad_prov) {
    Err(errs) => {
      let mut saw_prov = false
      for e in errs {
        if e.contains("provenance") && e.contains("bluish_white_lunar_orb") {
          saw_prov = true
        }
      }
      assert_true(saw_prov)
    }
    Ok(_) => fail("expected bad provenance to fail release check")
  }
}

///|
test "SC3-D-015 reject non-finite or out-of-range data in strict order" {
  let solar_card = citrine_solar_orb_card()
  let zero = 0.0
  let nan_f = Float::from_double(zero / zero)
  let pos_inf_f = Float::from_double(1.0 / zero)
  let neg_inf_f = Float::from_double(-1.0 / zero)

  // Acceptance: finite positions and exact boundary colours 0.0 and 1.0
  let ok_buf = moonglow_mesh_raw(1)
  ok_buf[3] = 0.0F
  ok_buf[4] = 1.0F
  ok_buf[5] = 0.0F
  assert_eq(check_asset(citrine_meta_json(), ok_buf, solar_card), Ok(()))

  // Intentionally mismatched metadata (triangles: 1) to prove NonFinite and ColourRange
  // fire strictly BEFORE metadata comparison and scale/axis checks.
  let mismatched_meta = json_obj([
    ("schema", Json::string("selunecraft-tri6-v1")),
    ("units", Json::string("cm")),
    ("up_axis", Json::string("+Z")),
    ("triangles", Json::number(1.0)),
    ("bounds_min", json_vec3(0.0, 0.0, 0.0)),
    ("bounds_max", json_vec3(0.0, 0.0, 0.0)),
  ])

  // Negative control 1: NaN position -> NonFinite BEFORE colour, scale/axis, or metadata
  let nan_pos_buf = moonglow_mesh_raw(1)
  nan_pos_buf[0] = nan_f
  assert_eq(check_asset(mismatched_meta, nan_pos_buf, solar_card), Err(NonFinite))

  // Negative control 2: +Inf and -Inf colour -> NonFinite BEFORE colour range or metadata
  let inf_col_buf = moonglow_mesh_raw(1)
  inf_col_buf[4] = pos_inf_f
  assert_eq(check_asset(mismatched_meta, inf_col_buf, solar_card), Err(NonFinite))
  let ninf_col_buf = moonglow_mesh_raw(1)
  ninf_col_buf[5] = neg_inf_f
  assert_eq(
    check_asset(mismatched_meta, ninf_col_buf, solar_card),
    Err(NonFinite),
  )

  // Negative control 3: NaN anywhere in buffer wins even when an earlier vertex has colour 1.2
  let mixed_buf = moonglow_mesh_raw(1)
  mixed_buf[3] = 1.2F
  mixed_buf[18] = nan_f
  assert_eq(check_asset(mismatched_meta, mixed_buf, solar_card), Err(NonFinite))

  // Negative control 4: finite colour below 0 (-0.01) -> ColourRange BEFORE metadata
  let low_col_buf = moonglow_mesh_raw(1)
  low_col_buf[3] = -0.01F
  assert_eq(
    check_asset(mismatched_meta, low_col_buf, solar_card),
    Err(ColourRange),
  )

  // Negative control 5: finite colour above 1 (1.01 and 1.2) -> ColourRange BEFORE metadata
  let high_col_buf = moonglow_mesh_raw(1)
  high_col_buf[4] = 1.01F
  assert_eq(
    check_asset(mismatched_meta, high_col_buf, solar_card),
    Err(ColourRange),
  )
  let high_col_buf2 = moonglow_mesh_raw(1)
  high_col_buf2[5] = 1.2F
  assert_eq(
    check_asset(mismatched_meta, high_col_buf2, solar_card),
    Err(ColourRange),
  )
}
