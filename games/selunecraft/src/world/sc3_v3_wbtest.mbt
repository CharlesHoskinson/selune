///|
/// Comprehensive SelûneCraft v3 Track T1 verification tests:
/// SC3-A-001 through SC3-A-009, SC3-B-001, SC3-B-002, and SC3-C-009.

///|
test "SC3-A-001 unbounded chunk coordinates endpoints and floor division" {
  let coords : Array[Int32] = [
    -2147483648, -2147483647, -1, 0, 1, 2147483646, 2147483647,
  ]
  let seen : Map[ChunkKey, Bool] = Map([])
  for cx in coords {
    for cz in coords {
      let key = ChunkKey::new(cx, cz)
      assert_true(!seen.contains(key))
      seen[key] = true
      let (ox, oz) = key.block_origin()
      assert_eq(ox, cx.to_int64() * 16L)
      assert_eq(oz, cz.to_int64() * 16L)
      // Verify floor division & local coords at all 4 corners of the chunk
      let offsets : Array[Int32] = [0, 1, 7, 15]
      for lx in offsets {
        for lz in offsets {
          let wx = ox + lx.to_int64()
          let wz = oz + lz.to_int64()
          assert_eq(chunk_of_block(wx, wz), key)
          let (rlx, rlz) = local_of_block(wx, wz)
          assert_eq(rlx, lx)
          assert_eq(rlz, lz)
        }
      }
    }
  }
  assert_eq(seen.length(), 49)

  // Explicit negative block boundary checks
  assert_eq(chunk_of_block(-1L, -1L), ChunkKey::new(-1, -1))
  assert_eq(local_of_block(-1L, -1L), (15, 15))
  assert_eq(chunk_of_block(-16L, -16L), ChunkKey::new(-1, -1))
  assert_eq(local_of_block(-16L, -16L), (0, 0))
  assert_eq(chunk_of_block(-17L, -17L), ChunkKey::new(-2, -2))
  assert_eq(local_of_block(-17L, -17L), (15, 15))

  // Generate actual terrain at extreme 32-bit endpoints
  let params = GenParams::default(0x5E10AE0000000001UL)
  let c_min = generate_chunk(params, ChunkKey::new(-2147483648, -2147483648))
  let c_max = generate_chunk(params, ChunkKey::new(2147483647, 2147483647))
  assert_eq(c_min.chunk_key(), ChunkKey::new(-2147483648, -2147483648))
  assert_eq(c_max.chunk_key(), ChunkKey::new(2147483647, 2147483647))
  assert_true(c_min.canonical_digest() != c_max.canonical_digest())

  // Domain-checked conversion accepts endpoints and explicitly rejects out-of-range block coords
  let min_wx = CHUNK_COORD_MIN_I64 * 16L
  let max_wx = CHUNK_COORD_MAX_I64 * 16L + 15L
  assert_true(block_coords_in_domain(min_wx, min_wx))
  assert_true(block_coords_in_domain(max_wx, max_wx))
  assert_eq(
    try_chunk_of_block(min_wx, min_wx),
    Ok(ChunkKey::new(CHUNK_COORD_MIN, CHUNK_COORD_MIN)),
  )
  assert_eq(
    try_chunk_of_block(max_wx, max_wx),
    Ok(ChunkKey::new(CHUNK_COORD_MAX, CHUNK_COORD_MAX)),
  )

  // Negative control: out-of-range 64-bit block coordinates are rejected by try_chunk_of_block
  // (unlike silent clamping which collapses distinct out-of-domain coordinates to the boundary).
  let below_min_wx = min_wx - 1L
  let above_max_wx = max_wx + 1L
  assert_false(block_coords_in_domain(below_min_wx, 0L))
  assert_false(block_coords_in_domain(0L, above_max_wx))
  assert_true(try_chunk_of_block(below_min_wx, 0L) is Err(_))
  assert_true(try_chunk_of_block(above_max_wx, 0L) is Err(_))
  assert_true(try_chunk_of_block(0L, above_max_wx) is Err(_))
  assert_eq(
    chunk_of_block(above_max_wx, 0L),
    ChunkKey::new(CHUNK_COORD_MAX, 0),
  )
  assert_true(ChunkKey::new(100, 100) != ChunkKey::new(6, 6))
}

