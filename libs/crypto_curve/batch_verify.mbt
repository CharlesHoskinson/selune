///|
/// Portable 4-target public batch verification helpers for `secp256k1` ECDSA,
/// NIST `P-256` ECDSA (Montgomery batch `s_i^-1 mod n`), and BIP-340 Schnorr (`R9`).
/// Strictly verify-only: ZERO secret, CT, comb, vault, or signing references.
/// Uses strictly opaque typed inputs (`Array[(...)]`, ZERO raw `FixedArray`
/// parameters and ZERO `.unsafe_get`/`.unsafe_set` calls; `WD-CAG-004 == 0`).

///|
/// Portable 4-target Montgomery batch ECDSA verification over `secp256k1`.
/// All lanes must have `r` and `s` pre-validated as `NonZeroScalarSecp256k1`
/// (`1 <= r, s < n`) up front. Computes all `s_i^-1 mod n` with ONE scalar
/// inversion (`inv_public`) + `3*(k-1)` modular multiplications, then verifies
/// each lane independently with exact canonical per-index `VerifyXOutcome`.
pub fn batch_verify_ecdsa_secp256k1(
  lanes : Array[
    (
      AffinePointSecp256k1,
      @field.FnSecp256k1,
      @field.NonZeroScalarSecp256k1,
      @field.NonZeroScalarSecp256k1,
    ),
  ],
) -> Array[VerifyXOutcome] {
  let k = lanes.length()
  if k == 0 {
    return []
  }
  let prefix : Array[@field.FnSecp256k1] = Array(capacity=k)
  let mut acc = lanes[0].3.to_fn()
  prefix.push(acc)
  for i = 1; i < k; i = i + 1 {
    acc = acc.mul(lanes[i].3.to_fn())
    prefix.push(acc)
  }
  let mut inv_acc = match prefix[k - 1].to_nonzero() {
    Some(nz) => nz.inv_public().to_fn()
    None =>
      // Unreachable over prime order n when every s_i is nonzero; fail closed per-lane.
      return Array::make(k, Mismatch)
  }
  let s_inv : Array[@field.FnSecp256k1] = Array::make(
    k,
    @field.FnSecp256k1::zero(),
  )
  for j = k - 1; j >= 1; j = j - 1 {
    s_inv[j] = inv_acc.mul(prefix[j - 1])
    inv_acc = inv_acc.mul(lanes[j].3.to_fn())
  }
  s_inv[0] = inv_acc

  let out : Array[VerifyXOutcome] = Array(capacity=k)
  for i = 0; i < k; i = i + 1 {
    let (q, z, r_nz, _s_nz) = lanes[i]
    let w = s_inv[i]
    let u1 = z.mul(w)
    let u2 = r_nz.to_fn().mul(w)
    out.push(verify_x_matches_r_secp256k1(u1, u2, q, r_nz))
  }
  out
}

///|
/// Portable 4-target Montgomery batch ECDSA verification over NIST `P-256`.
/// All lanes must have `r` and `s` pre-validated as `NonZeroScalarP256`
/// (`1 <= r, s < n`) up front. Computes all `s_i^-1 mod n` with ONE scalar
/// inversion (`inv_public`) + `3*(k-1)` modular multiplications, then verifies
/// each lane independently with exact canonical per-index `VerifyXOutcome`.
pub fn batch_verify_ecdsa_p256(
  lanes : Array[
    (
      AffinePointP256,
      @field.FnP256,
      @field.NonZeroScalarP256,
      @field.NonZeroScalarP256,
    ),
  ],
) -> Array[VerifyXOutcome] {
  let k = lanes.length()
  if k == 0 {
    return []
  }
  let prefix : Array[@field.FnP256] = Array(capacity=k)
  let mut acc = lanes[0].3.to_fn()
  prefix.push(acc)
  for i = 1; i < k; i = i + 1 {
    acc = acc.mul(lanes[i].3.to_fn())
    prefix.push(acc)
  }
  let mut inv_acc = match prefix[k - 1].to_nonzero() {
    Some(nz) => nz.inv_public().to_fn()
    None => return Array::make(k, Mismatch)
  }
  let s_inv : Array[@field.FnP256] = Array::make(k, @field.FnP256::zero())
  for j = k - 1; j >= 1; j = j - 1 {
    s_inv[j] = inv_acc.mul(prefix[j - 1])
    inv_acc = inv_acc.mul(lanes[j].3.to_fn())
  }
  s_inv[0] = inv_acc

  let out : Array[VerifyXOutcome] = Array(capacity=k)
  for i = 0; i < k; i = i + 1 {
    let (q, z, r_nz, _s_nz) = lanes[i]
    let w = s_inv[i]
    let u1 = z.mul(w)
    let u2 = r_nz.to_fn().mul(w)
    out.push(verify_x_matches_r_p256(u1, u2, q, r_nz))
  }
  out
}

///|
/// Portable 4-target exact per-index BIP-340 Schnorr batch verification over `secp256k1`.
/// Each lane is `(P, r_fp, s_fn, neg_e_fn)`.
pub fn batch_verify_schnorr_secp256k1(
  lanes : Array[
    (
      AffinePointSecp256k1,
      @field.FpSecp256k1,
      @field.FnSecp256k1,
      @field.FnSecp256k1,
    ),
  ],
) -> Array[VerifyXOutcome] {
  let k = lanes.length()
  let out : Array[VerifyXOutcome] = Array(capacity=k)
  for i = 0; i < k; i = i + 1 {
    let (p, r_fp, s_fn, neg_e_fn) = lanes[i]
    out.push(verify_schnorr_r_secp256k1(s_fn, neg_e_fn, p, r_fp))
  }
  out
}
