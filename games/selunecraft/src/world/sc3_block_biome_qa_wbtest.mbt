///|
/// Exhaustive structural QA for all 31 non-air blocks (`1..31`) and all 5 v3 biomes (`0..4`)
/// in seed `42` (`SC3-QA-BLOCKS`, `SC3-QA-BIOMES`).

///|
fn is_in_list(val : Int32, list : Array[Int32]) -> Bool {
  for item in list {
    if item == val {
      return true
    }
  }
  false
}

///|
test "SC3-QA-BLOCKS exhaustive 31 non-air blocks (1..31) names, pass classification, and properties" {
  // Air (0) sanity
  assert_eq(block_name(BLOCK_AIR), "Air")
  assert_false(block_is_solid(BLOCK_AIR))
  assert_false(block_is_opaque(BLOCK_AIR))
  assert_false(block_is_cutout(BLOCK_AIR))
  assert_false(block_is_cross_quad(BLOCK_AIR))
  assert_false(block_is_breakable(BLOCK_AIR))
  assert_eq(MAX_BLOCK_ID, 31)
  assert_eq(BLOCK_COUNT, 32)

  // Exact pass partition across all 31 non-air blocks:
  // - Cross-Quad cutout: {21, 29, 30}
  // - Non-cross cutout:  {7, 22, 25} (25 = Silverpine Leaves; 27 = Starlight Sand is OPAQUE!)
  // - Translucent:       {5, 9}
  // - Opaque:            all remaining 23 blocks
  let cross_quad_ids : Array[Int32] = [
    BLOCK_TORCH,
    BLOCK_MOONFLOWER,
    BLOCK_STARROOT,
  ]
  let cutout_only_ids : Array[Int32] = [
    BLOCK_LEAVES,
    BLOCK_DOOR,
    BLOCK_SILVERPINE_LEAVES,
  ]
  let translucent_ids : Array[Int32] = [BLOCK_WATER, BLOCK_GLASS]
  let emissive_ids : Array[Int32] = [
    BLOCK_LANTERN,
    BLOCK_TEARS_CRYSTAL,
    BLOCK_TORCH,
    BLOCK_GLOW_CACTUS,
  ]

  // Pin exact numeric IDs to guard against 25 vs 27 mix-ups
  assert_eq(BLOCK_TORCH, 21)
  assert_eq(BLOCK_MOONFLOWER, 29)
  assert_eq(BLOCK_STARROOT, 30)
  assert_eq(BLOCK_LEAVES, 7)
  assert_eq(BLOCK_DOOR, 22)
  assert_eq(BLOCK_SILVERPINE_LEAVES, 25)
  assert_eq(BLOCK_STARLIGHT_SAND, 27)
  assert_eq(BLOCK_WATER, 5)
  assert_eq(BLOCK_GLASS, 9)

  let mut cross_count = 0
  let mut cutout_only_count = 0
  let mut translucent_count = 0
  let mut opaque_count = 0
  let seen_names : Map[String, Bool] = Map([])

  for bid in 1..<=MAX_BLOCK_ID {
    let name = block_name(bid)
    assert_true(name.length() > 0)
    assert_true(name != "Unknown")
    assert_true(name != "Air")
    assert_false(seen_names.contains(name))
    seen_names.set(name, true)

    let is_cq = is_in_list(bid, cross_quad_ids)
    let is_co = is_in_list(bid, cutout_only_ids)
    let is_tr = is_in_list(bid, translucent_ids)

    if is_cq {
      cross_count = cross_count + 1
      assert_true(block_is_cross_quad(bid))
      assert_true(block_is_cutout(bid))
      assert_true(block_is_transparent(bid))
      assert_false(block_is_opaque(bid))
      assert_false(block_is_solid(bid))
      assert_true(block_transmits_light(bid))
    } else if is_co {
      cutout_only_count = cutout_only_count + 1
      assert_false(block_is_cross_quad(bid))
      assert_true(block_is_cutout(bid))
      assert_true(block_is_transparent(bid))
      assert_false(block_is_opaque(bid))
      assert_true(block_is_solid(bid))
      assert_true(block_transmits_light(bid))
    } else if is_tr {
      translucent_count = translucent_count + 1
      assert_false(block_is_cross_quad(bid))
      assert_false(block_is_cutout(bid))
      assert_true(block_is_transparent(bid))
      assert_false(block_is_opaque(bid))
      assert_true(block_transmits_light(bid))
    } else {
      opaque_count = opaque_count + 1
      assert_false(block_is_cross_quad(bid))
      assert_false(block_is_cutout(bid))
      assert_false(block_is_transparent(bid))
      assert_true(block_is_opaque(bid))
      assert_true(block_is_solid(bid))
      assert_false(block_transmits_light(bid))
    }

    // Properties validity
    let breakable = bid != BLOCK_BEDROCK && bid != BLOCK_WATER
    assert_eq(block_is_breakable(bid), breakable)
    if breakable {
      assert_true(block_hardness_ms(bid) > 0)
    } else {
      assert_eq(block_hardness_ms(bid), 0)
    }

    let expected_emissive = is_in_list(bid, emissive_ids)
    assert_eq(block_is_emissive(bid), expected_emissive)
    let em = block_emission(bid)
    assert_true(em >= 0 && em <= 15)
    assert_eq(em > 0, expected_emissive)

    let tier = block_min_tier(bid)
    assert_true(tier >= 0 && tier <= 3)

    let atten = block_sky_attenuation(bid)
    assert_true(atten == 0 || atten == 1)

    let tool = block_preferred_tool_kind(bid)
    assert_true(tool >= TOOL_KIND_NONE && tool <= TOOL_KIND_SHOVEL)

    let expected_grav = bid == BLOCK_SAND || bid == BLOCK_STARLIGHT_SAND
    assert_eq(block_is_gravity(bid), expected_grav)

    let expected_inter = bid == BLOCK_DOOR ||
      bid == BLOCK_CRAFTING_TABLE ||
      bid == BLOCK_FURNACE ||
      bid == BLOCK_CHEST
    assert_eq(block_is_interactive(bid), expected_inter)
  }

  assert_eq(cross_count, 3)
  assert_eq(cutout_only_count, 3)
  assert_eq(translucent_count, 2)
  assert_eq(opaque_count, 23)
  assert_eq(cross_count + cutout_only_count + translucent_count + opaque_count, 31)
  assert_eq(seen_names.length(), 31)

  // Lit furnace metadata emission
  assert_eq(block_emission_with_meta(BLOCK_FURNACE, 0), 0)
  assert_eq(block_emission_with_meta(BLOCK_FURNACE, 1), 13)
  // Starlight Sand (27) is opaque, Silverpine Leaves (25) is cutout
  assert_true(block_is_opaque(BLOCK_STARLIGHT_SAND))
  assert_false(block_is_cutout(BLOCK_STARLIGHT_SAND))
  assert_true(block_is_cutout(BLOCK_SILVERPINE_LEAVES))
  assert_false(block_is_opaque(BLOCK_SILVERPINE_LEAVES))
}

