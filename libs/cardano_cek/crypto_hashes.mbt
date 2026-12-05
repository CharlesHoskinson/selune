///|
/// Pure MoonBit portable cryptographic hash implementations for UPLC builtins:
/// - BLAKE2b-256 / BLAKE2b-224 (RFC 7693)
/// - SHA3-256 (FIPS 202) & Keccak-256
/// - RIPEMD-160

///|
fn rotr64(x : UInt64, n : Int) -> UInt64 {
  if n == 0 {
    x
  } else {
    (x >> n) | (x << (64 - n))
  }
}

///|
fn rotl64(x : UInt64, n : Int) -> UInt64 {
  if n == 0 {
    x
  } else {
    (x << n) | (x >> (64 - n))
  }
}

///|
fn rotl32(x : UInt, n : Int) -> UInt {
  if n == 0 {
    x
  } else {
    (x << n) | (x >> (32 - n))
  }
}

///|
fn read_u64_le(bs : Bytes, off : Int) -> UInt64 {
  let mut acc = 0UL
  for i = 0; i < 8; i = i + 1 {
    let b = (bs[off + i].to_int() & 0xff).to_uint64()
    acc = acc | (b << (i * 8))
  }
  acc
}

///|
fn write_u64_le(out : Array[Byte], off : Int, v : UInt64) -> Unit {
  for i = 0; i < 8; i = i + 1 {
    out[off + i] = ((v >> (i * 8)) & 0xffUL).to_int().to_byte()
  }
}

