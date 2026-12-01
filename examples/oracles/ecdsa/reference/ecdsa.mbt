///|
/// Textbook RFC 6979 §3.2 deterministic nonce generation (HMAC-SHA-256),
/// ECDSA sign & verify (`AllowHighS` / `StrictLowS`), algebraic nonce-reuse
/// private-key recovery (including `±s` low-S trap), and prehashed existential
/// forgery demonstration (`CRYPTO-Q3`).

///|
/// Verification S-value policy.
#derive(Eq, Debug)
pub(all) enum SignaturePolicy {
  AllowHighS
  StrictLowS
}

///|
/// Signing errors when an explicit nonce or key is invalid or hits `r = 0` / `s = 0`.
#derive(Eq, Debug)
pub(all) enum SignError {
  InvalidPrivateKey
  InvalidNonce
  ZeroR
  ZeroS
  RetryBudgetExceeded
}

///|
/// Detailed output of a textbook ECDSA signature operation.
#derive(Eq, Debug)
pub(all) struct RefSignature {
  r : BigInt
  s : BigInt
  s_rfc6979 : BigInt
  s_low : BigInt
  s_high : BigInt
  was_high_s : Bool
  k : BigInt
  rx : BigInt
  ry : BigInt
  retry_idx : Int
  drbg_rejected_candidates : Int
}

///|
/// RFC 6979 §2.3.2 `bits2int`: convert octet string to integer, truncating to leftmost `qlen` bits if `blen > qlen`.
pub fn bits2int(octets : Bytes, qlen : Int) -> BigInt {
  let blen = octets.length() * 8
  let v = bytes_to_bigint_be(octets)
  if blen > qlen {
    v >> (blen - qlen)
  } else {
    v
  }
}

///|
/// RFC 6979 §2.3.3 `int2octets`: fixed-length big-endian encoding in `rlen` octets.
pub fn int2octets(x : BigInt, rlen : Int) -> Bytes {
  bigint_to_bytes_be(x, rlen)
}

///|
/// RFC 6979 §2.3.4 `bits2octets`: convert hash octets into `z1 mod q` encoded in `rlen` octets.
pub fn bits2octets(
  octets : Bytes,
  q : BigInt,
  qlen : Int,
  rlen : Int,
) -> Bytes {
  let z1 = bits2int(octets, qlen)
  let z2 = if z1 >= q { z1 - q } else { z1 }
  int2octets(z2, rlen)
}

///|
/// Derive ECDSA message integer `z` from hash bytes `h1` using RFC 6979 `bits2int` + single reduction if `>= n`.
pub fn hash_to_z(curve : RefCurve, h1 : Bytes) -> BigInt {
  let z1 = bits2int(h1, curve.qlen_bits)
  if z1 >= curve.n {
    z1 - curve.n
  } else {
    z1
  }
}

///|
/// RFC 6979 §3.2 HMAC-SHA-256 deterministic nonce derivation returning `(k, rejected_candidates)`.
/// Works identically for 256-bit curves (`qlen = 256, rlen = 32`) AND the toy curve (`qlen = 7, rlen = 1`).
/// `retry_idx = 0` returns the first in-range `k ∈ [1, n - 1]`; `retry_idx > 0` skips earlier accepted
/// candidates (used when an accepted candidate hit `r = 0` or `s = 0`).
pub fn derive_k_ref_with_stats(
  curve : RefCurve,
  priv_d : BigInt,
  h1 : Bytes,
  retry_idx : Int,
) -> (BigInt, Int) {
  if priv_d < 1N || priv_d >= curve.n || retry_idx < 0 {
    abort("derive_k_ref requires 1 <= priv_d < n and retry_idx >= 0")
  }
  let bx = concat_bytes([
    int2octets(priv_d, curve.rlen_bytes),
    bits2octets(h1, curve.n, curve.qlen_bits, curve.rlen_bytes),
  ])
  let mut v = Bytes::from_array(FixedArray::make(32, b'\x01'))
  let mut k_hmac = Bytes::from_array(FixedArray::make(32, b'\x00'))

  // Step d-g
  k_hmac = hmac_sha256(k_hmac, concat_bytes([v, b"\x00", bx]))
  v = hmac_sha256(k_hmac, v)
  k_hmac = hmac_sha256(k_hmac, concat_bytes([v, b"\x01", bx]))
  v = hmac_sha256(k_hmac, v)

  // Step h
  let mut accepted = 0
  let mut rejected = 0
  for ;; {
    let t_chunks : Array[Bytes] = []
    let mut t_len = 0
    while t_len < curve.rlen_bytes {
      v = hmac_sha256(k_hmac, v)
      t_chunks.push(v)
      t_len = t_len + v.length()
    }
    let t_bytes = concat_bytes(t_chunks)
    let cand = bits2int(t_bytes, curve.qlen_bits)
    if cand >= 1N && cand < curve.n {
      if accepted == retry_idx {
        return (cand, rejected)
      }
      accepted = accepted + 1
    } else {
      rejected = rejected + 1
    }
    k_hmac = hmac_sha256(k_hmac, concat_bytes([v, b"\x00"]))
    v = hmac_sha256(k_hmac, v)
  }
}

