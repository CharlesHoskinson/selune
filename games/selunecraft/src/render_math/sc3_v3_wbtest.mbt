///|
fn make_test_frustum(
  eye_x : Double,
  eye_y : Double,
  eye_z : Double,
  tx : Double,
  ty : Double,
  tz : Double,
) -> Frustum {
  let proj = Mat4::perspective(deg_to_rad(75.0), 16.0 / 9.0, 0.1, 256.0)
  let view = Mat4::look_at(eye_x, eye_y, eye_z, tx, ty, tz, 0.0, 1.0, 0.0)
  Frustum::from_view_proj(proj.mul(view))
}

///|
fn contains_subchunk(arr : Array[SubchunkKey], key : SubchunkKey) -> Bool {
  for k in arr {
    if k == key {
      return true
    }
  }
  false
}

///|
test "SC3-B-005 closed cave skips all surface subchunks even when inside view frustum" {
  // Camera inside subchunk (0, 0, 0) looking straight toward +Z/+Y where surface lies
  let f = make_test_frustum(8.0, 8.0, 8.0, 8.0, 40.0, 40.0)
  let cam : SubchunkKey = { cx: 0, cy: 0, cz: 0 }
  let rock_ceiling : SubchunkKey = { cx: 0, cy: 1, cz: 0 }
  let surface_a : SubchunkKey = { cx: 0, cy: 2, cz: 1 }
  let surface_b : SubchunkKey = { cx: 0, cy: 2, cz: 2 }

  // Sanity: surface subchunks ARE inside the view frustum
  assert_true(subchunk_visible(f, surface_a))
  assert_true(subchunk_visible(f, surface_b))

  let g = PortalGraph::new()
  // Closed cave subchunk: solid walls on all 6 faces
  let cave_mask = portal_mask_from_voxels((x, y, z) => {
    x == 0 || x == 15 || y == 0 || y == 15 || z == 0 || z == 15
  })
  assert_eq(cave_mask, PORTAL_NONE)
  g.set_portal(cam, Known(cave_mask))
  g.set_portal(rock_ceiling, Known(PORTAL_NONE))
  g.set_portal(surface_a, Known(PORTAL_ALL_OPEN))
  g.set_portal(surface_b, Known(PORTAL_ALL_OPEN))

  let vis = visible_subchunks(g, cam, f)
  assert_true(contains_subchunk(vis, cam))
  assert_false(contains_subchunk(vis, surface_a))
  assert_false(contains_subchunk(vis, surface_b))
}

///|
test "SC3-B-005 multi-room cave blocked by solid rock wall skips surface behind wall" {
  let f = make_test_frustum(8.0, 8.0, 8.0, 8.0, 8.0, 80.0)
  let cam : SubchunkKey = { cx: 0, cy: 0, cz: 0 }
  let wall : SubchunkKey = { cx: 0, cy: 0, cz: 1 }
  let behind : SubchunkKey = { cx: 0, cy: 0, cz: 2 }

  assert_true(subchunk_visible(f, behind))
  let g = PortalGraph::new()
  // Camera room opens toward +Z into solid rock wall subchunk
  g.set_portal(cam, Known(portal_mask_open_face(PORTAL_NONE, FACE_POS_Z)))
  // Rock wall blocks passage through it
  g.set_portal(wall, Known(PORTAL_NONE))
  // Open surface behind the rock wall
  g.set_portal(behind, Known(PORTAL_ALL_OPEN))

  let vis = visible_subchunks(g, cam, f)
  assert_true(contains_subchunk(vis, cam))
  assert_true(contains_subchunk(vis, wall))
  assert_false(contains_subchunk(vis, behind))
}

///|
test "SC3-B-005 portal_mask_from_voxels detects straight tunnel connectivity accurately" {
  // Tunnel along Z axis through center: open at z=0 (-Z) and z=15 (+Z), walls elsewhere
  let tunnel = portal_mask_from_voxels((x, y, _z) => {
    x < 6 || x > 9 || y < 6 || y > 9
  })
  assert_true(portal_mask_can_pass(tunnel, FACE_NEG_Z, FACE_POS_Z))
  assert_true(portal_mask_can_pass(tunnel, FACE_POS_Z, FACE_NEG_Z))
  assert_false(portal_mask_can_pass(tunnel, FACE_NEG_Z, FACE_POS_Y))
  assert_false(portal_mask_can_pass(tunnel, FACE_NEG_X, FACE_POS_X))
}

