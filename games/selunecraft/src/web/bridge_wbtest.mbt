///| White-box integration tests for `hoskinson/selunecraft/src/web`:
/// Exercises init -> pop all 49 dirty chunks -> step physics -> break -> place ->
/// dirty chunk re-mesh -> micro-benchmark -> strict JSON validity (no NaN/Inf).

///|
fn parse_obj(s : String) -> Map[String, Json] {
  let j = @json.parse(s) catch {
    err => abort("invalid JSON emitted by web bridge: " + err.to_string() + "\n" + s)
  }
  match j {
    Object(m) => m
    _ => abort("expected JSON object")
  }
}

///|
test "mc_init initializes 49 dirty chunks and emits valid HUD JSON with eye_in_water" {
  let hud_str = mc_init(42)
  let hud = parse_obj(hud_str)
  assert_eq(mc_dirty_count(), 49)
  assert_true(hud.contains("x"))
  assert_true(hud.contains("y"))
  assert_true(hud.contains("z"))
  assert_true(hud.contains("eyeY"))
  assert_true(hud.contains("inWater"))
  assert_true(hud.contains("eye_in_water"))
  assert_true(hud.contains("sprinting"))
  assert_true(hud.contains("sneaking"))
  assert_true(hud.contains("blockName"))
  assert_true(hud.contains("tod"))
  assert_true(hud.contains("hit"))
  match hud.get("eye_in_water") {
    Some(False) => ()
    _ => abort("expected eye_in_water == false at dry spawn")
  }
  match hud.get("dirty") {
    Some(Number(n, ..)) => assert_eq(n.to_int(), 49)
    _ => abort("missing dirty count in HUD")
  }
}

///|
test "mc_pop_chunk_mesh drains all 49 chunks with valid 10-float stride JSON and glass buffer" {
  ignore(mc_init(42))
  let mut popped = 0
  let mut total_quads = 0
  let mut total_glass_quads = 0
  for ;; {
    let raw = mc_pop_chunk_mesh()
    if raw == "" {
      break
    }
    let obj = parse_obj(raw)
    match obj.get("quads") {
      Some(Number(q, ..)) => total_quads = total_quads + q.to_int()
      _ => abort("missing quads")
    }
    match obj.get("glass_quads") {
      Some(Number(gq, ..)) => total_glass_quads = total_glass_quads + gq.to_int()
      _ => abort("missing glass_quads")
    }
    match obj.get("worldVoxels") {
      Some(Number(v, ..)) => assert_eq(v.to_int(), 602112)
      _ => abort("missing worldVoxels")
    }
    match obj.get("solid") {
      Some(Array(xs)) => assert_eq(xs.length() % 60, 0) // 6 verts * 10 floats per quad
      _ => abort("missing solid array")
    }
    match obj.get("water") {
      Some(Array(xs)) => assert_eq(xs.length() % 60, 0)
      _ => abort("missing water array")
    }
    match obj.get("glass") {
      Some(Array(xs)) => assert_eq(xs.length() % 60, 0)
      _ => abort("missing glass array")
    }
    popped = popped + 1
  }
  assert_eq(popped, 49)
  assert_eq(mc_dirty_count(), 0)
  assert_true(total_quads > 1000)
  // Moonstone Shrine canopy emits translucent glass quads into the glass buffer!
  assert_true(total_glass_quads > 0)
}

///|
test "mc_step, mc_set_slot, mc_set_time, mc_break, mc_place, and re-mesh roundtrip" {
  ignore(mc_init(42))
  // Drain initial chunks
  while mc_pop_chunk_mesh() != "" {
    ()
  }
  assert_eq(mc_dirty_count(), 0)

  // Hotbar wrap + time of day
  let blk = mc_set_slot(8) // TEARS_CRYSTAL = 11
  assert_eq(blk, 11)
  assert_eq(mc_set_slot(-1), 11) // wraps to slot 8
  mc_set_time(0.75)

  // Step downward looking directly at ground beneath player so raycast hits solid ground
  let hud_down = parse_obj(
    mc_step(0.016, 0.0, 0.0, 0.0, 0.0, -1.2, false, false, 0.0, 0),
  )
  match hud_down.get("tod") {
    Some(Number(t, ..)) => assert_true(t > 0.74 && t < 0.76)
    _ => abort("missing tod")
  }
  match hud_down.get("hit") {
    Some(True) => ()
    _ => abort("expected downward look to hit ground")
  }

  // Break target block and verify chunk becomes dirty and re-meshes cleanly
  let broken_id = mc_break()
  assert_true(broken_id > 0)
  assert_true(mc_dirty_count() >= 1)
  let remeshed = mc_pop_chunk_mesh()
  assert_true(remeshed.length() > 0)
  ignore(parse_obj(remeshed))
  while mc_pop_chunk_mesh() != "" {
    ()
  }

  // Step slightly forward/back or look at ground away from player feet to place a Tears Crystal
  ignore(mc_step(0.016, 0.0, 0.0, 0.0, 0.0, -0.65, false, true, 0.0, 0)) // toggle fly ON
  ignore(mc_step(0.05, 0.0, 0.0, 1.0, 0.0, -0.65, false, false, 0.0, 0)) // fly up slightly
  let placed_id = mc_place()
  assert_true(placed_id == 11 || placed_id == 0)
  if placed_id == 11 {
    assert_true(mc_dirty_count() >= 1)
    ignore(parse_obj(mc_pop_chunk_mesh()))
  }
}

///|
test "mc_step sanitizes NaN and Inf inputs without emitting invalid JSON and handles sprint/sneak bits" {
  ignore(mc_init(7))
  let nan = 0.0 / 0.0
  let inf = 1.0 / 0.0
  let s = mc_step(nan, inf, -inf, nan, inf, nan, false, false, inf, 64)
  ignore(parse_obj(s))
  mc_set_time(nan)
  let h_sprint = parse_obj(
    mc_step(0.016, 1.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 64),
  )
  match h_sprint.get("sprinting") {
    Some(True) => ()
    _ => abort("expected sprinting == true when bit 6 (64) set")
  }
  let h_sneak = parse_obj(
    mc_step(0.016, 1.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 128),
  )
  match h_sneak.get("sneaking") {
    Some(True) => ()
    _ => abort("expected sneaking == true when bit 7 (128) set")
  }
}

///|
test "mc_bench_tick and independent mc_bench_raycast/step/mesh run cleanly without mutating live player" {
  let before = parse_obj(mc_init(42))
  let bench = parse_obj(mc_bench_tick(200))
  match bench.get("raycasts") {
    Some(Number(n, ..)) => assert_eq(n.to_int(), 200)
    _ => abort("missing raycasts")
  }
  match bench.get("steps") {
    Some(Number(n, ..)) => assert_eq(n.to_int(), 200)
    _ => abort("missing steps")
  }
  match bench.get("worldVoxels") {
    Some(Number(n, ..)) => assert_eq(n.to_int(), 602112)
    _ => abort("missing worldVoxels")
  }
  match bench.get("cullRatio") {
    Some(Number(r, ..)) => assert_true(r >= 0.0 && r <= 1.0)
    _ => abort("missing cullRatio")
  }

  let r_hits = mc_bench_raycast(120)
  assert_true(r_hits >= 0 && r_hits <= 120)
  assert_eq(mc_bench_step(80), 80)
  let m_quads = mc_bench_mesh(3, 3)
  assert_true(m_quads > 100)
  assert_eq(mc_bench_mesh(-1, 3), 0)

  let after = parse_obj(mc_step(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0))
  assert_eq(before.get("x"), after.get("x"))
  assert_eq(before.get("z"), after.get("z"))
}