///|
/// Textbook RFC 6979 §3.2 deterministic nonce `k` (HMAC-SHA-256).
pub fn derive_k_ref(
  curve : RefCurve,
  priv_d : BigInt,
  h1 : Bytes,
  retry_idx : Int,
) -> BigInt {
  let (k, _) = derive_k_ref_with_stats(curve, priv_d, h1, retry_idx)
  k
}

///|
/// Textbook ECDSA signing with an explicit nonce `k` and integer message digest `z`.
/// Used both by `sign_ref` and by deterministic adversarial/toy tests (including reachable `s = 0`).
pub fn sign_with_k_ref(
  curve : RefCurve,
  priv_d : BigInt,
  z : BigInt,
  k : BigInt,
  normalize_low_s : Bool,
) -> Result[RefSignature, SignError] {
  if priv_d < 1N || priv_d >= curve.n {
    return Err(InvalidPrivateKey)
  }
  if k < 1N || k >= curve.n {
    return Err(InvalidNonce)
  }
  let (rx, ry) = match scalar_mul_affine(curve, k, curve.generator()) {
    Infinity => return Err(ZeroR)
    Affine(x, y) => (x, y)
  }
  let r = mod_pos(rx, curve.n)
  if r == 0N {
    return Err(ZeroR)
  }
  let k_inv = match mod_inv(k, curve.n) {
    None => return Err(InvalidNonce)
    Some(v) => v
  }
  let z_mod = mod_pos(z, curve.n)
  let s_raw = mod_pos(k_inv * (z_mod + r * priv_d), curve.n)
  if s_raw == 0N {
    return Err(ZeroS)
  }
  let was_high_s = s_raw > curve.half_n
  let s_low = if was_high_s { curve.n - s_raw } else { s_raw }
  let s_high = if was_high_s { s_raw } else { curve.n - s_raw }
  let s = if normalize_low_s { s_low } else { s_raw }
  Ok({
    r,
    s,
    s_rfc6979: s_raw,
    s_low,
    s_high,
    was_high_s,
    k,
    rx,
    ry,
    retry_idx: 0,
    drbg_rejected_candidates: 0,
  })
}

///|
/// Textbook RFC 6979 deterministic ECDSA signing over a 32-byte SHA-256 hash `h1`.
/// Returns both raw RFC 6979 `s_rfc6979` and low-S normalized `s_low`, setting `s` per `normalize_low_s`.
pub fn sign_ref(
  curve : RefCurve,
  priv_d : BigInt,
  h1 : Bytes,
  normalize_low_s : Bool,
) -> Result[RefSignature, SignError] {
  if priv_d < 1N || priv_d >= curve.n {
    return Err(InvalidPrivateKey)
  }
  let z = hash_to_z(curve, h1)
  for retry_idx = 0; retry_idx < 64; retry_idx = retry_idx + 1 {
    let (k, rejected) = derive_k_ref_with_stats(curve, priv_d, h1, retry_idx)
    match sign_with_k_ref(curve, priv_d, z, k, normalize_low_s) {
      Ok(sig) =>
        return Ok({ ..sig, retry_idx, drbg_rejected_candidates: rejected })
      Err(ZeroR) | Err(ZeroS) => continue
      Err(e) => return Err(e)
    }
  }
  Err(RetryBudgetExceeded)
}

///|
/// Textbook ECDSA verification over an explicit integer digest `z` (`ALG-Q2`, `ALG-Q5`).
/// Checks `Q` finite on-curve, `1 <= r < n`, `1 <= s < n`, optional `s <= half_n` (`StrictLowS`),
/// computes `R = [u1]G + [u2]Q`, rejects `R == 𝒪`, and checks `x_R mod n == r`.
pub fn verify_z_ref(
  curve : RefCurve,
  pub_q : RefPoint,
  z : BigInt,
  r : BigInt,
  s : BigInt,
  policy : SignaturePolicy,
) -> Bool {
  if pub_q == Infinity || !is_on_curve(curve, pub_q) {
    return false
  }
  if r < 1N || r >= curve.n || s < 1N || s >= curve.n {
    return false
  }
  if policy == StrictLowS && s > curve.half_n {
    return false
  }
  let w = match mod_inv(s, curve.n) {
    None => return false
    Some(v) => v
  }
  let z_mod = mod_pos(z, curve.n)
  let u1 = mod_pos(z_mod * w, curve.n)
  let u2 = mod_pos(r * w, curve.n)
  let p1 = scalar_mul_affine(curve, u1, curve.generator())
  let p2 = scalar_mul_affine(curve, u2, pub_q)
  match add_affine(curve, p1, p2) {
    Infinity => false
    Affine(rx, _ry) => mod_pos(rx, curve.n) == r
  }
}