///|
fn tally_chunk_blocks(
  data : ChunkData,
  counts : FixedArray[Int32],
  underground_air : Ref[Int32],
  underground_water : Ref[Int32],
) -> Unit {
  for y in 0..<CHUNK_H {
    for lz in 0..<CHUNK_D {
      for lx in 0..<CHUNK_W {
        let (b, _) = data.get(lx, y, lz)
        let id = b.to_int()
        if id >= 0 && id < BLOCK_COUNT {
          counts[id] = counts[id] + 1
        }
        if y >= 2 && y <= 13 {
          if id == BLOCK_AIR {
            underground_air.val = underground_air.val + 1
          } else if id == BLOCK_WATER {
            underground_water.val = underground_water.val + 1
          }
        }
      }
    }
  }
}

///|
test "SC3-QA-BIOMES all 5 biomes (0..4) deterministically reachable in seed 42 with signature blocks in generate_chunk" {
  assert_eq(BIOME_ID_MOONMEADOW, 0)
  assert_eq(BIOME_ID_SILVERPINE, 1)
  assert_eq(BIOME_ID_STARLIGHT_CANYON, 2)
  assert_eq(BIOME_ID_LUNAR_GROTTO, 3)
  assert_eq(BIOME_ID_CRYSTAL_CAVERN, 4)

  let params = GenParams::default(42UL)
  assert_eq(params.biomes.entries.length(), 5)

  // Collect representative chunks for each biome (0..2 at surface y=24, 3..4 underground y=6)
  let biome_chunks : Array[Array[ChunkKey]] = [[], [], [], [], []]
  let max_per_biome = 6

  for radius in 0..<=24 {
    let mut all_full = true
    for bi in 0..<5 {
      if biome_chunks[bi].length() < max_per_biome {
        all_full = false
      }
    }
    if all_full {
      break
    }
    for dz in -radius..<=radius {
      for dx in -radius..<=radius {
        let adx = if dx < 0 { -dx } else { dx }
        let adz = if dz < 0 { -dz } else { dz }
        if adx != radius && adz != radius {
          continue
        }
        let cx = 3 + dx
        let cz = 3 + dz
        let wx = cx.to_int64() * 16L + 8L
        let wz = cz.to_int64() * 16L + 8L

        let surf_b = route_biome(params.biomes, params.climate_at(wx, 24, wz)).0
        if surf_b >= 0 && surf_b <= 2 && biome_chunks[surf_b].length() < max_per_biome {
          biome_chunks[surf_b].push(ChunkKey::new(cx, cz))
        }

        let deep_b = route_biome(params.biomes, params.climate_at(wx, 6, wz)).0
        if deep_b >= 3 && deep_b <= 4 && biome_chunks[deep_b].length() < max_per_biome {
          biome_chunks[deep_b].push(ChunkKey::new(cx, cz))
        }
      }
    }
  }

  // Every biome 0..4 MUST be reachable in seed 42
  for bi in 0..<5 {
    assert_true(biome_chunks[bi].length() > 0)
  }

  // Generate representative chunks for each biome and assert signature blocks + digest determinism
  for bi in 0..<5 {
    let counts = FixedArray::make(BLOCK_COUNT, 0)
    let ug_air : Ref[Int32] = { val: 0 }
    let ug_water : Ref[Int32] = { val: 0 }
    let keys = biome_chunks[bi]
    for idx in 0..<keys.length() {
      let key = keys[idx]
      let chunk = generate_chunk(params, key)
      if idx == 0 {
        let chunk_again = generate_chunk(params, key)
        assert_eq(chunk.canonical_digest(), chunk_again.canonical_digest())
      }
      tally_chunk_blocks(chunk, counts, ug_air, ug_water)
    }

    match bi {
      0 => {
        // Moonmeadow: Grass + Wood + Leaves + Moonflower + Water
        assert_true(counts[BLOCK_GRASS] > 0)
        assert_true(counts[BLOCK_WOOD] > 0)
        assert_true(counts[BLOCK_LEAVES] > 0)
        assert_true(counts[BLOCK_MOONFLOWER] > 0)
        assert_true(counts[BLOCK_WATER] > 0)
      }
      1 => {
        // Silverpine: Snow + Silverpine Log + Silverpine Leaves
        assert_true(counts[BLOCK_SNOW] > 0)
        assert_true(counts[BLOCK_SILVERPINE_LOG] > 0)
        assert_true(counts[BLOCK_SILVERPINE_LEAVES] > 0)
      }
      2 => {
        // Starlight Canyon: Canyon Sandstone + Starlight Sand + Glow Cactus
        assert_true(counts[BLOCK_CANYON_SANDSTONE] > 0)
        assert_true(counts[BLOCK_STARLIGHT_SAND] > 0)
        assert_true(counts[BLOCK_GLOW_CACTUS] > 0)
      }
      3 => {
        // Lunar Grotto: Stone + Underground cave air + Ores + Underground water
        assert_true(counts[BLOCK_STONE] > 0)
        assert_true(ug_air.val > 0)
        assert_true(
          counts[BLOCK_COAL_ORE] > 0 ||
          counts[BLOCK_IRON_ORE] > 0 ||
          counts[BLOCK_MOONSTEEL_ORE] > 0,
        )
        assert_true(ug_water.val > 0 || counts[BLOCK_WATER] > 0)
      }
      _ => {
        // Crystal Cavern: Stone + Underground cave air + Tears Crystal + Moonsteel Ore
        assert_true(counts[BLOCK_STONE] > 0)
        assert_true(ug_air.val > 0)
        assert_true(counts[BLOCK_TEARS_CRYSTAL] > 0)
        assert_true(counts[BLOCK_MOONSTEEL_ORE] > 0)
      }
    }
  }
}
