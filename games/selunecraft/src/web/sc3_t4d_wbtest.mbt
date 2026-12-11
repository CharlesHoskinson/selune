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
fn ascii_bytes(s : String) -> Bytes {
  let out = FixedArray::make(s.length(), b'\x00')
  for i in 0..<s.length() {
    out[i] = (s[i].to_int() & 0xFF).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn floats_to_le_bytes(src : FixedArray[Float]) -> Bytes {
  let out = FixedArray::make(src.length() * 4, b'\x00')
  for i in 0..<src.length() {
    let bits = src[i].reinterpret_as_uint()
    let base = i * 4
    out[base] = (bits & 0xFFU).to_byte()
    out[base + 1] = ((bits >> 8) & 0xFFU).to_byte()
    out[base + 2] = ((bits >> 16) & 0xFFU).to_byte()
    out[base + 3] = ((bits >> 24) & 0xFFU).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn build_full_release_inventory_with_files(
  omit_member? : String = "",
  duplicate_member? : String = "",
  bad_provenance_member? : String = "",
  zero_hash_member? : String = "",
) -> (Json, Map[String, Bytes]) {
  let entries : Array[Json] = []
  let file_map : Map[String, Bytes] = Map([])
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
    let path = if is_vfx {
      "vfx/" + member_id + ".json"
    } else {
      "assets/models/" + member_id + "/" + member_id + ".glb"
    }
    let payload_bytes : Bytes = if member_id == "CitrineSolarOrb" {
      floats_to_le_bytes(moonglow_mesh_raw(1))
    } else if member_id == "BluishWhiteLunarOrb" {
      floats_to_le_bytes(moonglow_mesh_raw(2))
    } else {
      ascii_bytes("selunecraft-v3:" + card_id + ":" + member_id)
    }
    file_map[path] = payload_bytes
    let digest = if zero_hash_member == member_id {
      "0000000000000000000000000000000000000000000000000000000000000000"
    } else {
      @world.sha256_hex(payload_bytes)
    }
    let entry = json_obj([
      ("card_id", Json::string(card_id)),
      ("member_id", Json::string(member_id)),
      (def_key, Json::string(path)),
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
  (
    json_obj([("version", Json::number(3.0)), ("entries", Json::array(entries))]),
    file_map,
  )
}

///|
fn build_blender_members_inventory_with_files() -> (Json, Map[String, Bytes]) {
  let file_map : Map[String, Bytes] = Map([])
  let solar_bytes = floats_to_le_bytes(moonglow_mesh_raw(1))
  let lunar_bytes = floats_to_le_bytes(moonglow_mesh_raw(2))
  // Exact SHA-256 digests from blender-v3-assets/creatures/release-inventory.json
  let solar_sha = "78cda415eb12ebae5795418b6519ee11537af07ee0b2d79af572755d3b90657e"
  let lunar_sha = "66dcc88161b371e73c5f100c5841ca40e24365b94cb3d98055b3a2de0e42c22d"

  let make_member = fn(
    card_id : String,
    member_id : String,
    tris : Double,
    budget : Double,
    file_path : String,
    raw : Bytes,
    expected_sha : String,
  ) -> Json {
    file_map[file_path] = raw
    json_obj([
      ("card_id", Json::string(card_id)),
      ("member_id", Json::string(member_id)),
      ("triangles", Json::number(tris)),
      ("triangle_budget", Json::number(budget)),
      (
        "files",
        Json::array([
          json_obj([
            ("path", Json::string(file_path)),
            ("size_bytes", Json::number(raw.length().to_double())),
            ("sha256", Json::string(expected_sha)),
          ]),
        ]),
      ),
      (
        "provenance",
        json_obj([
          ("original_asset", Json::boolean(true)),
          ("derived_from_third_party", Json::boolean(false)),
          ("name_check_clean", Json::boolean(true)),
        ]),
      ),
      (
        "receipts",
        json_obj([
          ("finite_and_range_ok", Json::boolean(true)),
          ("non_degenerate_ok", Json::boolean(true)),
          ("ccw_outward_winding_ok", Json::boolean(true)),
          ("origin_ok", Json::boolean(true)),
          ("budget_ok", Json::boolean(true)),
          ("metadata_roundtrip_ok", Json::boolean(true)),
          ("glb_reimport_tri_match", Json::boolean(true)),
          ("glb_reimport_triangles", Json::number(tris)),
        ]),
      ),
    ])
  }

  let sheep_bytes = ascii_bytes("blender-v3:MoonSheep")
  let wolf_bytes = ascii_bytes("blender-v3:SilverWolf")
  let slime_bytes = ascii_bytes("blender-v3:UmbraSlime")
  let slime_sm_bytes = ascii_bytes("blender-v3:UmbraSlimeSmall")
  let stalker_bytes = ascii_bytes("blender-v3:StarStalker")
  let forge_bytes = ascii_bytes("blender-v3:AstralForge")

  let members : Array[Json] = [
    make_member(
      "SC3-DA-012",
      "CitrineSolarOrb",
      96.0,
      96.0,
      "CitrineSolarOrb.tri6.bin",
      solar_bytes,
      solar_sha,
    ),
    make_member(
      "SC3-DA-013",
      "BluishWhiteLunarOrb",
      104.0,
      104.0,
      "BluishWhiteLunarOrb.tri6.bin",
      lunar_bytes,
      lunar_sha,
    ),
    make_member(
      "SC3-DA-002",
      "MoonSheep",
      324.0,
      420.0,
      "creatures/MoonSheep.glb",
      sheep_bytes,
      @world.sha256_hex(sheep_bytes),
    ),
    make_member(
      "SC3-DA-006",
      "SilverWolf",
      372.0,
      420.0,
      "creatures/SilverWolf.glb",
      wolf_bytes,
      @world.sha256_hex(wolf_bytes),
    ),
    make_member(
      "SC3-DA-004",
      "UmbraSlime",
      140.0,
      180.0,
      "creatures/UmbraSlime.glb",
      slime_bytes,
      @world.sha256_hex(slime_bytes),
    ),
    make_member(
      "SC3-DA-004",
      "UmbraSlimeSmall",
      140.0,
      180.0,
      "creatures/UmbraSlimeSmall.glb",
      slime_sm_bytes,
      @world.sha256_hex(slime_sm_bytes),
    ),
    make_member(
      "SC3-DA-005",
      "StarStalker",
      372.0,
      600.0,
      "creatures/StarStalker.glb",
      stalker_bytes,
      @world.sha256_hex(stalker_bytes),
    ),
    make_member(
      "SC3-DA-022",
      "AstralForge",
      280.0,
      500.0,
      "creatures/AstralForge.glb",
      forge_bytes,
      @world.sha256_hex(forge_bytes),
    ),
  ]
  (
    json_obj([
      ("schema", Json::string("selunecraft-release-inventory-v1")),
      ("requirement_id", Json::string("SC3-D-012")),
      ("member_count", Json::number(8.0)),
      ("members", Json::array(members)),
    ]),
    file_map,
  )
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
  // Acceptance 1: complete v3 "entries" inventory backed by real file bytes & recomputed SHA-256
  let (full_inv, full_files) = build_full_release_inventory_with_files()
  assert_eq(check_release(full_inv), Ok(()))
  assert_eq(check_release_with_files(full_inv, full_files), Ok(()))

  // Acceptance 2: real Blender "members" schema with exact shipping Moonglow SHA-256 digests
  let (blender_inv, blender_files) = build_blender_members_inventory_with_files()
  assert_eq(
    check_release_with_files(
      blender_inv,
      blender_files,
      require_full_inventory=false,
    ),
    Ok(()),
  )
  // Full-release check on the 8-member partial pack reports ONLY missing unshipped members
  // (zero schema/card/receipt/digest errors on all 8 aligned members)
  match check_release(blender_inv) {
    Err(errs) => {
      assert_true(errs.length() > 0)
      for e in errs {
        assert_true(e.has_prefix("missing member: "))
      }
    }
    Ok(_) => fail("expected 8-member partial pack to report missing full-release members")
  }

  // Negative control 1: missing small UmbraSlime variant while large UmbraSlime is present
  let (missing_small, _) = build_full_release_inventory_with_files(
    omit_member="UmbraSlimeSmall",
  )
  match check_release(missing_small) {
    Err(errs) => {
      let mut named = false
      for e in errs {
        if e.contains("UmbraSlimeSmall") {
          named = true
        }
      }
      assert_true(named)
    }
    Ok(_) => fail("expected missing UmbraSlimeSmall to fail release check")
  }

  // Negative control 2: duplicate entry violates 'exactly one shipping entry'
  let (dup_inv, _) = build_full_release_inventory_with_files(
    duplicate_member="CitrineSolarOrb",
  )
  match check_release(dup_inv) {
    Err(errs) => {
      let mut saw_dup = false
      for e in errs {
        if e.contains("duplicate") && e.contains("CitrineSolarOrb") {
          saw_dup = true
        }
      }
      assert_true(saw_dup)
    }
    Ok(_) => fail("expected duplicate entry to fail release check")
  }

  // Negative control 3: non-original provenance fails
  let (bad_prov, _) = build_full_release_inventory_with_files(
    bad_provenance_member="BluishWhiteLunarOrb",
  )
  match check_release(bad_prov) {
    Err(errs) => {
      let mut saw_prov = false
      for e in errs {
        if e.contains("provenance") && e.contains("BluishWhiteLunarOrb") {
          saw_prov = true
        }
      }
      assert_true(saw_prov)
    }
    Ok(_) => fail("expected bad provenance to fail release check")
  }

  // Negative control 4: all-zero placeholder SHA-256 digest is rejected
  let (zero_hash_inv, zero_files) = build_full_release_inventory_with_files(
    zero_hash_member="AstralForge",
  )
  assert_true(check_release(zero_hash_inv) is Err(_))
  assert_true(check_release_with_files(zero_hash_inv, zero_files) is Err(_))

  // Negative control 5: missing file bytes rejected by check_release_with_files
  let missing_file_map : Map[String, Bytes] = Map([])
  for pair in blender_files {
    if pair.0 != "CitrineSolarOrb.tri6.bin" {
      missing_file_map[pair.0] = pair.1
    }
  }
  match
    check_release_with_files(
      blender_inv,
      missing_file_map,
      require_full_inventory=false,
    ) {
    Err(errs) => {
      let mut saw_missing = false
      for e in errs {
        if e.contains("missing file bytes") && e.contains("CitrineSolarOrb") {
          saw_missing = true
        }
      }
      assert_true(saw_missing)
    }
    Ok(_) => fail("expected missing file bytes to fail check_release_with_files")
  }

  // Negative control 6: tampered/mismatched file bytes (1-byte flip) rejected with sha256 mismatch
  let tampered_map : Map[String, Bytes] = Map([])
  for pair in blender_files {
    if pair.0 == "CitrineSolarOrb.tri6.bin" {
      let orig = pair.1
      let mutated = FixedArray::make(orig.length(), b'\x00')
      for i in 0..<orig.length() {
        mutated[i] = orig[i]
      }
      mutated[0] = (mutated[0].to_int() ^ 0xFF).to_byte()
      tampered_map[pair.0] = Bytes::from_array(mutated)
    } else {
      tampered_map[pair.0] = pair.1
    }
  }
  match
    check_release_with_files(
      blender_inv,
      tampered_map,
      require_full_inventory=false,
    ) {
    Err(errs) => {
      let mut saw_mismatch = false
      for e in errs {
        if e.contains("sha256 digest mismatch") &&
          e.contains("CitrineSolarOrb") {
          saw_mismatch = true
        }
      }
      assert_true(saw_mismatch)
    }
    Ok(_) => fail("expected tampered file bytes to fail sha256 verification")
  }

  // Acceptance 3 (MEDIUM-5): Petalhare and SilverWolf are distinct under SC3-DA-006
  // and coexist cleanly in a complete inventory without false duplicate collision.
  assert_eq(canonical_release_member_id("petalhare"), "Petalhare")
  assert_eq(canonical_release_member_id("SilverWolf"), "SilverWolf")
  assert_true(
    canonical_release_member_id("petalhare") !=
    canonical_release_member_id("SilverWolf"),
  )
  let (coexist_inv, coexist_files) = build_full_release_inventory_with_files()
  let petal_bytes = ascii_bytes("blender-v3:SC3-DA-006:Petalhare")
  let petal_path = "assets/models/Petalhare/Petalhare.glb"
  coexist_files[petal_path] = petal_bytes
  let petal_entry = json_obj([
    ("card_id", Json::string("SC3-DA-006")),
    ("member_id", Json::string("Petalhare")),
    ("package", Json::string(petal_path)),
    ("digest", Json::string("sha256:" + @world.sha256_hex(petal_bytes))),
    ("provenance", Json::string("original-asset")),
    ("receipts_passed", Json::boolean(true)),
    ("bounds_ok", Json::boolean(true)),
  ])
  match coexist_inv {
    Object(m) =>
      match m.get("entries") {
        Some(Array(arr)) => {
          arr.push(petal_entry)
          assert_eq(check_release_with_files(coexist_inv, coexist_files), Ok(()))
          // Duplicating Petalhare itself MUST still fail as a duplicate shipping entry
          arr.push(petal_entry)
          match check_release_with_files(coexist_inv, coexist_files) {
            Err(errs) => {
              let mut saw_dup_petal = false
              for e in errs {
                if e.contains("duplicate") && e.contains("Petalhare") {
                  saw_dup_petal = true
                }
              }
              assert_true(saw_dup_petal)
            }
            Ok(_) => fail("expected duplicate Petalhare to fail release check")
          }
        }
        _ => fail("expected entries array")
      }
    _ => fail("expected object inventory")
  }

  // Acceptance 4 (HIGH-3): Validate audited 59-pack metadata (exact SHA-256 & byte sizes
  // from blender-v3-assets/full_pack/release-inventory-v3-complete.json) + size-mismatch guard.
  let audited_orbs_files : Map[String, Bytes] = Map([])
  let solar_le = floats_to_le_bytes(moonglow_mesh_raw(1))
  let lunar_le = floats_to_le_bytes(moonglow_mesh_raw(2))
  assert_eq(solar_le.length(), 6912)
  assert_eq(lunar_le.length(), 7488)
  assert_eq(
    @world.sha256_hex(solar_le),
    "78cda415eb12ebae5795418b6519ee11537af07ee0b2d79af572755d3b90657e",
  )
  assert_eq(
    @world.sha256_hex(lunar_le),
    "66dcc88161b371e73c5f100c5841ca40e24365b94cb3d98055b3a2de0e42c22d",
  )
  // Verify wrong declared size_bytes is rejected even when bytes are present
  audited_orbs_files["CitrineSolarOrb.tri6.bin"] = solar_le
  let bad_size_inv = json_obj([
    ("schema", Json::string("selunecraft-release-inventory-v1")),
    ("member_count", Json::number(1.0)),
    (
      "members",
      Json::array([
        json_obj([
          ("card_id", Json::string("SC3-DA-012")),
          ("member_id", Json::string("CitrineSolarOrb")),
          ("triangles", Json::number(96.0)),
          ("triangle_budget", Json::number(96.0)),
          (
            "files",
            Json::array([
              json_obj([
                ("path", Json::string("CitrineSolarOrb.tri6.bin")),
                ("size_bytes", Json::number(6911.0)),
                (
                  "sha256",
                  Json::string(
                    "78cda415eb12ebae5795418b6519ee11537af07ee0b2d79af572755d3b90657e",
                  ),
                ),
              ]),
            ]),
          ),
          (
            "provenance",
            json_obj([
              ("original_asset", Json::boolean(true)),
              ("derived_from_third_party", Json::boolean(false)),
              ("name_check_clean", Json::boolean(true)),
            ]),
          ),
          (
            "receipts",
            json_obj([
              ("finite_and_range_ok", Json::boolean(true)),
              ("glb_reimport_triangles", Json::number(96.0)),
            ]),
          ),
        ]),
      ]),
    ),
  ])
  match
    check_release_with_files(
      bad_size_inv,
      audited_orbs_files,
      require_full_inventory=false,
    ) {
    Err(errs) => {
      let mut saw_size = false
      for e in errs {
        if e.contains("file size mismatch") {
          saw_size = true
        }
      }
      assert_true(saw_size)
    }
    Ok(_) => fail("expected size_bytes mismatch to fail check_release_with_files")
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