///|
/// Textbook ECDSA verification over a 32-byte hash `h1` (applying RFC 6979 `bits2int` first).
pub fn verify_hash_ref(
  curve : RefCurve,
  pub_q : RefPoint,
  h1 : Bytes,
  r : BigInt,
  s : BigInt,
  policy : SignaturePolicy,
) -> Bool {
  verify_z_ref(curve, pub_q, hash_to_z(curve, h1), r, s, policy)
}

///|
/// Two-line algebraic ECDSA private-key recovery from nonce reuse `(r, s1)` on `z1` and `(r, s2)` on `z2`.
/// Returns `(k, d)` candidate pairs for BOTH same-sign (`s1 - s2`, raw RFC 6979) and opposite-sign
/// (`s1 + s2`, handling the low-S normalization trap where one signature negated `s` to `n - s`!).
pub fn recover_priv_from_nonce_reuse(
  n : BigInt,
  z1 : BigInt,
  z2 : BigInt,
  r : BigInt,
  s1 : BigInt,
  s2 : BigInt,
) -> Array[(BigInt, BigInt)] {
  let out : Array[(BigInt, BigInt)] = []
  let r_inv = match mod_inv(r, n) {
    None => return out
    Some(v) => v
  }
  let dz = mod_pos(z1 - z2, n)
  for s2_signed in [mod_pos(s2, n), mod_pos(-s2, n)] {
    let ds = mod_pos(s1 - s2_signed, n)
    match mod_inv(ds, n) {
      None => ()
      Some(ds_inv) => {
        let k = mod_pos(dz * ds_inv, n)
        let d = mod_pos((s1 * k - z1) * r_inv, n)
        out.push((k, d))
      }
    }
  }
  out
}

///|
/// Recover the exact verified `(k, d)` from nonce reuse by checking `[d]G == pub_q` and `x([k]G) mod n == r`
/// across both `+s` and `-s` (low-S trap) candidates.
pub fn recover_verified_priv_from_nonce_reuse(
  curve : RefCurve,
  pub_q : RefPoint,
  z1 : BigInt,
  z2 : BigInt,
  r : BigInt,
  s1 : BigInt,
  s2 : BigInt,
) -> (BigInt, BigInt)? {
  for cand in recover_priv_from_nonce_reuse(curve.n, z1, z2, r, s1, s2) {
    let (k_cand, d_cand) = cand
    if d_cand >= 1N &&
      d_cand < curve.n &&
      scalar_mul_affine(curve, d_cand, curve.generator()) == pub_q {
      // If `k_cand` came from negated `s1`, normalize to `k` or `n - k` whose x-coord matches `r`.
      let k_final = match
        scalar_mul_affine(curve, k_cand, curve.generator()) {
        Affine(rx, _) =>
          if mod_pos(rx, curve.n) == r {
            k_cand
          } else {
            mod_pos(-k_cand, curve.n)
          }
        Infinity => mod_pos(-k_cand, curve.n)
      }
      return Some((k_final, d_cand))
    }
  }
  None
}

///|
/// Textbook prehashed ECDSA existential forgery (`CRYPTO-Q3`):
/// Given ONLY a public key `Q` (NO private key!) and arbitrary nonzero `a, b mod n`,
/// constructs `(z, r, s)` that verifies as a VALID signature under `verify_z_ref` (both
/// `AllowHighS` and, when `normalize_low_s = true`, even `StrictLowS`!).
/// Demonstrates why CIP-49 / Selune script authors MUST hash messages before verification.
pub fn forge_prehashed_ecdsa(
  curve : RefCurve,
  pub_q : RefPoint,
  a : BigInt,
  b : BigInt,
  normalize_low_s? : Bool = true,
) -> (BigInt, BigInt, BigInt)? {
  if pub_q == Infinity || !is_on_curve(curve, pub_q) {
    return None
  }
  let a_mod = mod_pos(a, curve.n)
  let b_mod = mod_pos(b, curve.n)
  let b_inv = match mod_inv(b_mod, curve.n) {
    None => return None
    Some(v) => v
  }
  let r_pt = add_affine(
    curve,
    scalar_mul_affine(curve, a_mod, curve.generator()),
    scalar_mul_affine(curve, b_mod, pub_q),
  )
  let rx = match r_pt {
    Infinity => return None
    Affine(x, _y) => x
  }
  let r = mod_pos(rx, curve.n)
  if r == 0N {
    return None
  }
  let s_raw = mod_pos(r * b_inv, curve.n)
  if s_raw == 0N {
    return None
  }
  let z = mod_pos(a_mod * s_raw, curve.n)
  let s = if normalize_low_s && s_raw > curve.half_n {
    // Negating both (a, b) -> (-a, -b) gives R' = -R (same x -> same r), s' = n - s, z' = (-a)*(-s) = z!
    curve.n - s_raw
  } else {
    s_raw
  }
  Some((z, r, s))
}