///|
fn read_u32_le(bs : Array[Byte], off : Int) -> UInt {
  let b0 = (bs[off].to_int() & 0xff).reinterpret_as_uint()
  let b1 = (bs[off + 1].to_int() & 0xff).reinterpret_as_uint()
  let b2 = (bs[off + 2].to_int() & 0xff).reinterpret_as_uint()
  let b3 = (bs[off + 3].to_int() & 0xff).reinterpret_as_uint()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
let blake2b_iv : Array[UInt64] = [
  0x6a09e667f3bcc908UL, 0xbb67ae8584caa73bUL, 0x3c6ef372fe94f82bUL, 0xa54ff53a5f1d36f1UL,
  0x510e527fade682d1UL, 0x9b05688c2b3e6c1fUL, 0x1f83d9abfb41bd6bUL, 0x5be0cd19137e2179UL,
]

///|
let blake2b_sigma : Array[Array[Int]] = [
  [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15],
  [14, 10, 4, 8, 9, 15, 13, 6, 1, 12, 0, 2, 11, 7, 5, 3],
  [11, 8, 12, 0, 5, 2, 15, 13, 10, 14, 3, 6, 7, 1, 9, 4],
  [7, 9, 3, 1, 13, 12, 11, 14, 2, 6, 5, 10, 4, 0, 15, 8],
  [9, 0, 5, 7, 2, 4, 10, 15, 14, 1, 11, 12, 6, 8, 3, 13],
  [2, 12, 6, 10, 0, 11, 8, 3, 4, 13, 7, 5, 15, 14, 1, 9],
  [12, 5, 1, 15, 14, 13, 4, 10, 0, 7, 6, 3, 9, 2, 8, 11],
  [13, 11, 7, 14, 12, 1, 3, 9, 5, 0, 15, 4, 8, 6, 2, 10],
  [6, 15, 14, 9, 11, 3, 0, 8, 12, 2, 13, 7, 1, 4, 10, 5],
  [10, 2, 8, 4, 7, 6, 1, 5, 15, 11, 9, 14, 3, 12, 13, 0],
  [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15],
  [14, 10, 4, 8, 9, 15, 13, 6, 1, 12, 0, 2, 11, 7, 5, 3],
]

///|
fn blake2b_g(
  v : Array[UInt64],
  a : Int,
  b : Int,
  c : Int,
  d : Int,
  x : UInt64,
  y : UInt64,
) -> Unit {
  v[a] = v[a] + v[b] + x
  v[d] = rotr64(v[d] ^ v[a], 32)
  v[c] = v[c] + v[d]
  v[b] = rotr64(v[b] ^ v[c], 24)
  v[a] = v[a] + v[b] + y
  v[d] = rotr64(v[d] ^ v[a], 16)
  v[c] = v[c] + v[d]
  v[b] = rotr64(v[b] ^ v[c], 63)
}

///|
fn blake2b_compress(
  h : Array[UInt64],
  block : Bytes,
  offset : Int,
  t_low : UInt64,
  t_high : UInt64,
  is_last : Bool,
) -> Unit {
  let m = Array::makei(16, fn(i) { read_u64_le(block, offset + i * 8) })
  let v = Array::make(16, 0UL)
  for i = 0; i < 8; i = i + 1 {
    v[i] = h[i]
    v[i + 8] = blake2b_iv[i]
  }
  v[12] = v[12] ^ t_low
  v[13] = v[13] ^ t_high
  if is_last {
    v[14] = v[14] ^ 0xffffffffffffffffUL
  }
  for r = 0; r < 12; r = r + 1 {
    let s = blake2b_sigma[r]
    blake2b_g(v, 0, 4, 8, 12, m[s[0]], m[s[1]])
    blake2b_g(v, 1, 5, 9, 13, m[s[2]], m[s[3]])
    blake2b_g(v, 2, 6, 10, 14, m[s[4]], m[s[5]])
    blake2b_g(v, 3, 7, 11, 15, m[s[6]], m[s[7]])
    blake2b_g(v, 0, 5, 10, 15, m[s[8]], m[s[9]])
    blake2b_g(v, 1, 6, 11, 12, m[s[10]], m[s[11]])
    blake2b_g(v, 2, 7, 8, 13, m[s[12]], m[s[13]])
    blake2b_g(v, 3, 4, 9, 14, m[s[14]], m[s[15]])
  }
  for i = 0; i < 8; i = i + 1 {
    h[i] = h[i] ^ v[i] ^ v[i + 8]
  }
}

///|
fn blake2b_hash(data : Bytes, out_len : Int) -> Bytes {
  let h = Array::makei(8, fn(i) { blake2b_iv[i] })
  h[0] = h[0] ^ (0x01010000UL | out_len.to_uint64())
  let len = data.length()
  let mut off = 0
  let mut t_low = 0UL
  let mut t_high = 0UL
  while len - off > 128 {
    let next_t = t_low + 128UL
    if next_t < t_low {
      t_high = t_high + 1UL
    }
    t_low = next_t
    blake2b_compress(h, data, off, t_low, t_high, false)
    off = off + 128
  }
  let rem = len - off
  let last_block_arr = Array::make(128, (0).to_byte())
  for i = 0; i < rem; i = i + 1 {
    last_block_arr[i] = data[off + i]
  }
  let final_add = rem.to_uint64()
  let next_t = t_low + final_add
  if next_t < t_low {
    t_high = t_high + 1UL
  }
  t_low = next_t
  blake2b_compress(h, Bytes::from_array(last_block_arr), 0, t_low, t_high, true)
  let raw = Array::make(64, (0).to_byte())
  for i = 0; i < 8; i = i + 1 {
    write_u64_le(raw, i * 8, h[i])
  }
  Bytes::from_array(Array::makei(out_len, fn(i) { raw[i] }))
}

///|
pub fn blake2b_256(data : Bytes) -> Bytes {
  blake2b_hash(data, 32)
}

///|
pub fn blake2b_224(data : Bytes) -> Bytes {
  blake2b_hash(data, 28)
}

///|
let keccak_rc : Array[UInt64] = [
  0x0000000000000001UL, 0x0000000000008082UL, 0x800000000000808aUL, 0x8000000080008000UL,
  0x000000000000808bUL, 0x0000000080000001UL, 0x8000000080008081UL, 0x8000000000008009UL,
  0x000000000000008aUL, 0x0000000000000088UL, 0x0000000080008009UL, 0x000000008000000aUL,
  0x000000008000808bUL, 0x800000000000008bUL, 0x8000000000008089UL, 0x8000000000008003UL,
  0x8000000000008002UL, 0x8000000000000080UL, 0x000000000000800aUL, 0x800000008000000aUL,
  0x8000000080008081UL, 0x8000000000008080UL, 0x0000000080000001UL, 0x8000000080008008UL,
]

///|
let keccak_rotc : Array[Int] = [
  1, 3, 6, 10, 15, 21, 28, 36, 45, 55, 2, 14, 27, 41, 56, 8, 25, 43, 62, 18, 39,
  61, 20, 44,
]

///|
let keccak_piln : Array[Int] = [
  10, 7, 11, 17, 18, 3, 5, 16, 8, 21, 24, 4, 15, 23, 19, 13, 12, 2, 20, 14, 22, 9,
  6, 1,
]

///|
fn keccak_f1600(st : Array[UInt64]) -> Unit {
  let bc = Array::make(5, 0UL)
  for r = 0; r < 24; r = r + 1 {
    for i = 0; i < 5; i = i + 1 {
      bc[i] = st[i] ^ st[i + 5] ^ st[i + 10] ^ st[i + 15] ^ st[i + 20]
    }
    for i = 0; i < 5; i = i + 1 {
      let t = bc[(i + 4) % 5] ^ rotl64(bc[(i + 1) % 5], 1)
      for j = 0; j < 25; j = j + 5 {
        st[j + i] = st[j + i] ^ t
      }
    }
    let mut t = st[1]
    for i = 0; i < 24; i = i + 1 {
      let j = keccak_piln[i]
      bc[0] = st[j]
      st[j] = rotl64(t, keccak_rotc[i])
      t = bc[0]
    }
    for j = 0; j < 25; j = j + 5 {
      for i = 0; i < 5; i = i + 1 {
        bc[i] = st[j + i]
      }
      for i = 0; i < 5; i = i + 1 {
        st[j + i] = bc[i] ^ ((bc[(i + 1) % 5] ^ 0xffffffffffffffffUL) & bc[(i + 2) % 5])
      }
    }
    st[0] = st[0] ^ keccak_rc[r]
  }
}

///|
fn keccak_sponge_256(data : Bytes, pad_byte : Int) -> Bytes {
  let rate = 136
  let st = Array::make(25, 0UL)
  let len = data.length()
  let mut off = 0
  while len - off >= rate {
    for i = 0; i < 17; i = i + 1 {
      st[i] = st[i] ^ read_u64_le(data, off + i * 8)
    }
    keccak_f1600(st)
    off = off + rate
  }
  let rem = len - off
  let tail = Array::make(rate, (0).to_byte())
  for i = 0; i < rem; i = i + 1 {
    tail[i] = data[off + i]
  }
  tail[rem] = (tail[rem].to_int() ^ pad_byte).to_byte()
  tail[rate - 1] = ((tail[rate - 1].to_int() & 0xff) ^ 0x80).to_byte()
  let tail_bytes = Bytes::from_array(tail)
  for i = 0; i < 17; i = i + 1 {
    st[i] = st[i] ^ read_u64_le(tail_bytes, i * 8)
  }
  keccak_f1600(st)
  let out = Array::make(32, (0).to_byte())
  for i = 0; i < 4; i = i + 1 {
    write_u64_le(out, i * 8, st[i])
  }
  Bytes::from_array(out)
}

///|
pub fn sha3_256(data : Bytes) -> Bytes {
  keccak_sponge_256(data, 0x06)
}

///|
pub fn keccak_256(data : Bytes) -> Bytes {
  keccak_sponge_256(data, 0x01)
}

///|
let ripemd_left_r : Array[Int] = [
  0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15,
  7, 4, 13, 1, 10, 6, 15, 3, 12, 0, 9, 5, 2, 14, 11, 8,
  3, 10, 14, 4, 9, 15, 8, 1, 2, 7, 0, 6, 13, 11, 5, 12,
  1, 9, 11, 10, 0, 8, 12, 4, 13, 3, 7, 15, 14, 5, 6, 2,
  4, 0, 5, 9, 7, 12, 2, 10, 14, 1, 3, 8, 11, 6, 15, 13,
]

///|
let ripemd_left_s : Array[Int] = [
  11, 14, 15, 12, 5, 8, 7, 9, 11, 13, 14, 15, 6, 7, 9, 8,
  7, 6, 8, 13, 11, 9, 7, 15, 7, 12, 15, 9, 11, 7, 13, 12,
  11, 13, 6, 7, 14, 9, 13, 15, 14, 8, 13, 6, 5, 12, 7, 5,
  11, 12, 14, 15, 14, 15, 9, 8, 9, 14, 5, 6, 8, 6, 5, 12,
  9, 15, 5, 11, 6, 8, 13, 12, 5, 12, 13, 14, 11, 8, 5, 6,
]

///|
let ripemd_right_r : Array[Int] = [
  5, 14, 7, 0, 9, 2, 11, 4, 13, 6, 15, 8, 1, 10, 3, 12,
  6, 11, 3, 7, 0, 13, 5, 10, 14, 15, 8, 12, 4, 9, 1, 2,
  15, 5, 1, 3, 7, 14, 6, 9, 11, 8, 12, 2, 10, 0, 4, 13,
  8, 6, 4, 1, 3, 11, 15, 0, 5, 12, 2, 13, 9, 7, 10, 14,
  12, 15, 10, 4, 1, 5, 8, 7, 6, 2, 13, 14, 0, 3, 9, 11,
]

///|
let ripemd_right_s : Array[Int] = [
  8, 9, 9, 11, 13, 15, 15, 5, 7, 7, 8, 11, 14, 14, 12, 6,
  9, 13, 15, 7, 12, 8, 9, 11, 7, 7, 12, 7, 6, 15, 13, 11,
  9, 7, 15, 11, 8, 6, 6, 14, 12, 13, 5, 14, 13, 13, 7, 5,
  15, 5, 8, 11, 14, 14, 6, 14, 6, 9, 12, 9, 12, 5, 15, 8,
  8, 5, 12, 9, 12, 5, 14, 6, 8, 13, 6, 5, 15, 13, 11, 11,
]

///|
let ripemd_left_k : Array[UInt] = [
  0x00000000U, 0x5A827999U, 0x6ED9EBA1U, 0x8F1BBCDCU, 0xA953FD4EU,
]

///|
let ripemd_right_k : Array[UInt] = [
  0x50A28BE6U, 0x5C4DD124U, 0x6D703EF3U, 0x7A6D76E9U, 0x00000000U,
]

///|
fn ripemd_f(round_group : Int, b : UInt, c : UInt, d : UInt) -> UInt {
  match round_group {
    0 => b ^ c ^ d
    1 => (b & c) | (b.lnot() & d)
    2 => (b | c.lnot()) ^ d
    3 => (b & d) | (c & d.lnot())
    _ => b ^ (c | d.lnot())
  }
}

///|
fn ripemd_process_block(state : Array[UInt], block : Array[Byte]) -> Unit {
  let x = Array::makei(16, fn(i) { read_u32_le(block, i * 4) })
  let mut al = state[0]
  let mut bl = state[1]
  let mut cl = state[2]
  let mut dl = state[3]
  let mut el = state[4]
  let mut ar = state[0]
  let mut br = state[1]
  let mut cr = state[2]
  let mut dr = state[3]
  let mut er = state[4]
  for j = 0; j < 80; j = j + 1 {
    let grp = j / 16
    let tl = rotl32(
        al + ripemd_f(grp, bl, cl, dl) + x[ripemd_left_r[j]] + ripemd_left_k[grp],
        ripemd_left_s[j],
      ) +
      el
    al = el
    el = dl
    dl = rotl32(cl, 10)
    cl = bl
    bl = tl
    let rgrp = 4 - grp
    let tr = rotl32(
        ar + ripemd_f(rgrp, br, cr, dr) + x[ripemd_right_r[j]] + ripemd_right_k[grp],
        ripemd_right_s[j],
      ) +
      er
    ar = er
    er = dr
    dr = rotl32(cr, 10)
    cr = br
    br = tr
  }
  let t = state[1] + cl + dr
  state[1] = state[2] + dl + er
  state[2] = state[3] + el + ar
  state[3] = state[4] + al + br
  state[4] = state[0] + bl + cr
  state[0] = t
}

///|
pub fn ripemd_160(data : Bytes) -> Bytes {
  let state : Array[UInt] = [
    0x67452301U, 0xEFCDAB89U, 0x98BADCFEU, 0x10325476U, 0xC3D2E1F0U,
  ]
  let len = data.length()
  let mut off = 0
  let block = Array::make(64, (0).to_byte())
  while len - off >= 64 {
    for i = 0; i < 64; i = i + 1 {
      block[i] = data[off + i]
    }
    ripemd_process_block(state, block)
    off = off + 64
  }
  let rem = len - off
  let tail = Array::make(64, (0).to_byte())
  for i = 0; i < rem; i = i + 1 {
    tail[i] = data[off + i]
  }
  tail[rem] = (0x80).to_byte()
  if rem >= 56 {
    ripemd_process_block(state, tail)
    for i = 0; i < 64; i = i + 1 {
      tail[i] = (0).to_byte()
    }
  }
  let total_bits = len.to_uint64() * 8UL
  write_u64_le(tail, 56, total_bits)
  ripemd_process_block(state, tail)
  let out = Array::make(20, (0).to_byte())
  for i = 0; i < 5; i = i + 1 {
    let w = state[i]
    out[i * 4] = (w & 0xffU).reinterpret_as_int().to_byte()
    out[i * 4 + 1] = ((w >> 8) & 0xffU).reinterpret_as_int().to_byte()
    out[i * 4 + 2] = ((w >> 16) & 0xffU).reinterpret_as_int().to_byte()
    out[i * 4 + 3] = ((w >> 24) & 0xffU).reinterpret_as_int().to_byte()
  }
  Bytes::from_array(out)
}
