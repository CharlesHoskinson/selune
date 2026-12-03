///|
/// Shared deterministic pure-MoonBit operation evaluator for ALL 6 `MtOpKind`
/// opcodes, verify-triple item framing, public-table warmup (`table_digest`),
/// canonical receipt merger, and direct in-process serial reference.
/// Strictly verify-only: ZERO signing or secret-scalar symbols referenced.
/// Identical across `native`, `wasm`, `wasm-gc`, and `js`, and shared by `selune-mcw`.

///|
let cached_table_digest : Ref[Bytes?] = { val: None }

///|
fn hex_lit(h : String) -> Bytes {
  @crypto_codec.hex_to_bytes(h) catch {
    _ => b""
  }
}

///|
fn flip_first_byte(b : Bytes) -> Bytes {
  if b.length() == 0 {
    return b
  }
  let arr : FixedArray[Byte] = FixedArray::make(b.length(), b'\x00')
  arr.blit_from_bytes(0, b, 0, b.length())
  arr[0] = (arr[0].to_int() ^ 0x01).to_byte()
  arr.unsafe_reinterpret_as_bytes()
}

///|
/// Package-internal metadata describing the exact scope of `READY.table_digest`
/// (`M-04`): distinguishes the 8-KAT pass attestation (`v3` ABI digest retained
/// for `ffi/c/tests/test_silverfire_c.c` compatibility, plus `v4` extended digest
/// incorporating `bip340_pub` and all 8 KAT verdict bits) from a raw `192 KiB`
/// precomputed table image hash.
priv struct PublicTableIdentityRecord {
  attestation_scope : String
  covers_raw_table_image : Bool
  kat_count : Int
  v3_wire_digest : Bytes
  v4_extended_kat_digest : Bytes
}

///|
let cached_table_identity : Ref[PublicTableIdentityRecord?] = { val: None }

