///|
/// 3D cave worms and deterministic hillside surface-breaking cave mouths (`SC2-010`).

///|
/// Carves winding subterranean cave worms plus 3 deterministic hillside cave mouths
/// that visibly break the surface and descend into deep caverns.
fn World::carve_surface_caves(
  self : World,
  heights : FixedArray[Int],
  lake_cx : Double,
  lake_cz : Double,
) -> Unit {
  let rng = Xorshift64::new(self.seed ^ 0xC4FE0001CAFE0002UL)
  let sectors : Array[(Int, Int)] = [
    (22 + rng.next_int(7) - 3, 22 + rng.next_int(7) - 3),
    (88 + rng.next_int(7) - 3, 22 + rng.next_int(7) - 3),
    (22 + rng.next_int(7) - 3, 88 + rng.next_int(7) - 3),
    (88 + rng.next_int(7) - 3, 88 + rng.next_int(7) - 3),
  ]
  // Skip quadrant closest to the lake so all 3 cave mouths stay dry.
  let mut skip_idx = 0
  let mut min_lake_d2 = 1.0e18
  for i in 0..<sectors.length() {
    let (sx, sz) = sectors[i]
    let ddx = sx.to_double() - lake_cx
    let ddz = sz.to_double() - lake_cz
    let d2 = ddx * ddx + ddz * ddz
    if d2 < min_lake_d2 {
      min_lake_d2 = d2
      skip_idx = i
    }
  }

  for i in 0..<sectors.length() {
    if i == skip_idx {
      continue
    }
    let (sx, sz) = sectors[i]
    let mut peak_x = sx
    let mut peak_z = sz
    let mut peak_h = 0
    for dz in -10..<=10 {
      let wz = sz + dz
      if wz < 14 || wz >= WORLD_D - 14 {
        continue
      }
      for dx in -10..<=10 {
        let wx = sx + dx
        if wx < 14 || wx >= WORLD_W - 14 {
          continue
        }
        let h = heights[wz * WORLD_W + wx]
        if h > peak_h {
          peak_h = h
          peak_x = wx
          peak_z = wz
        }
      }
    }
    let vx0 = (peak_x - 56).to_double()
    let vz0 = (peak_z - 56).to_double()
    let vlen = (vx0 * vx0 + vz0 * vz0).sqrt()
    let dir_x = if vlen > 0.001 { vx0 / vlen } else { 1.0 }
    let dir_z = if vlen > 0.001 { vz0 / vlen } else { 0.0 }
    let mx0 = (peak_x.to_double() - dir_x * 6.0).to_int()
    let mz0 = (peak_z.to_double() - dir_z * 6.0).to_int()
    let mx = if mx0 < 10 { 10 } else if mx0 > WORLD_W - 11 { WORLD_W - 11 } else { mx0 }
    let mz = if mz0 < 10 { 10 } else if mz0 > WORLD_D - 11 { WORLD_D - 11 } else { mz0 }
    let mh0 = heights[mz * WORLD_W + mx]
    let mh = if mh0 < WATER_LEVEL + 2 { WATER_LEVEL + 2 } else { mh0 }
    let perp_x = -dir_z
    let perp_z = dir_x
    let sway_sign = if i % 2 == 0 { 1.0 } else { -1.0 }

    let mut deep_x = mx
    let mut deep_y = 6
    let mut deep_z = mz
    for s in 0..<24 {
      let t = s.to_double()
      let wave = ((s % 8) - 4).to_double() * 0.25 * sway_sign
      let cx = mx.to_double() + dir_x * (t * 0.85) + perp_x * wave
      let cz = mz.to_double() + dir_z * (t * 0.85) + perp_z * wave
      let cy_raw = mh.to_double() - 0.5 - t * 0.52
      let cy = if cy_raw < 4.5 { 4.5 } else { cy_raw }
      let rad = if s < 4 { 2.25 } else if s >= 17 { 2.7 } else { 2.05 }
      let r2 = rad * rad
      let icx = cx.to_int()
      let icy = cy.to_int()
      let icz = cz.to_int()
      if s == 20 {
        deep_x = icx
        deep_y = if icy - 2 < 2 { 2 } else if icy - 2 > 9 { 9 } else { icy - 2 }
        deep_z = icz
      }
      let max_dy = if s < 3 { 4 } else { 2 }
      for dy in -2..<=max_dy {
        let by = icy + dy
        if by < 2 || by >= WORLD_H - 2 {
          continue
        }
        for dz in -3..<=3 {
          let bz = icz + dz
          if bz < 2 || bz >= WORLD_D - 2 {
            continue
          }
          for dx in -3..<=3 {
            let bx = icx + dx
            if bx < 2 || bx >= WORLD_W - 2 {
              continue
            }
            let dxs = bx - 56
            let dzs = bz - 59
            if dxs * dxs + dzs * dzs < 225 {
              continue
            }
            let dxf = dx.to_double()
            let dyf = dy.to_double()
            let dzf = dz.to_double()
            let open_mouth = s < 3 && (dxf * dxf + dzf * dzf) <= 3.6 && dy >= -1
            let inside_sphere = dxf * dxf + dzf * dzf + dyf * dyf * 1.25 <= r2
            if !open_mouth && !inside_sphere {
              continue
            }
            let cur = self.get_block(bx, by, bz)
            let above = self.get_block(bx, by + 1, bz)
            if cur == BLOCK_WATER || above == BLOCK_WATER {
              continue
            }
            self.set_raw(bx, by, bz, BLOCK_AIR)
          }
        }
      }
    }
    // Place a single Tears Crystal marker strictly inside the y 1..10 band.
    if deep_x >= 3 &&
      deep_x < WORLD_W - 3 &&
      deep_z >= 3 &&
      deep_z < WORLD_D - 3 &&
      deep_y >= 2 &&
      deep_y <= 10 &&
      self.get_block(deep_x, deep_y, deep_z) == BLOCK_AIR {
      self.set_raw(deep_x, deep_y - 1, deep_z, BLOCK_STONE)
      self.set_raw(deep_x, deep_y, deep_z, BLOCK_TEARS_CRYSTAL)
    }
  }
}
