///|
/// Silverfire v1.0.0 Non-Crypto Reference Kernel (`examples/silverfire-noncrypto`):
/// Deterministic bounded Adler-16 rolling checksum (prime modulus `251`) and
/// saturating counter arithmetic with zero cryptographic or external registry
/// dependencies (`Q14-06`, `Q14-08`, `Q14-10`).
///
/// Every kernel transition function carries `where { proof_require, proof_ensure }`
/// contracts verified by dual-prelude `moon prove` in BOTH default math-int AND
/// `prelude_proof_machine_int`.

///|
pub const ADLER16_MOD : Int = 251

///|
/// Branchless/branch-minimal modular reduction modulo 251 for sums in `[0, 506]`.
/// Since `506 < 3 * 251 = 753`, at most two subtractions normalize `x` into `[0, 250]`.
pub fn adler16_reduce(x : Int) -> Int where {
  proof_require: valid_unreduced_sum(x),
  proof_ensure: res => valid_adler16_lane(res) &&
    ((x < 251 && res == x) ||
    (251 <= x && x < 502 && res == x - 251) ||
    (502 <= x && res == x - 502)),
} {
  if x >= 502 {
    x - 502
  } else if x >= 251 {
    x - 251
  } else {
    x
  }
}

///|
/// Single straight-line Adler-16 rolling checksum step matching the Stage 5
/// EasyCrypt functional specification (`stage5/bounded_checksum_spec.ec`).
pub fn adler16_step(s1 : Int, s2 : Int, byte_val : Int) -> (Int, Int) where {
  proof_require: valid_adler16_lane(s1) &&
    valid_adler16_lane(s2) &&
    valid_byte_val(byte_val),
  proof_ensure: res => match res {
    (n1, n2) => valid_adler16_lane(n1) && valid_adler16_lane(n2)
  },
} {
  let raw1 = s1 + byte_val
  let n1 = adler16_reduce(raw1)
  let raw2 = s2 + n1
  let n2 = adler16_reduce(raw2)
  (n1, n2)
}

///|
/// Pack canonical `(s1, s2)` Adler-16 lanes (`0 <= s1, s2 < 251`) into a
/// non-negative 16-bit checksum `s2 * 256 + s1`.
pub fn adler16_pack(s1 : Int, s2 : Int) -> Int where {
  proof_require: valid_adler16_lane(s1) && valid_adler16_lane(s2),
  proof_ensure: res => valid_adler16_packed(res) && res == s2 * 256 + s1,
} {
  s2 * 256 + s1
}

///|
/// Single-step packed bounded checksum transition for an unpacked pair `(s1, s2)`
/// returning the updated packed 16-bit checksum.
pub fn bounded_checksum_step(s1 : Int, s2 : Int, byte_val : Int) -> Int where {
  proof_require: valid_adler16_lane(s1) &&
    valid_adler16_lane(s2) &&
    valid_byte_val(byte_val),
  proof_ensure: res => valid_adler16_packed(res),
} {
  let (n1, n2) = adler16_step(s1, s2, byte_val)
  adler16_pack(n1, n2)
}

///|
/// Saturating non-negative bounded counter increment (`0 <= cur <= cap`).
pub fn saturating_counter_add(cur : Int, delta : Int, cap : Int) -> Int where {
  proof_require: valid_bounded_counter(cur, cap) &&
    0 <= delta &&
    delta <= 1000000000,
  proof_ensure: res => valid_bounded_counter(res, cap) &&
    res >= cur &&
    ((delta <= cap - cur && res == cur + delta) ||
    (delta > cap - cur && res == cap)),
} {
  let room = cap - cur
  if delta > room {
    cap
  } else {
    cur + delta
  }
}

///|
/// Clamp any signed byte-like integer into `[0, 255]` for safe feeding into `adler16_step`.
pub fn clamp_byte(v : Int) -> Int where {
  proof_ensure: res => valid_byte_val(res) &&
    ((v < 0 && res == 0) || (v > 255 && res == 255) || (0 <= v && v <= 255 && res == v)),
} {
  if v < 0 {
    0
  } else if v > 255 {
    255
  } else {
    v
  }
}

///|
/// Compute the deterministic bounded Adler-16 rolling checksum over a sequence
/// of byte values (each clamped to `[0, 255]`), starting from canonical seed `(1, 0)`.
pub fn bounded_checksum(data : Array[Int]) -> Int {
  let mut s1 = 1
  let mut s2 = 0
  for v in data {
    let b = clamp_byte(v)
    let (n1, n2) = adler16_step(s1, s2, b)
    s1 = n1
    s2 = n2
  }
  adler16_pack(s1, s2)
}

///|
/// Stateful non-crypto rolling checksum accumulator built atop the proved kernel.
#derive(Eq, Debug)
pub struct ChecksumAcc {
  s1 : Int
  s2 : Int
  count : Int
}

///|
pub fn ChecksumAcc::new() -> ChecksumAcc {
  { s1: 1, s2: 0, count: 0 }
}

///|
pub fn ChecksumAcc::feed_byte(self : ChecksumAcc, byte_val : Int) -> ChecksumAcc {
  let safe_s1 = if self.s1 >= 0 && self.s1 < ADLER16_MOD { self.s1 } else { 1 }
  let safe_s2 = if self.s2 >= 0 && self.s2 < ADLER16_MOD { self.s2 } else { 0 }
  let b = clamp_byte(byte_val)
  let (n1, n2) = adler16_step(safe_s1, safe_s2, b)
  let next_count = if self.count >= 0 && self.count <= 1000000000 {
    saturating_counter_add(self.count, 1, 1000000000)
  } else {
    1000000000
  }
  { s1: n1, s2: n2, count: next_count }
}

///|
pub fn ChecksumAcc::digest(self : ChecksumAcc) -> Int {
  let safe_s1 = if self.s1 >= 0 && self.s1 < ADLER16_MOD { self.s1 } else { 1 }
  let safe_s2 = if self.s2 >= 0 && self.s2 < ADLER16_MOD { self.s2 } else { 0 }
  adler16_pack(safe_s1, safe_s2)
}
