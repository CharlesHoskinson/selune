///|
fn moonmote_check(id : Int32, tris : Int32) -> Unit raise {
  let mesh = mc_moonmote_mesh(id)
  let n = mesh.length()
  assert_true(n > 0)
  assert_eq(n % 18, 0)
  assert_eq(n / 18, tris)
  for i in 0..<n {
    let v = mesh.get(i).to_double()
    assert_true(v == v && v > -2.0 && v < 2.0)
    if i % 6 >= 3 {
      assert_true(v >= 0.0 && v <= 1.0)
    } else {
      // Every vertex sits inside one block around the orb center.
      assert_true(v >= -1.0 && v <= 1.0)
    }
  }
  // No degenerate triangles.
  let mut t = 0
  while t < n {
    let p = fn(k : Int32) -> (Double, Double, Double) {
      let b = t + k * 6
      (mesh.get(b).to_double(), mesh.get(b + 1).to_double(), mesh.get(b + 2).to_double())
    }
    let (ax, ay, az) = p(0)
    let (bx, by, bz) = p(1)
    let (cx, cy, cz) = p(2)
    let (ux, uy, uz) = (bx - ax, by - ay, bz - az)
    let (vx, vy, vz) = (cx - ax, cy - ay, cz - az)
    let (nx, ny, nz) = (uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx)
    assert_true(nx * nx + ny * ny + nz * nz > 1.0e-12)
    t = t + 18
  }
}

///|
test "Blender-exported Twin Moonmote meshes load through the gear mesh layout" {
  moonmote_check(1, 184)
  moonmote_check(2, 140)
  assert_eq(mc_moonmote_mesh(0).length(), 0)
  assert_eq(mc_moonmote_mesh(3).length(), 0)
}