///|
test "SC3-B-005 localized unknown portal keeps behind-unknown visible while sealed region stays culled and negative controls work" {
  // Camera at (0,0,0) looking along +Z/+Y so both marker_in and sealed_vault are in frustum.
  let f = make_test_frustum(8.0, 8.0, 8.0, 8.0, 24.0, 80.0)
  let cam : SubchunkKey = { cx: 0, cy: 0, cz: 0 }
  let unloaded : SubchunkKey = { cx: 0, cy: 0, cz: 1 }
  let behind_unknown : SubchunkKey = { cx: 0, cy: 0, cz: 2 }
  let sealed_vault : SubchunkKey = { cx: 0, cy: 2, cz: 2 }

  assert_true(subchunk_visible(f, behind_unknown))
  assert_true(subchunk_visible(f, sealed_vault))

  let g = PortalGraph::new()
  g.set_portal(cam, Known(portal_mask_open_face(PORTAL_NONE, FACE_POS_Z)))
  g.set_portal(unloaded, Unknown, meshed=false)
  g.set_portal(behind_unknown, Known(PORTAL_ALL_OPEN))
  // Sealed vault enclosed on all 6 faces by Known(PORTAL_NONE) solid rock
  g.set_portal(sealed_vault, Known(PORTAL_ALL_OPEN))
  g.set_portal({ cx: 1, cy: 2, cz: 2 }, Known(PORTAL_NONE))
  g.set_portal({ cx: -1, cy: 2, cz: 2 }, Known(PORTAL_NONE))
  g.set_portal({ cx: 0, cy: 3, cz: 2 }, Known(PORTAL_NONE))
  g.set_portal({ cx: 0, cy: 1, cz: 2 }, Known(PORTAL_NONE))
  g.set_portal({ cx: 0, cy: 2, cz: 3 }, Known(PORTAL_NONE))
  g.set_portal({ cx: 0, cy: 2, cz: 1 }, Known(PORTAL_NONE))

  let vis = visible_subchunks(g, cam, f)
  assert_true(contains_subchunk(vis, cam))
  assert_true(contains_subchunk(vis, behind_unknown))
  assert_false(contains_subchunk(vis, sealed_vault))

  // Negative control 1 inside SC3-B-005*: treating the unknown portal as closed hides behind_unknown.
  g.set_portal(unloaded, Known(PORTAL_NONE), meshed=false)
  let vis_closed = visible_subchunks(g, cam, f)
  assert_false(contains_subchunk(vis_closed, behind_unknown))
  assert_false(contains_subchunk(vis_closed, sealed_vault))

  // Negative control 2 inside SC3-B-005*: breaching one known wall of the sealed vault makes it visible.
  g.set_portal(unloaded, Unknown, meshed=false)
  g.set_portal({ cx: 0, cy: 1, cz: 2 }, Known(PORTAL_ALL_OPEN))
  let vis_breached = visible_subchunks(g, cam, f)
  assert_true(contains_subchunk(vis_breached, sealed_vault))
}

///|
test "SC3-B-005 subchunk_visible avoids Int32 overflow past 2^27" {
  let far_cx : Int32 = 200000000
  let base_x = (far_cx.to_int64() * 16L).to_double()
  let f_pos = make_test_frustum(
    base_x + 8.0,
    8.0,
    8.0,
    base_x + 8.0,
    8.0,
    80.0,
  )
  assert_true(subchunk_visible(f_pos, { cx: far_cx, cy: 0, cz: 1 }))
  assert_false(subchunk_visible(f_pos, { cx: far_cx, cy: 0, cz: -3 }))

  let neg_cx : Int32 = -200000000
  let neg_base_x = (neg_cx.to_int64() * 16L).to_double()
  let f_neg = make_test_frustum(
    neg_base_x + 8.0,
    8.0,
    8.0,
    neg_base_x + 8.0,
    8.0,
    80.0,
  )
  assert_true(subchunk_visible(f_neg, { cx: neg_cx, cy: 0, cz: 1 }))
  assert_false(subchunk_visible(f_neg, { cx: neg_cx, cy: 0, cz: -3 }))
}