///|
fn compute_public_table_identity_record() -> Result[
  PublicTableIdentityRecord,
  MtBatchError,
] {
  match cached_table_identity.val {
    Some(rec) => return Ok(rec)
    None => ()
  }
  // Frozen corpus k1-priv1-sample (low-S secp256k1).
  let k1_pub = hex_lit(
    "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
  )
  let k1_dig = hex_lit(
    "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
  )
  let k1_sig64 = hex_lit(
    "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d65013a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  let k1_der = hex_lit(
    "3044022058db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d650102203a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  // Frozen corpus p256-rfc6979-a25-test (low-S P-256).
  let p256_pub = hex_lit(
    "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
  )
  let p256_dig = hex_lit(
    "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  )
  let p256_der = hex_lit(
    "3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
  )

  // Positive KATs: every verifier MUST accept its valid vector.
  match @crypto_ecdsa.verify_secp256k1_cip49(k1_pub, k1_dig, k1_sig64) {
    Valid => ()
    _ =>
      return Err(
        HandshakeMismatch("public-table self-check failed: secp256k1_cip49 positive KAT"),
      )
  }
  match @crypto_ecdsa.verify_secp256k1_bitcoin_der(k1_pub, k1_dig, k1_der).outcome {
    Valid => ()
    _ =>
      return Err(
        HandshakeMismatch("public-table self-check failed: secp256k1_bitcoin_der positive KAT"),
      )
  }
  match @crypto_ecdsa.verify_p256_der(p256_pub, p256_dig, p256_der).outcome {
    Valid => ()
    _ =>
      return Err(
        HandshakeMismatch("public-table self-check failed: p256_der positive KAT"),
      )
  }

  // Negative KATs: every verifier MUST reject a 1-bit-flipped digest.
  let k1_bad_dig = flip_first_byte(k1_dig)
  let p256_bad_dig = flip_first_byte(p256_dig)
  match @crypto_ecdsa.verify_secp256k1_cip49(k1_pub, k1_bad_dig, k1_sig64) {
    InvalidSignature(_) => ()
    _ =>
      return Err(
        HandshakeMismatch("public-table self-check failed: secp256k1_cip49 negative KAT"),
      )
  }
  match
    @crypto_ecdsa.verify_secp256k1_bitcoin_der(k1_pub, k1_bad_dig, k1_der).outcome {
    InvalidSignature => ()
    _ =>
      return Err(
        HandshakeMismatch("public-table self-check failed: secp256k1_bitcoin_der negative KAT"),
      )
  }
  match @crypto_ecdsa.verify_p256_der(p256_pub, p256_bad_dig, p256_der).outcome {
    InvalidSignature => ()
    _ =>
      return Err(
        HandshakeMismatch("public-table self-check failed: p256_der negative KAT"),
      )
  }

  // Official BIP-340 test vector 0 (positive + 1-bit-flipped negative KAT).
  let bip340_pub = hex_lit(
    "f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9",
  )
  let bip340_msg = hex_lit(
    "0000000000000000000000000000000000000000000000000000000000000000",
  )
  let bip340_sig = hex_lit(
    "e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca821525f66a4a85ea8b71e482a74f382d2ce5ebeee8fdb2172f477df4900d310536c0",
  )
  match @crypto_ecdsa.verify_schnorr_secp256k1(bip340_pub, bip340_msg, bip340_sig) {
    Valid => ()
    _ =>
      return Err(
        HandshakeMismatch("public-table self-check failed: bip340 positive KAT"),
      )
  }
  let bip340_bad_msg = flip_first_byte(bip340_msg)
  match
    @crypto_ecdsa.verify_schnorr_secp256k1(
      bip340_pub,
      bip340_bad_msg,
      bip340_sig,
    ) {
    InvalidSignature(_) => ()
    _ =>
      return Err(
        HandshakeMismatch("public-table self-check failed: bip340 negative KAT"),
      )
  }

  let hasher = @crypto_codec.Sha256Hasher::new()
  hasher.update(b"silverfire_mt:public-tables:v3:k1+p256-kat-verified:")
  hasher.update(k1_pub)
  hasher.update(p256_pub)
  hasher.update(b"\x01\x01\x01\x00\x00\x00")
  let v3_dig = hasher.finalize_bytes()

  // Extended v4 attestation binds all 8 KAT inputs/verdicts including BIP-340
  // while explicitly labeling scope as 8-KAT attestation (not raw 192 KiB table hash).
  let h4 = @crypto_codec.Sha256Hasher::new()
  h4.update(b"silverfire_mt:public-tables:v4:8-kat-attestation-non-image:")
  h4.update(k1_pub)
  h4.update(p256_pub)
  h4.update(bip340_pub)
  h4.update(b"\x01\x01\x01\x01\x00\x00\x00\x00")
  let v4_dig = h4.finalize_bytes()

  let rec : PublicTableIdentityRecord = {
    attestation_scope: "8-kat-self-check-non-raw-table-image",
    covers_raw_table_image: false,
    kat_count: 8,
    v3_wire_digest: v3_dig,
    v4_extended_kat_digest: v4_dig,
  }
  cached_table_identity.val = Some(rec)
  cached_table_digest.val = Some(v3_dig)
  Ok(rec)
}

///|
/// Warm up AND strictly self-verify the `secp256k1`, `P-256`, and `BIP-340`
/// public verification routes ONCE per process by asserting BOTH positive
/// (Valid) AND negative (InvalidSignature on 1-bit-flipped digest) known-answer
/// vectors (8 KATs total). Fails closed (`Err(HandshakeMismatch)`) if ANY KAT
/// disagrees with its expected verdict.
///
/// Scope (`M-04`): the returned 32-byte `v3` wire digest (`aa6136bd...`) attests
/// that all 8 selected KATs passed in this process (preserved for C FFI ABI
/// compatibility); it is an 8-KAT pass attestation rather than a hash of raw
/// `192 KiB` precomputed table bytes.
pub fn verify_public_tables_and_digest() -> Result[Bytes, MtBatchError] {
  match cached_table_digest.val {
    Some(d) => return Ok(d)
    None => ()
  }
  match compute_public_table_identity_record() {
    Ok(rec) => {
      if rec.kat_count != 8 ||
        rec.covers_raw_table_image ||
        rec.attestation_scope.length() == 0 ||
        rec.v3_wire_digest.length() != 32 ||
        rec.v4_extended_kat_digest.length() != 32 {
        return Err(
          HandshakeMismatch(
            "public-table identity record invariant mismatch",
          ),
        )
      }
      Ok(rec.v3_wire_digest)
    }
    Err(e) => Err(e)
  }
}

///|
/// Warm up and assert all positive and negative public-table KATs, returning
/// the verified 32-byte `READY.table_digest` (aborts fail-closed on KAT failure).
pub fn warm_public_tables_and_digest() -> Bytes {
  match verify_public_tables_and_digest() {
    Ok(dig) => dig
    Err(e) => abort("silverfire_mt public-table KAT failure: \{e}")
  }
}

///|
/// Encode a verify triple `(pubkey, msg_or_digest, signature)` into a strict
/// little-endian length-prefixed SFMT item:
/// `u32_le(pk_len) || pk || u32_le(msg_len) || msg || u32_le(sig_len) || sig`.
pub fn encode_verify_triple_item(
  pubkey : Bytes,
  msg_or_digest : Bytes,
  signature : Bytes,
) -> Bytes {
  let l0 = pubkey.length()
  let l1 = msg_or_digest.length()
  let l2 = signature.length()
  let buf : FixedArray[Byte] = FixedArray::make(12 + l0 + l1 + l2, b'\x00')
  let mut pos = 0
  write_u32_le(buf, pos, l0.reinterpret_as_uint())
  pos = pos + 4
  if l0 > 0 {
    buf.blit_from_bytes(pos, pubkey, 0, l0)
    pos = pos + l0
  }
  write_u32_le(buf, pos, l1.reinterpret_as_uint())
  pos = pos + 4
  if l1 > 0 {
    buf.blit_from_bytes(pos, msg_or_digest, 0, l1)
    pos = pos + l1
  }
  write_u32_le(buf, pos, l2.reinterpret_as_uint())
  pos = pos + 4
  if l2 > 0 {
    buf.blit_from_bytes(pos, signature, 0, l2)
  }
  buf.unsafe_reinterpret_as_bytes()
}

///|
/// Strictly decode a verify triple item, rejecting truncation and trailing bytes.
pub fn decode_verify_triple_item(
  item : Bytes,
) -> Result[(Bytes, Bytes, Bytes), MtBatchError] {
  let total = item.length()
  let mut pos = 0
  if total - pos < 4 {
    return Err(ProtocolError("truncated verify item pk_len"))
  }
  let l0_u = read_u32_le(item, pos)
  pos = pos + 4
  if l0_u > (total - pos).reinterpret_as_uint() {
    return Err(ProtocolError("truncated verify item pk"))
  }
  let l0 = l0_u.reinterpret_as_int()
  let pk = slice_bytes_safe(item, pos, l0)
  pos = pos + l0

  if total - pos < 4 {
    return Err(ProtocolError("truncated verify item msg_len"))
  }
  let l1_u = read_u32_le(item, pos)
  pos = pos + 4
  if l1_u > (total - pos).reinterpret_as_uint() {
    return Err(ProtocolError("truncated verify item msg"))
  }
  let l1 = l1_u.reinterpret_as_int()
  let msg = slice_bytes_safe(item, pos, l1)
  pos = pos + l1

  if total - pos < 4 {
    return Err(ProtocolError("truncated verify item sig_len"))
  }
  let l2_u = read_u32_le(item, pos)
  pos = pos + 4
  if l2_u > (total - pos).reinterpret_as_uint() {
    return Err(ProtocolError("truncated verify item sig"))
  }
  let l2 = l2_u.reinterpret_as_int()
  let sig = slice_bytes_safe(item, pos, l2)
  pos = pos + l2

  if pos != total {
    return Err(ProtocolError("trailing bytes in verify triple item"))
  }
  Ok((pk, msg, sig))
}

///|
/// Evaluate a single public verification item deterministically across all 6 live opcodes.
pub fn eval_op_item(op : MtOpKind, item : Bytes) -> (Int, Bytes) {
  match op {
    Sha256 => (VERDICT_OK, @crypto_codec.sha256_bytes(item))
    Ed25519Verify =>
      match decode_verify_triple_item(item) {
        Err(_) => (VERDICT_INVALID_ITEM, b"malformed_verify_item")
        Ok((pk, msg, sig)) =>
          match @crypto_exec.ed25519_verify_strict(pk, msg, sig) {
            Ok(_) => (VERDICT_OK, b"valid")
            Err(_) => (VERDICT_INVALID_SIG, b"ed25519_invalid")
          }
      }
    EcdsaSecp256k1Cip49 =>
      match decode_verify_triple_item(item) {
        Err(_) => (VERDICT_INVALID_ITEM, b"malformed_verify_item")
        Ok((pk, dig, sig)) =>
          match @crypto_ecdsa.verify_secp256k1_cip49(pk, dig, sig) {
            Valid => (VERDICT_OK, b"valid")
            InvalidSignature(_) => (VERDICT_INVALID_SIG, b"cip49_invalid")
            MalformedInputError(_, _) =>
              (VERDICT_MALFORMED_CRYPTO, b"cip49_malformed")
          }
      }
    EcdsaSecp256k1Der =>
      match decode_verify_triple_item(item) {
        Err(_) => (VERDICT_INVALID_ITEM, b"malformed_verify_item")
        Ok((pk, dig, sig)) =>
          match @crypto_ecdsa.verify_secp256k1_bitcoin_der(pk, dig, sig).outcome {
            Valid => (VERDICT_OK, b"valid")
            InvalidSignature => (VERDICT_INVALID_SIG, b"secp256k1_der_invalid")
            MalformedInputError =>
              (VERDICT_MALFORMED_CRYPTO, b"secp256k1_der_malformed")
          }
      }
    EcdsaP256Der =>
      match decode_verify_triple_item(item) {
        Err(_) => (VERDICT_INVALID_ITEM, b"malformed_verify_item")
        Ok((pk, dig, sig)) =>
          match @crypto_ecdsa.verify_p256_der(pk, dig, sig).outcome {
            Valid => (VERDICT_OK, b"valid")
            InvalidSignature => (VERDICT_INVALID_SIG, b"p256_der_invalid")
            MalformedInputError =>
              (VERDICT_MALFORMED_CRYPTO, b"p256_der_malformed")
          }
      }
    ConwayUtxoPrecheck => {
      let frame = @cardano_ledger.eval_conway_precheck_item(item)
      let code = if frame.length() > 0 {
        frame[0].to_int()
      } else {
        VERDICT_INVALID_ITEM
      }
      (code, frame)
    }
    Bip340SchnorrVerify | Bip340SchnorrBatchProbabilistic =>
      match decode_verify_triple_item(item) {
        Err(_) => (VERDICT_INVALID_ITEM, b"malformed_verify_item")
        Ok((pk, msg, sig)) =>
          match @crypto_ecdsa.verify_schnorr_secp256k1(pk, msg, sig) {
            Valid => (VERDICT_OK, b"valid")
            InvalidSignature(_) => (VERDICT_INVALID_SIG, b"bip340_invalid")
            MalformedInputError(_) =>
              (VERDICT_MALFORMED_CRYPTO, b"bip340_malformed")
          }
      }
  }
}

///|
/// Portable 4-target chunked batch evaluator using Montgomery batch inversion
/// (`@crypto_curve.batch_verify_ecdsa_*`) for ECDSA and exact per-index BIP-340 verification.
fn eval_chunk_crypto_portable(
  op : MtOpKind,
  items : Array[Bytes],
) -> Array[(Int, Bytes)] {
  let n = items.length()
  let out : Array[(Int, Bytes)] = Array::make(n, (VERDICT_INVALID_ITEM, b""))
  match op {
    EcdsaSecp256k1Cip49 => {
      let active_idx : Array[Int] = Array(capacity=n)
      let lanes : Array[
        (
          @crypto_curve.AffinePointSecp256k1,
          @crypto_field.FnSecp256k1,
          @crypto_field.NonZeroScalarSecp256k1,
          @crypto_field.NonZeroScalarSecp256k1,
        ),
      ] = Array(capacity=n)
      for i = 0; i < n; i = i + 1 {
        let item = items[i]
        match decode_verify_triple_item(item) {
          Err(_) => out[i] = (VERDICT_INVALID_ITEM, b"malformed_verify_item")
          Ok((pk, dig, sig)) => {
            if pk.length() != 33 ||
              (pk[0] != b'\x02' && pk[0] != b'\x03') ||
              dig.length() != 32 ||
              sig.length() != 64 {
              out[i] = (VERDICT_MALFORMED_CRYPTO, b"cip49_malformed")
              continue
            }
            let q = match @crypto_curve.AffinePointSecp256k1::from_sec1_bytes(pk) {
              Ok(pt) => pt
              Err(_) => {
                out[i] = (VERDICT_MALFORMED_CRYPTO, b"cip49_malformed")
                continue
              }
            }
            let d32 = match @crypto_types.Digest32::from_bytes(dig) {
              Some(d) => d
              None => {
                out[i] = (VERDICT_MALFORMED_CRYPTO, b"cip49_malformed")
                continue
              }
            }
            let r_fn = match
              @crypto_field.FnSecp256k1::from_be_bytes(slice_bytes_safe(sig, 0, 32)) {
              Ok(v) => v
              Err(_) => {
                out[i] = (VERDICT_MALFORMED_CRYPTO, b"cip49_malformed")
                continue
              }
            }
            let s_fn = match
              @crypto_field.FnSecp256k1::from_be_bytes(slice_bytes_safe(sig, 32, 32)) {
              Ok(v) => v
              Err(_) => {
                out[i] = (VERDICT_MALFORMED_CRYPTO, b"cip49_malformed")
                continue
              }
            }
            let r_nz = match r_fn.to_nonzero() {
              Some(v) => v
              None => {
                out[i] = (VERDICT_INVALID_SIG, b"cip49_invalid")
                continue
              }
            }
            let s_nz = match s_fn.to_nonzero() {
              Some(v) => v
              None => {
                out[i] = (VERDICT_INVALID_SIG, b"cip49_invalid")
                continue
              }
            }
            if !@crypto_field.is_low_s_secp256k1(s_nz) {
              out[i] = (VERDICT_INVALID_SIG, b"cip49_invalid")
              continue
            }
            let z_fn = @crypto_field.bits2int_mod_n_secp256k1(d32)
            active_idx.push(i)
            lanes.push((q, z_fn, r_nz, s_nz))
          }
        }
      }
      if lanes.length() > 0 {
        let outcomes = @crypto_curve.batch_verify_ecdsa_secp256k1(lanes)
        for j = 0; j < outcomes.length(); j = j + 1 {
          let idx = active_idx[j]
          out[idx] = match outcomes[j] {
            Matches => (VERDICT_OK, k_interned_valid_bytes)
            InfinityResult | Mismatch => (VERDICT_INVALID_SIG, b"cip49_invalid")
          }
        }
      }
      out
    }
    EcdsaP256Der => {
      let active_idx : Array[Int] = Array(capacity=n)
      let lanes : Array[
        (
          @crypto_curve.AffinePointP256,
          @crypto_field.FnP256,
          @crypto_field.NonZeroScalarP256,
          @crypto_field.NonZeroScalarP256,
        ),
      ] = Array(capacity=n)
      for i = 0; i < n; i = i + 1 {
        let item = items[i]
        match decode_verify_triple_item(item) {
          Err(_) => out[i] = (VERDICT_INVALID_ITEM, b"malformed_verify_item")
          Ok((pk, dig, sig)) => {
            let q = match @crypto_curve.AffinePointP256::from_sec1_bytes(pk) {
              Ok(pt) => pt
              Err(_) => {
                out[i] = (VERDICT_MALFORMED_CRYPTO, b"p256_der_malformed")
                continue
              }
            }
            let d32 = match @crypto_types.Digest32::from_bytes(dig) {
              Some(d) => d
              None => {
                out[i] = (VERDICT_MALFORMED_CRYPTO, b"p256_der_malformed")
                continue
              }
            }
            let raw = try {
              @crypto_codec.decode_ecdsa_der_strict(sig)
            } catch {
              _ => {
                out[i] = (VERDICT_MALFORMED_CRYPTO, b"p256_der_malformed")
                continue
              }
            }
            let r_fn = match @crypto_field.FnP256::from_be_bytes(raw.r) {
              Ok(v) => v
              Err(_) => {
                out[i] = (VERDICT_INVALID_SIG, b"p256_der_invalid")
                continue
              }
            }
            let s_fn = match @crypto_field.FnP256::from_be_bytes(raw.s) {
              Ok(v) => v
              Err(_) => {
                out[i] = (VERDICT_INVALID_SIG, b"p256_der_invalid")
                continue
              }
            }
            let r_nz = match r_fn.to_nonzero() {
              Some(v) => v
              None => {
                out[i] = (VERDICT_INVALID_SIG, b"p256_der_invalid")
                continue
              }
            }
            let s_nz = match s_fn.to_nonzero() {
              Some(v) => v
              None => {
                out[i] = (VERDICT_INVALID_SIG, b"p256_der_invalid")
                continue
              }
            }
            let z_fn = @crypto_field.bits2int_mod_n_p256(d32)
            active_idx.push(i)
            lanes.push((q, z_fn, r_nz, s_nz))
          }
        }
      }
      if lanes.length() > 0 {
        let outcomes = @crypto_curve.batch_verify_ecdsa_p256(lanes)
        for j = 0; j < outcomes.length(); j = j + 1 {
          let idx = active_idx[j]
          out[idx] = match outcomes[j] {
            Matches => (VERDICT_OK, k_interned_valid_bytes)
            InfinityResult | Mismatch =>
              (VERDICT_INVALID_SIG, b"p256_der_invalid")
          }
        }
      }
      out
    }
    _ => {
      for i = 0; i < n; i = i + 1 {
        out[i] = eval_op_item(op, items[i])
      }
      out
    }
  }
}

///|
/// Resolve effective C ABI flags for BIP-340 chunk evaluation.
/// - `Bip340SchnorrVerify` unconditionally ORs in `SFJ_BATCH_FLAG_EXACT_ONLY` (bit 0),
///   guaranteeing exact per-index verification with zero probabilistic aggregate
///   shortcut and zero OS CSPRNG dependency across all callers and worker paths.
/// - `Bip340SchnorrBatchProbabilistic` passes caller `flags` through (`0` enables
///   128-bit OS-CSPRNG randomized GLV Pippenger MSM with automatic exact serial
///   fallback; `SFJ_BATCH_FLAG_EXACT_ONLY` forces exact serial fallback for testing).
fn effective_bip340_flags(op : MtOpKind, flags : Int) -> Int {
  match op {
    Bip340SchnorrVerify => flags | SFJ_BATCH_FLAG_EXACT_ONLY
    Bip340SchnorrBatchProbabilistic => flags
    _ => flags
  }
}

///|
/// Package-internal chunk evaluator accepting optional BIP-340 control flags
/// (`flags == SFJ_BATCH_FLAG_EXACT_ONLY` forces unavailable-CSPRNG exact serial
/// fallback for testing `Bip340SchnorrBatchProbabilistic`; `Bip340SchnorrVerify`
/// unconditionally forces `SFJ_BATCH_FLAG_EXACT_ONLY`).
fn eval_op_chunk_with_flags(
  op : MtOpKind,
  items : Array[Bytes],
  flags : Int,
) -> Array[(Int, Bytes)] {
  let n = items.length()
  if n == 0 {
    return []
  }
  match op {
    EcdsaSecp256k1Cip49
    | EcdsaSecp256k1Der
    | EcdsaP256Der => eval_chunk_crypto_accel(op, items, flags)
    Bip340SchnorrVerify | Bip340SchnorrBatchProbabilistic =>
      eval_chunk_crypto_accel(op, items, effective_bip340_flags(op, flags))
    Sha256 | Ed25519Verify | ConwayUtxoPrecheck => {
      let out : Array[(Int, Bytes)] = Array(capacity=n)
      for i = 0; i < n; i = i + 1 {
        out.push(eval_op_item(op, items[i]))
      }
      out
    }
  }
}

///|
/// Evaluate a bounded chunk of public verification items (`R9`).
/// - ECDSA (`EcdsaSecp256k1Cip49`, `EcdsaSecp256k1Der`, `EcdsaP256Der`): exact
///   per-index verification accelerated with Montgomery batch inversion (`s_i^-1 mod n`).
/// - `Bip340SchnorrVerify` (default exact API): 100% unconditionally exact
///   per-index BIP-340 verification (`SFJ_BATCH_FLAG_EXACT_ONLY`, zero probabilistic
///   aggregate shortcut, zero OS CSPRNG dependency), identical to serial
///   `eval_op_item` across all `W` and chunk partitions (`JASMIN-SF-032`).
/// - `Bip340SchnorrBatchProbabilistic` (opt-in probabilistic API): 128-bit OS-CSPRNG
///   randomized GLV Pippenger XYZZ MSM batch check (false-accept error bound
///   `<= 1 / (2^128 - 1)`, strictly `< 2^-127` per chunk) with automatic exact
///   per-index serial fallback on aggregate failure or unavailable OS entropy.
pub fn eval_op_chunk(
  op : MtOpKind,
  items : Array[Bytes],
) -> Array[(Int, Bytes)] {
  eval_op_chunk_with_flags(op, items, 0)
}

///|
/// Explicitly opt-in probabilistic BIP-340 Schnorr chunk verifier.
/// Uses 128-bit non-zero OS CSPRNG weights drawn after fixing the chunk to verify
/// the randomized GLV Pippenger XYZZ MSM batch equation (false-accept soundness
/// error bound `<= 1 / (2^128 - 1)`, strictly `< 2^-127` per chunk under the OS
/// CSPRNG assumption), with automatic exact per-index serial fallback whenever
/// the aggregate equation fails or OS entropy is unavailable. For 100%
/// unconditional exact per-index BIP-340 verification without any probabilistic
/// assumption, use `eval_op_chunk(Bip340SchnorrVerify, items)`.
pub fn eval_op_chunk_probabilistic_bip340(
  items : Array[Bytes],
) -> Array[(Int, Bytes)] {
  eval_op_chunk(Bip340SchnorrBatchProbabilistic, items)
}

///|
/// Compute the W-invariant, chunk-invariant, target-invariant canonical SHA-256
/// digest over slot-ordered `(slot, code, payload)` tuples.
pub fn compute_canonical_digest(
  op : MtOpKind,
  verdicts : Array[MtSlotVerdict],
) -> Bytes {
  let hasher = @crypto_codec.Sha256Hasher::new()
  hasher.update(b"SFMT-RECEIPT-V1\x00")
  hasher.update(@crypto_codec.encode_u32_le(op.wire_tag()))
  hasher.update(
    @crypto_codec.encode_u32_le(verdicts.length().reinterpret_as_uint()),
  )
  for i = 0; i < verdicts.length(); i = i + 1 {
    let v = verdicts[i]
    hasher.update(@crypto_codec.encode_u32_le(v.slot.reinterpret_as_uint()))
    hasher.update(@crypto_codec.encode_u32_le(v.code.reinterpret_as_uint()))
    hasher.update(
      @crypto_codec.encode_u32_le(v.payload.length().reinterpret_as_uint()),
    )
    hasher.update(v.payload)
  }
  hasher.finalize_bytes()
}

///|
/// Finalize a batch receipt in strict sequential slot order `0..N-1`.
pub fn finalize_batch_receipt(
  op : MtOpKind,
  workers_used : Int,
  chunk_size : Int,
  epoch : UInt64,
  verdicts : Array[MtSlotVerdict],
  route? : MtExecutionRoute,
) -> MtBatchReceipt {
  let mut first_err = -1
  for i = 0; i < verdicts.length(); i = i + 1 {
    if first_err == -1 && verdicts[i].code != VERDICT_OK {
      first_err = verdicts[i].slot
    }
  }
  let digest = compute_canonical_digest(op, verdicts)
  let eff_route = match route {
    Some(r) => r
    None => if workers_used <= 1 { Serial } else { IsolatedClone3 }
  }
  {
    workers_used,
    chunk_size,
    epoch,
    item_count: verdicts.length(),
    first_error_slot: first_err,
    canonical_digest: digest,
    verdicts,
    route: eff_route,
  }
}

///|
/// Direct in-process serial reference implementation (zero IPC overhead).
/// Evaluates in chunks via `eval_op_chunk` so serial and multicore paths share
/// exact chunk-level batch verification semantics and canonical digests.
pub fn run_batch_serial_with_meta(
  op : MtOpKind,
  items : Array[Bytes],
  chunk_size : Int,
  epoch : UInt64,
) -> Result[MtBatchReceipt, MtBatchError] {
  let n = items.length()
  let eff_chunk = if chunk_size <= 0 {
    op.default_chunk_size()
  } else if chunk_size > MAX_CHUNK_SIZE {
    MAX_CHUNK_SIZE
  } else {
    chunk_size
  }
  let verdicts : Array[MtSlotVerdict] = Array(capacity=n)
  let mut start = 0
  while start < n {
    let rem = n - start
    let cnt = if rem < eff_chunk { rem } else { eff_chunk }
    let chunk : Array[Bytes] = Array(capacity=cnt)
    for j = 0; j < cnt; j = j + 1 {
      chunk.push(items[start + j])
    }
    let chunk_res = eval_op_chunk(op, chunk)
    for j = 0; j < cnt; j = j + 1 {
      let (code, payload) = chunk_res[j]
      verdicts.push({ slot: start + j, code, payload })
    }
    start = start + cnt
  }
  Ok(finalize_batch_receipt(op, 1, eff_chunk, epoch, verdicts, route=Serial))
}

///|
/// Parent-side verification of worker `VERDICT_OK` replies (`A8` / Quint `lyingReply`).
///
/// Under `TrustWorker`, accepts the worker verdicts without re-evaluation.
/// Under `SpotCheckEvery(stride)` (`stride >= 1`), deterministically re-evaluates
/// every `VERDICT_OK` slot where `(slot + epoch) % stride == 0` via `eval_op_item`.
/// Under `FullReverify`, re-evaluates EVERY `VERDICT_OK` slot via `eval_op_item`.
///
/// Fails closed with `Err(ProtocolError(...))` if any re-verified worker `OK` reply
/// disagrees with the parent's independent verdict code or payload.
pub fn verify_worker_ok_policy(
  policy : WorkerOkVerifyPolicy,
  op : MtOpKind,
  epoch : UInt64,
  items : Array[Bytes],
  verdicts : Array[MtSlotVerdict],
) -> Result[Unit, MtBatchError] {
  match policy {
    TrustWorker => Ok(())
    SpotCheckEvery(stride) => {
      if stride <= 0 {
        return Err(InvalidConfig("SpotCheckEvery stride must be >= 1"))
      }
      let stride_u = stride.to_uint64()
      for i = 0; i < verdicts.length(); i = i + 1 {
        let v = verdicts[i]
        if v.code == VERDICT_OK {
          if v.slot < 0 || v.slot >= items.length() {
            return Err(
              ProtocolError("worker verdict slot \{v.slot} out of batch range"),
            )
          }
          if (v.slot.to_uint64() + epoch) % stride_u == 0UL {
            let (exp_code, exp_payload) = eval_op_item(op, items[v.slot])
            if exp_code != VERDICT_OK || exp_payload != v.payload {
              return Err(
                ProtocolError(
                  "lying worker OK verdict caught by parent spot-check at slot \{v.slot} (expected code=\{exp_code})",
                ),
              )
            }
          }
        }
      }
      Ok(())
    }
    FullReverify => {
      for i = 0; i < verdicts.length(); i = i + 1 {
        let v = verdicts[i]
        if v.code == VERDICT_OK {
          if v.slot < 0 || v.slot >= items.length() {
            return Err(
              ProtocolError("worker verdict slot \{v.slot} out of batch range"),
            )
          }
          let (exp_code, exp_payload) = eval_op_item(op, items[v.slot])
          if exp_code != VERDICT_OK || exp_payload != v.payload {
            return Err(
              ProtocolError(
                "lying worker OK verdict caught by parent full re-verification at slot \{v.slot} (expected code=\{exp_code})",
              ),
            )
          }
        }
      }
      Ok(())
    }
  }
}

///|
/// Frozen public direct in-process serial reference implementation.
pub fn run_batch_serial(
  op : MtOpKind,
  items : Array[Bytes],
) -> Result[MtBatchReceipt, MtBatchError] {
  run_batch_serial_with_meta(op, items, op.default_chunk_size(), 1UL)
}
