///|
/// Deterministic seeded PRNG combining SplitMix64 seeding/mixing with
/// XorShift64* state evolution for single-threaded DST reproducibility.
/// Zero ambient entropy or system calls: identical seed -> identical sequence.
pub struct SimRng {
  mut state : UInt64
  seed : UInt64
  mut draws : UInt64
}

///|
/// SplitMix64 mixing function (Steele, Lea, Flood 2014).
pub fn splitmix64_mix(x : UInt64) -> UInt64 {
  let mut z = x + 0x9E3779B97F4A7C15UL
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL
  z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL
  z ^ (z >> 31)
}

///|
/// Create a deterministic PRNG from a 64-bit seed.
/// Uses SplitMix64 to avoid the all-zero fixed point of XorShift64*.
pub fn SimRng::new(seed : UInt64) -> SimRng {
  let mixed = splitmix64_mix(seed)
  let init_state = if mixed == 0UL { 0x2545F4914F6CDD1DUL } else { mixed }
  { state: init_state, seed, draws: 0UL }
}

///|
/// Fork an independent child PRNG deterministically from parent + sub-key.
pub fn SimRng::fork(self : SimRng, sub_key : UInt64) -> SimRng {
  SimRng::new(splitmix64_mix(self.seed ^ splitmix64_mix(sub_key)))
}

///|
/// Next 64-bit unsigned pseudo-random integer via XorShift64*.
pub fn SimRng::next_u64(self : SimRng) -> UInt64 {
  let mut x = self.state
  x = x ^ (x >> 12)
  x = x ^ (x << 25)
  x = x ^ (x >> 27)
  self.state = x
  self.draws = self.draws + 1UL
  x * 0x2545F4914F6CDD1DUL
}

///|
/// Uniform integer in [0, bound). Returns 0 when bound <= 1.
pub fn SimRng::next_int(self : SimRng, bound : Int) -> Int {
  if bound <= 1 {
    return 0
  }
  let b = bound.to_uint64()
  // Rejection sampling avoids modulo bias across millions of schedules.
  let limit = (0xFFFFFFFFFFFFFFFFUL / b) * b
  for ;; {
    let v = self.next_u64()
    if v < limit {
      return (v % b).to_int()
    }
  }
}

///|
/// Uniform integer in [low, high] inclusive.
pub fn SimRng::next_int_range(self : SimRng, low : Int, high : Int) -> Int {
  if high <= low {
    low
  } else {
    low + self.next_int(high - low + 1)
  }
}

///|
/// Bernoulli trial returning true with probability numerator / denominator.
pub fn SimRng::chance(self : SimRng, numerator : Int, denominator : Int) -> Bool {
  if numerator <= 0 || denominator <= 0 {
    false
  } else if numerator >= denominator {
    true
  } else {
    self.next_int(denominator) < numerator
  }
}

///|
/// Bernoulli trial with basis points (0..10000, where 10000 = 100%).
pub fn SimRng::chance_bps(self : SimRng, bps : Int) -> Bool {
  self.chance(bps, 10000)
}

///|
/// Deterministic Fisher-Yates in-place shuffle.
pub fn[T] SimRng::shuffle(self : SimRng, items : Array[T]) -> Unit {
  let n = items.length()
  if n <= 1 {
    return
  }
  let mut i = n - 1
  while i > 0 {
    let j = self.next_int(i + 1)
    if i != j {
      let tmp = items[i]
      items[i] = items[j]
      items[j] = tmp
    }
    i = i - 1
  }
}

///|
/// Return the total number of PRNG draws performed so far.
pub fn SimRng::draw_count(self : SimRng) -> UInt64 {
  self.draws
}

///|
/// Return the original seed.
pub fn SimRng::original_seed(self : SimRng) -> UInt64 {
  self.seed
}