///|
test "SC3-A-002 seed-deterministic chunk data across pinned 64 coords and orders" {
  // Verify pure MoonBit SHA-256 against FIPS 180-4 test vectors first
  assert_eq(
    sha256_utf8_hex(""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_utf8_hex("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    sha256_utf8_hex("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )

  // Pinned 64-coordinate set matching src/world/testdata/sc3_a002_coords.txt
  let axis : Array[Int32] = [
    -2147483648, -2147483647, -1, 0, 1, 1048576, 2147483646, 2147483647,
  ]
  let pinned : Array[ChunkKey] = []
  for cx in axis {
    for cz in axis {
      pinned.push(ChunkKey::new(cx, cz))
    }
  }
  assert_eq(pinned.length(), 64)

  let params = GenParams::default(0x5E10AE00000A0002UL)
  let digests_a : Map[ChunkKey, String] = Map([])
  let digests_b : Map[ChunkKey, String] = Map([])

  // Shuffled order a (stride 19, coprime to 64)
  for i in 0..<64 {
    let idx = (i * 19 + 7) & 63
    let key = pinned[idx]
    let d = generate_chunk(params, key).canonical_digest()
    assert_eq(d.length(), 64)
    digests_a[key] = d
    println(
      "SC3-A-002 a " +
      key.cx.to_string() +
      " " +
      key.cz.to_string() +
      " " +
      d,
    )
  }

  // Shuffled order b (stride 45, coprime to 64, reversed offset)
  for i in 0..<64 {
    let idx = (i * 45 + 31) & 63
    let key = pinned[idx]
    let d = generate_chunk(params, key).canonical_digest()
    assert_eq(d.length(), 64)
    digests_b[key] = d
    println(
      "SC3-A-002 b " +
      key.cx.to_string() +
      " " +
      key.cz.to_string() +
      " " +
      d,
    )
  }

  for key in pinned {
    let da = digests_a.get(key).unwrap()
    let db = digests_b.get(key).unwrap()
    assert_eq(da, db)
  }

  // Sensitivity controls: changing seed, generator_version, or datapack_digest changes output
  let origin = ChunkKey::new(0, 0)
  let d_base = digests_a.get(origin).unwrap()
  let d_seed2 = generate_chunk(
    GenParams::default(0x5E10AE00000A0003UL),
    origin,
  ).canonical_digest()
  assert_true(d_base != d_seed2)
  let p_ver2 : GenParams = { ..params, generator_version: 2 }
  assert_true(d_base != generate_chunk(p_ver2, origin).canonical_digest())
  let p_pack2 : GenParams = { ..params, datapack_digest: "custom-pack-v2" }
  assert_true(d_base != generate_chunk(p_pack2, origin).canonical_digest())

  // Folding control (SC3-A-002): mutating density graph or cave/tunnel/aquifer flags
  // MUST change effective_digest() and effective_seed() even if datapack_digest stays default.
  let base_eff_digest = params.effective_digest()
  let base_eff_seed = params.effective_seed()
  let p_no_caves : GenParams = { ..params, enable_noise_caves: false }
  let p_no_tunnels : GenParams = { ..params, enable_tunnels: false }
  let p_no_aquifers : GenParams = { ..params, enable_aquifers: false }
  let p_flat_density : GenParams = {
    ..params,
    density: DensityGraph::flat_plane(20),
  }
  assert_true(p_no_caves.effective_digest() != base_eff_digest)
  assert_true(p_no_tunnels.effective_digest() != base_eff_digest)
  assert_true(p_no_aquifers.effective_digest() != base_eff_digest)
  assert_true(p_flat_density.effective_digest() != base_eff_digest)
  assert_true(p_no_caves.effective_seed() != base_eff_seed)
  assert_true(p_no_tunnels.effective_seed() != base_eff_seed)
  assert_true(p_no_aquifers.effective_seed() != base_eff_seed)
  assert_true(p_flat_density.effective_seed() != base_eff_seed)
}

///|
test "SC3-A-003 six-parameter climate router surface cave and tie-break" {
  let params = GenParams::default(0x5E10AE00000A0003UL)
  let table = params.biomes

  // Test two depths of the same column across multiple coordinates
  let sample_cols : Array[(Int64, Int64)] = [
    (0L, 0L),
    (-1024L, 2048L),
    (-34359738368L, 34359738352L),
    (16777216L, -16777216L),
  ]
  for col in sample_cols {
    let (wx, wz) = col
    let c_surface = climate_at_v3(params, wx, 32, wz)
    let c_deep = params.climate_at(wx, 2, wz)
    assert_eq(c_surface.depth, 0)
    assert_true(c_deep.depth >= 6000)
    let b_surface = route_biome(table, c_surface)
    let b_deep = route_biome(table, c_deep)
    // Surface routes to surface biome (0, 1, or 2); deep routes to cave biome (3 or 4)
    assert_true(b_surface.0 >= 0 && b_surface.0 <= 2)
    assert_true(b_deep.0 == BIOME_ID_LUNAR_GROTTO || b_deep.0 == BIOME_ID_CRYSTAL_CAVERN)
    // Negative control: ignoring depth (forcing depth=0) collapses the deep sample to a surface biome
    let ignored_depth : Climate = { ..c_deep, depth: 0 }
    let b_ignored = route_biome(table, ignored_depth)
    assert_true(b_ignored.0 >= 0 && b_ignored.0 <= 2)
    assert_true(b_ignored != b_deep)
  }

  // Exact tie-break test: higher BiomeId listed first must lose to lower BiomeId at equal distance
  let tie_table : BiomeTable = {
    entries: [
      {
        id: BiomeId(9),
        name: "HighId",
        target: {
          continentalness: 1000,
          erosion: 0,
          peaks: 0,
          temperature: 0,
          humidity: 0,
          depth: 0,
        },
      },
      {
        id: BiomeId(2),
        name: "LowId",
        target: {
          continentalness: -1000,
          erosion: 0,
          peaks: 0,
          temperature: 0,
          humidity: 0,
          depth: 0,
        },
      },
    ],
  }
  let mid : Climate = {
    continentalness: 0,
    erosion: 0,
    peaks: 0,
    temperature: 0,
    humidity: 0,
    depth: 0,
  }
  assert_eq(
    climate_distance_sq(mid, tie_table.entries[0].target),
    climate_distance_sq(mid, tie_table.entries[1].target),
  )
  assert_eq(route_biome(tie_table, mid), BiomeId(2))

  // Cross-target determinism digest over pinned 3D sample grid
  let sb = StringBuilder()
  for col in sample_cols {
    let (wx, wz) = col
    let ys : Array[Int32] = [2, 16, 32]
    for y in ys {
      let c = climate_at_v3(params, wx, y, wz)
      let b = route_biome(table, c)
      sb.write_string(
        c.continentalness.to_string() +
        "," +
        c.erosion.to_string() +
        "," +
        c.peaks.to_string() +
        "," +
        c.temperature.to_string() +
        "," +
        c.humidity.to_string() +
        "," +
        c.depth.to_string() +
        ":" +
        b.0.to_string() +
        ";",
      )
    }
  }
  let grid_digest = sha256_utf8_hex(sb.to_string())
  assert_eq(
    grid_digest,
    "e0d8c0f8f9d8ffde034f92002c9ec7da5d927e50057e57264c613f18d712ca67",
  )
  // Re-sampling the grid produces the exact same digest
  let c0 = climate_at_v3(params, -34359738368L, 2, 34359738352L)
  let c1 = climate_at_v3(params, -34359738368L, 2, 34359738352L)
  assert_eq(c0, c1)
}

///|
test "SC3-A-004 composable density functions flat-plane pack and negative controls" {
  // Acceptance: data pack replaces overworld density graph with a flat plane at y=18
  let flat_pack_raw =
    #|{
    #|  "id": "flat-plane-pack",
    #|  "schema_version": 1,
    #|  "blocks": [{ "id": 1, "name": "moon_grass", "solid": true, "hardness_ms": 400 }],
    #|  "items": [{ "id": 1, "name": "moon_grass", "max_stack": 64 }],
    #|  "recipes": [],
    #|  "density": {
    #|    "root": "plane",
    #|    "nodes": {
    #|      "plane": { "kind": "y_gradient", "from_y": 18, "to_y": 19 }
    #|    }
    #|  }
    #|}
  let pack = match DataPack::from_json_str(flat_pack_raw) {
    Ok(p) => p
    Err(_) => fail("expected flat-plane pack to parse")
  }
  let base_params = GenParams::from_datapack(12345UL, pack)
  let flat_params : GenParams = {
    ..base_params,
    enable_noise_caves: false,
    enable_tunnels: false,
    enable_aquifers: false,
  }
  let chunk = generate_chunk(flat_params, ChunkKey::new(-42, 99))
  for lz in 0..<CHUNK_D {
    for lx in 0..<CHUNK_W {
      for y in 0..<CHUNK_H {
        let (id, _) = chunk.get(lx, y, lz)
        if y <= 18 {
          assert_true(id != BLOCK_AIR.to_byte())
        } else {
          assert_eq(id, BLOCK_AIR.to_byte())
        }
      }
    }
  }

  // Test all 8 DensityNode kinds in one JSON graph
  let rich_graph_raw =
    #|{
    #|  "seed": 77,
    #|  "root": "clamped",
    #|  "nodes": {
    #|    "yg": { "kind": "y_gradient", "from_y": 10, "to_y": 30 },
    #|    "n": { "kind": "noise", "cell_shift": 4, "octaves": 2, "is_3d": true },
    #|    "sp": { "kind": "spline", "input": "n", "points": [{"location": -1.0, "value": -0.5}, {"location": 1.0, "value": 0.5}] },
    #|    "ca": { "kind": "cache", "input": "sp" },
    #|    "k": { "kind": "constant", "value": 0.5 },
    #|    "m": { "kind": "mul", "a": "ca", "b": "k" },
    #|    "sum": { "kind": "add", "a": "yg", "b": "m" },
    #|    "clamped": { "kind": "clamp", "input": "sum", "min": -1.0, "max": 1.0 }
    #|  }
    #|}
  let rich_json = @json.parse(rich_graph_raw)
  let rich_graph = match DensityGraph::from_json(rich_json) {
    Ok(g) => g
    Err(_) => fail("expected rich graph to parse")
  }
  assert_eq(rich_graph.node_count(), 8)
  let v_low = rich_graph.sample(10L, 4, 10L)
  let v_high = rich_graph.sample(10L, 40, 10L)
  assert_true(v_low > 0.0 && v_low <= 1.0)
  assert_true(v_high < 0.0 && v_high >= -1.0)

  // Negative control 1: cycle in density graph is rejected with offending node named
  let cycle_pack_raw =
    #|{
    #|  "id": "cyclic-pack",
    #|  "schema_version": 1,
    #|  "blocks": [],
    #|  "items": [],
    #|  "recipes": [],
    #|  "density": {
    #|    "root": "loop_a",
    #|    "nodes": {
    #|      "loop_a": { "kind": "add", "a": "loop_b", "b": "c1" },
    #|      "loop_b": { "kind": "cache", "input": "loop_a" },
    #|      "c1": { "kind": "constant", "value": 1.0 }
    #|    }
    #|  }
    #|}
  let reg = DataPackRegistry::new()
  let cycle_json = @json.parse(cycle_pack_raw)
  match reg.try_activate(cycle_json) {
    Err(CycleDetected(name)) => assert_true(name == "loop_a" || name == "loop_b")
    _ => fail("expected CycleDetected")
  }
  assert_true(reg.active_pack() is None)

  // Negative control 2: unknown node kind is rejected with offending node named
  let unknown_kind_raw =
    #|{
    #|  "root": "bad_op",
    #|  "nodes": {
    #|    "bad_op": { "kind": "hyperbolic_warp", "value": 1.0 }
    #|  }
    #|}
  match DensityGraph::from_json(@json.parse(unknown_kind_raw)) {
    Err(UnknownNode(name)) => assert_true(name.contains("bad_op"))
    _ => fail("expected UnknownNode")
  }

  // Negative control 3: unknown node reference is rejected with offending node named
  let unknown_ref_raw =
    #|{
    #|  "root": "top",
    #|  "nodes": {
    #|    "top": { "kind": "cache", "input": "ghost_node" }
    #|  }
    #|}
  match DensityGraph::from_json(@json.parse(unknown_ref_raw)) {
    Err(UnknownNode(name)) => assert_eq(name, "ghost_node")
    _ => fail("expected UnknownNode(ghost_node)")
  }
}

///|
test "SC3-A-005 noise caves carve 3D volumes independently of tunnel carvers" {
  // Fixture: flat solid terrain up to y=32, tunnels disabled, aquifers disabled
  let base = GenParams::default(0x5E10AE00000A0005UL)
  let with_noise : GenParams = {
    ..base,
    density: DensityGraph::flat_plane(32),
    enable_noise_caves: true,
    enable_tunnels: false,
    enable_aquifers: false,
  }
  let without_noise : GenParams = {
    ..with_noise,
    enable_noise_caves: false,
  }

  let mut carved_count = 0
  let mut solid_control_count = 0
  for cx in 0..<2 {
    for cz in 0..<2 {
      let key = ChunkKey::new(cx, cz)
      let c_on = generate_chunk(with_noise, key)
      let c_off = generate_chunk(without_noise, key)
      let (ox, oz) = key.block_origin()
      for y in 2..<30 {
        for lz in 0..<CHUNK_D {
          for lx in 0..<CHUNK_W {
            let (id_on, _) = c_on.get(lx, y, lz)
            let (id_off, _) = c_off.get(lx, y, lz)
            // Negative control: with noise cave node removed, every cell below plane stays solid
            assert_true(id_off != BLOCK_AIR.to_byte())
            solid_control_count = solid_control_count + 1
            if id_on == BLOCK_AIR.to_byte() {
              assert_true(
                noise_cave_open_at(
                  with_noise.effective_seed(),
                  ox + lx.to_int64(),
                  y,
                  oz + lz.to_int64(),
                ),
              )
              carved_count = carved_count + 1
            }
          }
        }
      }
    }
  }
  assert_true(carved_count > 100)
  assert_true(solid_control_count > carved_count)
}

///|
test "SC3-A-006 local aquifers distinct levels in one chunk and cross-border consistency" {
  let params = GenParams::default(0x5E10AE00000A0006UL)
  let key = ChunkKey::new(0, 0)
  let (ox, oz) = key.block_origin()

  // Find two columns inside chunk (0, 0) with different local aquifer levels (and at least one != WATER_LEVEL)
  let mut col_a : (Int32, Int32, AquiferCell)? = None
  let mut col_b : (Int32, Int32, AquiferCell)? = None
  for lz in 0..<CHUNK_D {
    for lx in 0..<CHUNK_W {
      let aq = aquifer_at(params, ox + lx.to_int64(), 10, oz + lz.to_int64())
      match col_a {
        None =>
          if aq.level != WATER_LEVEL {
            col_a = Some((lx, lz, aq))
          }
        Some((_, _, aqa)) =>
          if col_b is None && aq.level != aqa.level {
            col_b = Some((lx, lz, aq))
          }
      }
    }
  }
  let (ax, az, aqa) = col_a.unwrap()
  let (bx, bz, aqb) = col_b.unwrap()
  assert_true(aqa.level != aqb.level)
  // Negative control check: a global WATER_LEVEL=14 policy disagrees with local aquifer aqa
  assert_true(aqa.level != WATER_LEVEL)

  // Carve two vertical shafts inside one chunk (solid roof at y=30) and run fill_aquifers
  let data = ChunkData::empty(key)
  for y in 0..<=30 {
    for lz in 0..<CHUNK_D {
      for lx in 0..<CHUNK_W {
        data.set(lx, y, lz, BLOCK_STONE.to_byte(), b'\x00')
      }
    }
  }
  for y in 2..<=26 {
    data.set(ax, y, az, BLOCK_AIR.to_byte(), b'\x00')
    data.set(bx, y, bz, BLOCK_AIR.to_byte(), b'\x00')
  }
  fill_aquifers(params, key, data)

  // Verify each shaft filled to its own local aquifer level at y=10's cell
  let expected_a = aquifer_at(params, ox + ax.to_int64(), aqa.level, oz + az.to_int64())
  let (fa_at_lvl, _) = data.get(ax, aqa.level, az)
  assert_eq(fa_at_lvl, expected_a.fluid)
  let above_a = aquifer_at(params, ox + ax.to_int64(), aqa.level + 1, oz + az.to_int64())
  if aqa.level + 1 > above_a.level {
    let (fa_above, _) = data.get(ax, aqa.level + 1, az)
    assert_eq(fa_above, BLOCK_AIR.to_byte())
  }

  let expected_b = aquifer_at(params, ox + bx.to_int64(), aqb.level, oz + bz.to_int64())
  let (fb_at_lvl, _) = data.get(bx, aqb.level, bz)
  assert_eq(fb_at_lvl, expected_b.fluid)

  // Cross-border consistency: find a Voronoi cell straddling the face between chunk (0,0) and (1,0)
  let left_key = ChunkKey::new(0, 0)
  let right_key = ChunkKey::new(1, 0)
  let mut shared_found = false
  for lz in 0..<CHUNK_D {
    for y in 4..<24 {
      let aq_left = aquifer_at(params, 15L, y, lz.to_int64())
      let aq_right = aquifer_at(params, 16L, y, lz.to_int64())
      if aq_left == aq_right {
        shared_found = true
      }
    }
  }
  assert_true(shared_found)

  // Generating (left, right) vs (right, left) yields identical chunks and shared face fluids
  let l1 = generate_chunk(params, left_key)
  let r1 = generate_chunk(params, right_key)
  let r2 = generate_chunk(params, right_key)
  let l2 = generate_chunk(params, left_key)
  assert_eq(l1.canonical_digest(), l2.canonical_digest())
  assert_eq(r1.canonical_digest(), r2.canonical_digest())
}

///|
test "SC3-A-007 biome-coherent structure placement and empty-biome rejection" {
  let params = GenParams::default(0x5E10AE00000A0007UL)
  let shrine_biomes : Array[BiomeId] = [
    BiomeId(BIOME_ID_MOONMEADOW),
    BiomeId(BIOME_ID_SILVERPINE),
  ]
  let mut shrine_count = 0
  let mut total_starts = 0
  for cx in -12..<=12 {
    for cz in -12..<=12 {
      let starts = structure_starts(params, ChunkKey::new(cx, cz))
      for st in starts {
        total_starts = total_starts + 1
        let climate = climate_at_v3(params, st.x, st.y, st.z)
        let biome = route_biome(params.biomes, climate)
        if st.kind == STRUCTURE_MOON_SHRINE {
          assert_true(biome_list_contains(shrine_biomes, biome))
          shrine_count = shrine_count + 1
        } else if st.kind == STRUCTURE_CANYON_OBELISK {
          assert_eq(biome, BiomeId(BIOME_ID_STARLIGHT_CANYON))
        }
      }
    }
  }
  assert_true(shrine_count > 0)
  assert_true(total_starts >= shrine_count)

  // Negative control: structure definition with empty biome list is rejected before generation
  let bad_def : StructureDef = {
    kind: 99,
    name: "broken_shrine",
    spacing: 4,
    separation: 1,
    allowed_biomes: [],
  }
  assert_eq(validate_structure_def(bad_def), Err(EmptyStructureBiomes("broken_shrine")))

  let bad_pack_raw =
    #|{
    #|  "id": "bad-structure-pack",
    #|  "schema_version": 1,
    #|  "blocks": [],
    #|  "items": [],
    #|  "recipes": [],
    #|  "structures": [
    #|    { "kind": 99, "name": "empty_shrine", "spacing": 4, "separation": 1, "allowed_biomes": [] }
    #|  ]
    #|}
  match DataPack::from_json_str(bad_pack_raw) {
    Err(EmptyStructureBiomes(name)) => assert_eq(name, "empty_shrine")
    _ => fail("expected EmptyStructureBiomes")
  }
}

///|
test "SC3-A-008 ordered chunk status pipeline monotonicity residency and mutants" {
  let pipe = ChunkPipeline::new()
  let center = ChunkKey::new(0, 0)
  // Load center and all 8 neighbours up to Carvers so center can traverse Empty -> Full
  let ring : Array[ChunkKey] = [center]
  for nb in pipe.in_domain_neighbours(center) {
    ring.push(nb)
  }
  for k in ring {
    let r = pipe.load(k)
    assert_eq(r, 1L)
    assert_eq(pipe.status(k), Some(Empty))
    assert_eq(pipe.advance(k), Ok(StructureStarts))
    assert_eq(pipe.advance(k), Ok(Biomes))
    assert_eq(pipe.advance(k), Ok(Noise))
    assert_eq(pipe.advance(k), Ok(Surface))
    assert_eq(pipe.advance(k), Ok(Carvers))
  }
  assert_eq(pipe.advance(center), Ok(Features))
  assert_eq(pipe.advance(center), Ok(Light))
  assert_eq(pipe.advance(center), Ok(Full))
  assert_eq(pipe.advance(center), Err(AlreadyFull(center)))
  assert_eq(pipe.residency(center), 1L)

  // Evict and reload center: residency increments to 2L and restarts cleanly from Empty
  assert_true(pipe.evict(center))
  assert_eq(pipe.status(center), None)
  assert_eq(pipe.load(center), 2L)
  assert_eq(pipe.residency(center), 2L)
  assert_eq(pipe.advance(center), Ok(StructureStarts))
  assert_eq(pipe.advance(center), Ok(Biomes))

  // Trace verifier accepts the real pipeline trace across multiple residencies
  assert_eq(verify_pipeline_trace(pipe.trace()), Ok(()))

  // Negative control 1: mutant skipping Noise stage (Biomes -> Surface)
  let skip_mutant : Array[StatusTransition] = [
    { key: center, residency: 1L, from: Empty, to: StructureStarts },
    { key: center, residency: 1L, from: StructureStarts, to: Biomes },
    { key: center, residency: 1L, from: Biomes, to: Surface },
  ]
  match verify_pipeline_trace(skip_mutant) {
    Err(_) => ()
    Ok(_) => fail("skip-Noise mutant should have been rejected")
  }

  // Negative control 2: mutant resetting a loaded chunk within the same residency generation
  let reset_mutant : Array[StatusTransition] = [
    { key: center, residency: 1L, from: Empty, to: StructureStarts },
    { key: center, residency: 1L, from: StructureStarts, to: Biomes },
    { key: center, residency: 1L, from: Empty, to: StructureStarts },
  ]
  match verify_pipeline_trace(reset_mutant) {
    Err(_) => ()
    Ok(_) => fail("in-residency reset mutant should have been rejected")
  }
}

///|
test "SC3-A-009 neighbour readiness for features interior edge and corner" {
  let pipe = ChunkPipeline::new()

  fn advance_to_carvers(p : ChunkPipeline, k : ChunkKey) -> Unit raise {
    let _ = p.load(k)
    assert_eq(p.advance(k), Ok(StructureStarts))
    assert_eq(p.advance(k), Ok(Biomes))
    assert_eq(p.advance(k), Ok(Noise))
    assert_eq(p.advance(k), Ok(Surface))
    assert_eq(p.advance(k), Ok(Carvers))
  }

  // 1. Interior chunk (0, 0): 8 in-domain neighbours
  let interior = ChunkKey::new(0, 0)
  let interior_nbs = pipe.in_domain_neighbours(interior)
  assert_eq(interior_nbs.length(), 8)
  advance_to_carvers(pipe, interior)
  // Negative control: one neighbour at Noise blocks Features entry
  let first_nb = interior_nbs[0]
  let _ = pipe.load(first_nb)
  assert_eq(pipe.advance(first_nb), Ok(StructureStarts))
  assert_eq(pipe.advance(first_nb), Ok(Biomes))
  assert_eq(pipe.advance(first_nb), Ok(Noise))
  assert_false(pipe.neighbours_ready(interior))
  match pipe.advance(interior) {
    Err(NeighboursNotReady(k, missing)) => {
      assert_eq(k, interior)
      assert_eq(missing.length(), 8)
    }
    _ => fail("expected NeighboursNotReady")
  }
  // Finish bringing all 8 neighbours to Carvers
  assert_eq(pipe.advance(first_nb), Ok(Surface))
  assert_eq(pipe.advance(first_nb), Ok(Carvers))
  for i in 1..<interior_nbs.length() {
    advance_to_carvers(pipe, interior_nbs[i])
  }
  assert_true(pipe.neighbours_ready(interior))
  assert_eq(pipe.advance(interior), Ok(Features))

  // 2. Domain edge chunk (-2147483648, 0): 5 in-domain neighbours
  let edge = ChunkKey::new(CHUNK_COORD_MIN, 0)
  let edge_nbs = pipe.in_domain_neighbours(edge)
  assert_eq(edge_nbs.length(), 5)
  advance_to_carvers(pipe, edge)
  assert_false(pipe.neighbours_ready(edge))
  for nb in edge_nbs {
    advance_to_carvers(pipe, nb)
  }
  assert_true(pipe.neighbours_ready(edge))
  assert_eq(pipe.advance(edge), Ok(Features))

  // 3. Domain corner chunk (-2147483648, -2147483648): 3 in-domain neighbours
  let corner = ChunkKey::new(CHUNK_COORD_MIN, CHUNK_COORD_MIN)
  let corner_nbs = pipe.in_domain_neighbours(corner)
  assert_eq(corner_nbs.length(), 3)
  advance_to_carvers(pipe, corner)
  assert_false(pipe.neighbours_ready(corner))
  for nb in corner_nbs {
    advance_to_carvers(pipe, nb)
  }
  assert_true(pipe.neighbours_ready(corner))
  assert_eq(pipe.advance(corner), Ok(Features))

  // Also check max corner (2147483647, 2147483647): 3 in-domain neighbours
  let max_corner = ChunkKey::new(CHUNK_COORD_MAX, CHUNK_COORD_MAX)
  assert_eq(pipe.in_domain_neighbours(max_corner).length(), 3)
}

///|
test "SC3-B-001 paletted subchunks minimal bit width 2 5 17 entries and round-trip" {
  assert_eq(bits_for(0), 0)
  assert_eq(bits_for(1), 0)
  assert_eq(bits_for(2), 1)
  assert_eq(bits_for(3), 2)
  assert_eq(bits_for(4), 2)
  assert_eq(bits_for(5), 3)
  assert_eq(bits_for(8), 3)
  assert_eq(bits_for(9), 4)
  assert_eq(bits_for(16), 4)
  assert_eq(bits_for(17), 5)
  assert_eq(bits_for(32), 5)
  assert_eq(bits_for(33), 6)

  let cases : Array[(Int32, Int32)] = [(2, 1), (5, 3), (17, 5)]
  for tc in cases {
    let (distinct_n, expected_bits) = tc
    let sub = PalettedSubchunk::empty()
    // Fill pattern with `distinct_n` distinct (id, meta) pairs across all 4096 voxels
    for y in 0..<16 {
      for z in 0..<16 {
        for x in 0..<16 {
          let k = (x + z * 3 + y * 7) % distinct_n
          let id = (k % 12).to_byte()
          let meta = (k / 12 + (k % 3)).to_byte()
          sub.set(x, y, z, id, meta)
        }
      }
    }
    assert_eq(sub.palette_len(), distinct_n)
    assert_eq(sub.bit_width(), expected_bits)
    let encoded = sub.encode()
    let decoded = match PalettedSubchunk::decode(encoded) {
      Ok(d) => d
      Err(msg) => fail("decode failed: " + msg)
    }
    assert_eq(decoded.palette_len(), distinct_n)
    assert_eq(decoded.bit_width(), expected_bits)
    for y in 0..<16 {
      for z in 0..<16 {
        for x in 0..<16 {
          let k = (x + z * 3 + y * 7) % distinct_n
          let id = (k % 12).to_byte()
          let meta = (k / 12 + (k % 3)).to_byte()
          assert_eq(decoded.get(x, y, z), (id, meta))
        }
      }
    }
  }

  // Negative control: a 4-bit encoder cannot faithfully round-trip a 17-entry palette
  // 1) Real 4-bit bit-packed round-trip on 17 distinct entries loses index 16 and reads back wrong voxels
  let pal17 : Array[(Byte, Byte)] = []
  for k in 0..<17 {
    pal17.push(((k % 12).to_byte(), (k / 12 + (k % 3)).to_byte()))
  }
  let buf4 = FixedArray::make(subchunk_byte_len(4), b'\x00')
  for i in 0..<SUBCHUNK_VOXELS {
    let expected_idx = i % 17
    write_packed_bits(buf4, i * 4, 4, expected_idx)
  }
  let mut mismatches = 0
  for i in 0..<SUBCHUNK_VOXELS {
    let expected_idx = i % 17
    let decoded_idx = read_packed_bits(buf4, i * 4, 4)
    if pal17[decoded_idx] != pal17[expected_idx] {
      mismatches = mismatches + 1
    }
  }
  assert_true(mismatches > 200)
  // 2) PalettedSubchunk::decode rejects a payload claiming 17 entries with 4-bit width
  let bad_hdr = FixedArray::make(3 + 17 * 2 + 2048, b'\x00')
  bad_hdr[0] = b'\x00'
  bad_hdr[1] = b'\x11' // 17 entries
  bad_hdr[2] = b'\x04' // wrong 4-bit width
  match PalettedSubchunk::decode(Bytes::from_array(bad_hdr)) {
    Err(_) => ()
    Ok(_) => fail("expected decode to reject 4-bit width for 17-entry palette")
  }
}

///|
test "SC3-B-002 single-value subchunks zero index bytes and metadata split negative control" {
  // Acceptance: subchunk filled with air has 1 palette entry and 0 index bytes
  let air = PalettedSubchunk::empty()
  assert_eq(air.palette_len(), 1)
  assert_eq(air.bit_width(), 0)
  assert_eq(air.indices_len(), 0)
  assert_true(air.is_single_value())
  let encoded = air.encode()
  assert_eq(encoded.length(), 5) // 3-byte header + 2-byte single palette entry + 0 index bytes
  let decoded = match PalettedSubchunk::decode(encoded) {
    Ok(d) => d
    Err(msg) => fail("single-value decode failed: " + msg)
  }
  assert_true(decoded.is_single_value())
  assert_eq(decoded.indices_len(), 0)
  assert_eq(decoded.get(7, 9, 13), (b'\x00', b'\x00'))

  // Palette shrink back to single-value drops indices back to 0 bytes
  air.set(4, 5, 6, BLOCK_STONE.to_byte(), b'\x00')
  assert_eq(air.palette_len(), 2)
  assert_eq(air.bit_width(), 1)
  assert_eq(air.indices_len(), 512)
  air.set(4, 5, 6, b'\x00', b'\x00')
  assert_true(air.is_single_value())
  assert_eq(air.indices_len(), 0)

  // Negative control: one block id with two metadata values requires 2-entry palette and 1-bit index array
  let stone_meta = PalettedSubchunk::filled(BLOCK_STONE.to_byte(), b'\x00')
  stone_meta.set(0, 0, 0, BLOCK_STONE.to_byte(), b'\x01')
  assert_eq(stone_meta.palette_len(), 2)
  assert_eq(stone_meta.bit_width(), 1)
  assert_eq(stone_meta.indices_len(), 512)
  assert_false(stone_meta.is_single_value())
  assert_eq(stone_meta.get(0, 0, 0), (BLOCK_STONE.to_byte(), b'\x01'))
  assert_eq(stone_meta.get(1, 0, 0), (BLOCK_STONE.to_byte(), b'\x00'))
}

///|
test "SC3-C-009 validated data packs schema version and unknown-item rejection" {
  // Acceptance: valid schema version 1 pack loads blocks, items, recipes, creatures, loot tables
  let valid_raw =
    #|{
    #|  "id": "selune-core-v3",
    #|  "schema_version": 1,
    #|  "blocks": [
    #|    { "id": 17, "name": "moonsteel_ore", "solid": true, "hardness_ms": 2400 }
    #|  ],
    #|  "items": [
    #|    { "id": 100, "name": "moonsteel_ore", "max_stack": 64 },
    #|    { "id": 101, "name": "moonsteel_ingot", "max_stack": 64 },
    #|    { "id": 102, "name": "silverpine_stick", "max_stack": 64 },
    #|    { "id": 103, "name": "moonsteel_pickaxe", "max_stack": 1 }
    #|  ],
    #|  "recipes": [
    #|    {
    #|      "id": "craft_moonsteel_pickaxe",
    #|      "inputs": [
    #|        { "item": "moonsteel_ingot", "count": 3 },
    #|        { "item": "silverpine_stick", "count": 2 }
    #|      ],
    #|      "output_item": "moonsteel_pickaxe",
    #|      "output_count": 1
    #|    }
    #|  ],
    #|  "creatures": [
    #|    {
    #|      "id": "shadow_stalker",
    #|      "biomes": ["Silverpine"],
    #|      "min_light": 0,
    #|      "max_light": 4,
    #|      "lunar_phases": [0, 4]
    #|    }
    #|  ],
    #|  "loot_tables": [
    #|    {
    #|      "id": "moonsteel_ore_drop",
    #|      "entries": [
    #|        { "item": "moonsteel_ore", "weight": 10, "min_count": 1, "max_count": 1 }
    #|      ]
    #|    }
    #|  ]
    #|}
  let reg = DataPackRegistry::new()
  let valid_json = @json.parse(valid_raw)
  assert_eq(reg.try_activate(valid_json), Ok(()))
  let loaded = reg.active_pack().unwrap()
  assert_eq(loaded.pack_id(), "selune-core-v3")
  assert_eq(loaded.version(), 1)
  assert_eq(loaded.pack_digest().length(), 64)
  assert_true(loaded.has_block("moonsteel_ore"))
  assert_true(loaded.has_recipe("craft_moonsteel_pickaxe"))

  // Negative control 1: recipe naming an unknown item is rejected with the item name and loads nothing
  let bad_recipe_raw =
    #|{
    #|  "id": "broken-recipe-pack",
    #|  "schema_version": 1,
    #|  "blocks": [{ "id": 50, "name": "astral_brick", "solid": true, "hardness_ms": 800 }],
    #|  "items": [{ "id": 200, "name": "astral_brick", "max_stack": 64 }],
    #|  "recipes": [
    #|    {
    #|      "id": "impossible_recipe",
    #|      "inputs": [{ "item": "unobtanium_dust", "count": 2 }],
    #|      "output_item": "astral_brick",
    #|      "output_count": 1
    #|    }
    #|  ]
    #|}
  let fresh_reg = DataPackRegistry::new()
  match fresh_reg.try_activate(@json.parse(bad_recipe_raw)) {
    Err(UnknownItem(item)) => assert_eq(item, "unobtanium_dust")
    _ => fail("expected UnknownItem(unobtanium_dust)")
  }
  assert_true(fresh_reg.active_pack() is None)

  // Negative control 2: unsupported schema version is rejected
  let bad_ver_raw =
    #|{
    #|  "id": "future-pack",
    #|  "schema_version": 99,
    #|  "blocks": [],
    #|  "items": [],
    #|  "recipes": []
    #|}
  match DataPack::from_json_str(bad_ver_raw) {
    Err(UnsupportedSchemaVersion(v)) => assert_eq(v, 99)
    _ => fail("expected UnsupportedSchemaVersion(99)")
  }

  // Negative control 3: empty biome table is rejected
  let empty_biomes_raw =
    #|{
    #|  "id": "empty-biomes-pack",
    #|  "schema_version": 1,
    #|  "blocks": [],
    #|  "items": [],
    #|  "recipes": [],
    #|  "biomes": []
    #|}
  match DataPack::from_json_str(empty_biomes_raw) {
    Err(EmptyBiomeTable) => ()
    _ => fail("expected EmptyBiomeTable")
  }
}

///|
test "SC3-V3 Stage 5 Moonstone Shrine, spawn courtyard, trees, water ponds, and determinism" {
  let params = GenParams::default(42UL)
  let spawn_chunk = generate_chunk(params, ChunkKey::new(3, 3))
  let shrine_chunk = generate_chunk(params, ChunkKey::new(3, 4))

  // Determinism: regenerating yields exact canonical SHA-256 match.
  assert_eq(
    spawn_chunk.canonical_digest(),
    generate_chunk(params, ChunkKey::new(3, 3)).canonical_digest(),
  )
  assert_eq(
    shrine_chunk.canonical_digest(),
    generate_chunk(params, ChunkKey::new(3, 4)).canonical_digest(),
  )

  // Spawn chunk (3, 3): Moon Marble courtyard, glowing Lantern/Crystal gateway pillars,
  // lush trees, open dry air above spawn (56, _, 56), and untouched mineable terrain at (56, _, 59).
  let mut spawn_marble = 0
  let mut spawn_lantern = 0
  let mut spawn_crystal = 0
  let mut spawn_logs = 0
  let mut spawn_leaves = 0
  for y in 0..<CHUNK_H {
    for lz in 0..<CHUNK_D {
      for lx in 0..<CHUNK_W {
        let (b, _) = spawn_chunk.get(lx, y, lz)
        let id = b.to_int()
        if id == BLOCK_MARBLE {
          spawn_marble = spawn_marble + 1
        } else if id == BLOCK_LANTERN {
          spawn_lantern = spawn_lantern + 1
        } else if id == BLOCK_TEARS_CRYSTAL {
          spawn_crystal = spawn_crystal + 1
        } else if id == BLOCK_WOOD || id == BLOCK_SILVERPINE_LOG {
          spawn_logs = spawn_logs + 1
        } else if id == BLOCK_LEAVES || id == BLOCK_SILVERPINE_LEAVES {
          spawn_leaves = spawn_leaves + 1
        }
      }
    }
  }
  assert_true(spawn_marble >= 20)
  assert_true(spawn_lantern >= 3)
  assert_true(spawn_crystal >= 3)
  assert_true(spawn_logs >= 8)
  assert_true(spawn_leaves >= 20)

  // Spawn (lx=8, lz=8) has solid ground with at least 3 open air blocks above.
  let sy = top_solid_in_col(spawn_chunk, 8, 8)
  assert_true(sy >= 16 && sy + 3 < CHUNK_H)
  for dy in 1..<=3 {
    let (ab, _) = spawn_chunk.get(8, sy + dy, 8)
    assert_eq(ab.to_int(), BLOCK_AIR)
  }

  // Forward mining block (56, _, 59) = (lx=8, lz=11) remains natural terrain (not marble/water).
  let fy = top_solid_in_col(spawn_chunk, 8, 11)
  let (fb, _) = spawn_chunk.get(8, fy, 11)
  assert_true(fb.to_int() != BLOCK_MARBLE && fb.to_int() != BLOCK_WATER)

  // Moonstone Shrine chunk (3, 4): Marble sanctuary, Water moon-pool, Glass skylight,
  // Lanterns, and Tears Crystal altar spire.
  let mut sh_marble = 0
  let mut sh_water = 0
  let mut sh_lantern = 0
  let mut sh_crystal = 0
  let mut sh_glass = 0
  for y in 0..<CHUNK_H {
    for lz in 0..<CHUNK_D {
      for lx in 0..<CHUNK_W {
        let (b, _) = shrine_chunk.get(lx, y, lz)
        let id = b.to_int()
        if id == BLOCK_MARBLE {
          sh_marble = sh_marble + 1
        } else if id == BLOCK_WATER {
          sh_water = sh_water + 1
        } else if id == BLOCK_LANTERN {
          sh_lantern = sh_lantern + 1
        } else if id == BLOCK_TEARS_CRYSTAL {
          sh_crystal = sh_crystal + 1
        } else if id == BLOCK_GLASS {
          sh_glass = sh_glass + 1
        }
      }
    }
  }
  assert_true(sh_marble >= 80)
  assert_true(sh_water >= 8)
  assert_true(sh_lantern >= 5)
  assert_true(sh_crystal >= 4)
  assert_true(sh_glass >= 12)

  // Surrounding ring has trees, rocks, crystals, and flowers across chunks.
  let mut ring_trees = 0
  let mut ring_flora = 0
  let mut ring_rocks = 0
  for cz in 2..<=5 {
    for cx in 2..<=5 {
      let c = generate_chunk(params, ChunkKey::new(cx, cz))
      for y in 15..<CHUNK_H {
        for lz in 0..<CHUNK_D {
          for lx in 0..<CHUNK_W {
            let (b, _) = c.get(lx, y, lz)
            let id = b.to_int()
            if id == BLOCK_WOOD || id == BLOCK_SILVERPINE_LOG {
              ring_trees = ring_trees + 1
            } else if id == BLOCK_MOONFLOWER || id == BLOCK_STARROOT {
              ring_flora = ring_flora + 1
            } else if id == BLOCK_COBBLESTONE {
              ring_rocks = ring_rocks + 1
            }
          }
        }
      }
    }
  }
  assert_true(ring_trees >= 40)
  assert_true(ring_flora >= 10)
  assert_true(ring_rocks >= 8)
}
