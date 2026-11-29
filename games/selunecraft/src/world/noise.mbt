///|
/// Deterministic Xorshift64 PRNG and smooth 2D/3D value noise + fBm.
pub struct Xorshift64 {
  mut state : UInt64
}

///|
pub fn Xorshift64::new(seed : UInt64) -> Xorshift64 {
  let s = if seed == 0UL { 0x9E3779B97F4A7C15UL } else { seed }
  { state: s }
}

///|
pub fn Xorshift64::next_u64(self : Xorshift64) -> UInt64 {
  let mut x = self.state
  x = x ^ (x << 13)
  x = x ^ (x >> 7)
  x = x ^ (x << 17)
  self.state = x
  x
}

///|
pub fn Xorshift64::next_int(self : Xorshift64, bound : Int) -> Int {
  if bound <= 0 {
    return 0
  }
  (self.next_u64() % bound.to_uint64()).to_int()
}

///|
pub fn Xorshift64::next_double(self : Xorshift64) -> Double {
  // Use top 53 bits for uniform double in [0.0, 1.0)
  let top = self.next_u64() >> 11
  top.to_double() / 9007199254740992.0
}

///|
fn splitmix64(x0 : UInt64) -> UInt64 {
  let mut z = x0 + 0x9E3779B97F4A7C15UL
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL
  z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL
  z ^ (z >> 31)
}

///|
pub fn hash2d_u64(seed : UInt64, x : Int, z : Int) -> UInt64 {
  let h1 = splitmix64(seed ^ (x.to_int64().reinterpret_as_uint64() * 0xD1B54A32D192ED03UL))
  splitmix64(h1 ^ (z.to_int64().reinterpret_as_uint64() * 0x94D049BB133111EBUL))
}

///|
pub fn hash3d_u64(seed : UInt64, x : Int, y : Int, z : Int) -> UInt64 {
  let h1 = hash2d_u64(seed, x, z)
  splitmix64(h1 ^ (y.to_int64().reinterpret_as_uint64() * 0xBF58476D1CE4E5B9UL))
}

///|
fn u64_to_unit_double(v : UInt64) -> Double {
  (v >> 11).to_double() / 9007199254740992.0
}

///|
fn fade(t : Double) -> Double {
  t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
}

///|
fn lerp(a : Double, b : Double, t : Double) -> Double {
  a + (b - a) * t
}

///|
fn fast_floor(x : Double) -> Int {
  let i = x.to_int()
  if x < i.to_double() {
    i - 1
  } else {
    i
  }
}

///|
/// Smooth 2D value noise in `[0.0, 1.0]`.
pub fn value_noise_2d(seed : UInt64, x : Double, z : Double) -> Double {
  let xi = fast_floor(x)
  let zi = fast_floor(z)
  let xf = x - xi.to_double()
  let zf = z - zi.to_double()
  let u = fade(xf)
  let v = fade(zf)

  let n00 = u64_to_unit_double(hash2d_u64(seed, xi, zi))
  let n10 = u64_to_unit_double(hash2d_u64(seed, xi + 1, zi))
  let n01 = u64_to_unit_double(hash2d_u64(seed, xi, zi + 1))
  let n11 = u64_to_unit_double(hash2d_u64(seed, xi + 1, zi + 1))

  lerp(lerp(n00, n10, u), lerp(n01, n11, u), v)
}

///|
/// Smooth 3D value noise in `[0.0, 1.0]`.
pub fn value_noise_3d(
  seed : UInt64,
  x : Double,
  y : Double,
  z : Double,
) -> Double {
  let xi = fast_floor(x)
  let yi = fast_floor(y)
  let zi = fast_floor(z)
  let xf = x - xi.to_double()
  let yf = y - yi.to_double()
  let zf = z - zi.to_double()
  let u = fade(xf)
  let v = fade(yf)
  let w = fade(zf)

  let c000 = u64_to_unit_double(hash3d_u64(seed, xi, yi, zi))
  let c100 = u64_to_unit_double(hash3d_u64(seed, xi + 1, yi, zi))
  let c010 = u64_to_unit_double(hash3d_u64(seed, xi, yi + 1, zi))
  let c110 = u64_to_unit_double(hash3d_u64(seed, xi + 1, yi + 1, zi))
  let c001 = u64_to_unit_double(hash3d_u64(seed, xi, yi, zi + 1))
  let c101 = u64_to_unit_double(hash3d_u64(seed, xi + 1, yi, zi + 1))
  let c011 = u64_to_unit_double(hash3d_u64(seed, xi, yi + 1, zi + 1))
  let c111 = u64_to_unit_double(hash3d_u64(seed, xi + 1, yi + 1, zi + 1))

  let x00 = lerp(c000, c100, u)
  let x10 = lerp(c010, c110, u)
  let x01 = lerp(c001, c101, u)
  let x11 = lerp(c011, c111, u)
  lerp(lerp(x00, x10, v), lerp(x01, x11, v), w)
}

///|
/// Normalized 2D fractal Brownian motion (fBm) in `[0.0, 1.0]`.
pub fn fbm_2d(
  seed : UInt64,
  x : Double,
  z : Double,
  octaves : Int,
  persistence? : Double = 0.5,
  lacunarity? : Double = 2.0,
) -> Double {
  let mut amp = 1.0
  let mut freq = 1.0
  let mut total = 0.0
  let mut norm = 0.0
  for i in 0..<octaves {
    let oct_seed = seed ^ (i.to_uint64() * 0x517CC1B727220A95UL)
    total = total + value_noise_2d(oct_seed, x * freq, z * freq) * amp
    norm = norm + amp
    amp = amp * persistence
    freq = freq * lacunarity
  }
  if norm == 0.0 {
    0.0
  } else {
    total / norm
  }
}

///|
/// Normalized 2D ridged multifractal noise in `[0.0, 1.0]` for sharp hills and mountain ridges.
pub fn ridged_fbm_2d(
  seed : UInt64,
  x : Double,
  z : Double,
  octaves : Int,
  persistence? : Double = 0.5,
  lacunarity? : Double = 2.0,
) -> Double {
  let mut amp = 1.0
  let mut freq = 1.0
  let mut total = 0.0
  let mut norm = 0.0
  for i in 0..<octaves {
    let oct_seed = seed ^ (i.to_uint64() * 0xA0761D6478BD642FUL)
    let v = value_noise_2d(oct_seed, x * freq, z * freq)
    let ridge = 1.0 - (v * 2.0 - 1.0).abs()
    total = total + ridge * ridge * amp
    norm = norm + amp
    amp = amp * persistence
    freq = freq * lacunarity
  }
  if norm == 0.0 {
    0.0
  } else {
    total / norm
  }
}

///|
/// Normalized 3D fractal Brownian motion (fBm) in `[0.0, 1.0]`.
pub fn fbm_3d(
  seed : UInt64,
  x : Double,
  y : Double,
  z : Double,
  octaves : Int,
) -> Double {
  let mut amp = 1.0
  let mut freq = 1.0
  let mut total = 0.0
  let mut norm = 0.0
  for i in 0..<octaves {
    let oct_seed = seed ^ (i.to_uint64() * 0x9E3779B97F4A7C15UL)
    total = total + value_noise_3d(oct_seed, x * freq, y * freq, z * freq) * amp
    norm = norm + amp
    amp = amp * 0.5
    freq = freq * 2.0
  }
  if norm == 0.0 {
    0.0
  } else {
    total / norm
  }
}
