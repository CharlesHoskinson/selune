///|
/// SelûneCraft v3 Moonglow twin-orb orbit choreography (`SC3-D-013`).
/// Places the Citrine Solar Orb and Bluish-White Lunar Orb strictly 180 degrees
/// apart in a deterministic counter-phase helical orbit around their shared centre.

///|
pub const MOONGLOW_ORBIT_RADIUS : Double = 0.72

///|
pub const MOONGLOW_ORBIT_OMEGA : Double = 0.30

///|
pub const MOONGLOW_HELICAL_AMP : Double = 0.18

///|
/// Returns `(solar_offset, lunar_offset)` relative to the shared Moonglow centre
/// at time `t_s` seconds (`SC3-D-013`). Both offsets are always finite and strictly
/// `180°` apart in phase across every backend target.
pub fn moonglow_orbit(
  t_s : Double,
) -> ((Double, Double, Double), (Double, Double, Double)) {
  let t = if is_finite(t_s) { t_s } else { 0.0 }
  let theta = t * MOONGLOW_ORBIT_OMEGA
  let sx = @math.cos(theta) * MOONGLOW_ORBIT_RADIUS
  let sy = @math.sin(theta) * MOONGLOW_HELICAL_AMP
  let sz = @math.sin(theta) * MOONGLOW_ORBIT_RADIUS
  ((sx, sy, sz), (-sx, -sy, -sz))
}

///|
/// Computes the horizontal phase difference in degrees (`[0.0, 180.0]`) between
/// two orb offsets around their shared centre.
pub fn orbit_phase_diff_deg(
  a : (Double, Double, Double),
  b : (Double, Double, Double),
) -> Double {
  let (ax, _, az) = a
  let (bx, _, bz) = b
  let ang_a = @math.atan2(az, ax)
  let ang_b = @math.atan2(bz, bx)
  let mut diff = ang_b - ang_a
  while diff < 0.0 {
    diff = diff + TWO_PI
  }
  while diff >= TWO_PI {
    diff = diff - TWO_PI
  }
  if diff > PI {
    diff = TWO_PI - diff
  }
  diff * 180.0 / PI
}