///|
test "SC3-B-011 unknown portal next to unloaded neighbour keeps in-frustum subchunks and frustum-culls out-of-frustum ones" {
  // Camera in (0,0,0) looking along +Z
  let f = make_test_frustum(8.0, 8.0, 8.0, 8.0, 8.0, 80.0)
  let cam : SubchunkKey = { cx: 0, cy: 0, cz: 0 }
  let unloaded : SubchunkKey = { cx: 0, cy: 0, cz: 1 }
  let marker_in : SubchunkKey = { cx: 0, cy: 0, cz: 2 }
  let marker_behind_cam : SubchunkKey = { cx: 0, cy: 0, cz: -3 }
  let marker_far_left : SubchunkKey = { cx: 12, cy: 0, cz: 2 }

  assert_true(subchunk_visible(f, unloaded))
  assert_true(subchunk_visible(f, marker_in))
  assert_false(subchunk_visible(f, marker_behind_cam))
  assert_false(subchunk_visible(f, marker_far_left))

  let g = PortalGraph::new()
  // Open cave mouth on +Z facing unloaded neighbor
  g.set_portal(cam, Known(portal_mask_open_face(PORTAL_NONE, FACE_POS_Z)))
  // Unloaded neighbor has Unknown portal connectivity and no mesh
  g.set_portal(unloaded, Unknown, meshed=false)
  // Already-meshed subchunks behind the unknown portal (in and out of frustum)
  g.set_portal(marker_in, Known(PORTAL_ALL_OPEN))
  g.set_portal(marker_behind_cam, Known(PORTAL_ALL_OPEN))
  g.set_portal(marker_far_left, Known(PORTAL_ALL_OPEN))

  let vis = visible_subchunks(g, cam, f)
  assert_true(contains_subchunk(vis, cam))
  assert_true(contains_subchunk(vis, marker_in))
  assert_false(contains_subchunk(vis, unloaded))
  assert_false(contains_subchunk(vis, marker_behind_cam))
  assert_false(contains_subchunk(vis, marker_far_left))

  // Negative control: if the unknown portal were mistakenly treated as closed
  // (Known(PORTAL_NONE)), the visible marker behind it would vanish.
  let mutant = PortalGraph::new()
  mutant.set_portal(cam, Known(portal_mask_open_face(PORTAL_NONE, FACE_POS_Z)))
  mutant.set_portal(unloaded, Known(PORTAL_NONE), meshed=false)
  mutant.set_portal(marker_in, Known(PORTAL_ALL_OPEN))
  let mutant_vis = visible_subchunks(mutant, cam, f)
  assert_false(contains_subchunk(mutant_vis, marker_in))
}

///|
test "SC3-B-011 camera in unknown subchunk and invalid frustum edge cases" {
  let f = make_test_frustum(8.0, 8.0, 8.0, 8.0, 8.0, 80.0)
  let cam : SubchunkKey = { cx: 0, cy: 0, cz: 0 }
  let in_view : SubchunkKey = { cx: 0, cy: 0, cz: 3 }
  let out_view : SubchunkKey = { cx: 0, cy: 0, cz: -4 }

  let g = PortalGraph::new()
  g.set_portal(in_view, Known(PORTAL_ALL_OPEN))
  g.set_portal(out_view, Known(PORTAL_ALL_OPEN))

  // Camera itself has Unknown state (not in graph): keeps in-frustum meshed subchunks
  let vis = visible_subchunks(g, cam, f)
  assert_true(contains_subchunk(vis, in_view))
  assert_false(contains_subchunk(vis, out_view))

  // Invalid frustum returns empty array cleanly
  let bad_f = Frustum::from_view_proj(Mat4::zero())
  assert_false(bad_f.valid)
  assert_eq(visible_subchunks(g, cam, bad_f).length(), 0)
}
