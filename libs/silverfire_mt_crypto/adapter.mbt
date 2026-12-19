///|
/// Verify-only crypto and Cardano Conway domain adapter for `hoskinson/silverfire_mt`
/// (`W2-18`, `Q06-02`, `Q06-06`, `Q10-07`).
///
/// Lives strictly outside Silverfire core (`libs/silverfire_mt` remains 100%
/// domain-free with built-in `Sha256` only). Registers all 7 live domain opcode
/// handlers (`Ed25519Verify`, `EcdsaSecp256k1Cip49`, `EcdsaSecp256k1Der`,
/// `EcdsaP256Der`, `ConwayUtxoPrecheck`, `Bip340SchnorrVerify`,
/// `Bip340SchnorrBatchProbabilistic`) onto `@mt.register_op_handler` using
/// `@mt.MtOpHandler::from_chunk_and_item`, restoring exact single-item,
/// Montgomery batch inversion, probabilistic 128-bit BIP-340 batch MSM, and
/// Conway UTXO precheck evaluation alongside 10-KAT public-table verification
/// (`k1+p256+bip340+ed25519`).
///
/// Strictly verify-only: ZERO signing, secret-scalar, or custody symbols referenced.

///|
let k_interned_valid_bytes : Bytes = b"valid"

///|
let cached_crypto_table_digest : Ref[Bytes?] = { val: None }

///|
priv struct CryptoPublicTableIdentityRecord {
  attestation_scope : String
  covers_raw_table_image : Bool
  kat_count : Int
  v3_wire_digest : Bytes
  v4_extended_kat_digest : Bytes
}

///|
let cached_crypto_table_identity : Ref[CryptoPublicTableIdentityRecord?] = {
  val: None,
}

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
fn slice_bytes_safe(b : Bytes, start : Int, len : Int) -> Bytes {
  let out : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  if len > 0 {
    out.blit_from_bytes(0, b, start, len)
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
fn compute_crypto_public_table_identity_record() -> Result[
  CryptoPublicTableIdentityRecord,
  @mt.MtBatchError,
] {
  match cached_crypto_table_identity.val {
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

  // Positive KATs 1..3: secp256k1 CIP-49, secp256k1 Bitcoin DER, P-256 DER.
  match @crypto_ecdsa.verify_secp256k1_cip49(k1_pub, k1_dig, k1_sig64) {
    Valid => ()
    _ =>
      return Err(
        @mt.MtBatchError::HandshakeMismatch(
          "crypto public-table self-check failed: secp256k1_cip49 positive KAT",
        ),
      )
  }
  match
    @crypto_ecdsa.verify_secp256k1_bitcoin_der(k1_pub, k1_dig, k1_der).outcome {
    Valid => ()
    _ =>
      return Err(
        @mt.MtBatchError::HandshakeMismatch(
          "crypto public-table self-check failed: secp256k1_bitcoin_der positive KAT",
        ),
      )
  }
  match @crypto_ecdsa.verify_p256_der(p256_pub, p256_dig, p256_der).outcome {
    Valid => ()
    _ =>
      return Err(
        @mt.MtBatchError::HandshakeMismatch(
          "crypto public-table self-check failed: p256_der positive KAT",
        ),
      )
  }

  // Negative KATs 1..3: every verifier MUST reject a 1-bit-flipped digest.
  let k1_bad_dig = flip_first_byte(k1_dig)
  let p256_bad_dig = flip_first_byte(p256_dig)
  match @crypto_ecdsa.verify_secp256k1_cip49(k1_pub, k1_bad_dig, k1_sig64) {
    InvalidSignature(_) => ()
    _ =>
      return Err(
        @mt.MtBatchError::HandshakeMismatch(
          "crypto public-table self-check failed: secp256k1_cip49 negative KAT",
        ),
      )
  }
  match
    @crypto_ecdsa.verify_secp256k1_bitcoin_der(k1_pub, k1_bad_dig, k1_der).outcome {
    InvalidSignature => ()
    _ =>
      return Err(
        @mt.MtBatchError::HandshakeMismatch(
          "crypto public-table self-check failed: secp256k1_bitcoin_der negative KAT",
        ),
      )
  }
  match @crypto_ecdsa.verify_p256_der(p256_pub, p256_bad_dig, p256_der).outcome {
    InvalidSignature => ()
    _ =>
      return Err(
        @mt.MtBatchError::HandshakeMismatch(
          "crypto public-table self-check failed: p256_der negative KAT",
        ),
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
        @mt.MtBatchError::HandshakeMismatch(
          "crypto public-table self-check failed: bip340 positive KAT",
        ),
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
        @mt.MtBatchError::HandshakeMismatch(
          "crypto public-table self-check failed: bip340 negative KAT",
        ),
      )
  }

  // Official RFC 8032 Section 7.1 Test Vector 1 (Ed25519 verify-only positive + negative KAT).
  let ed25519_pub = hex_lit(
    "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a",
  )
  let ed25519_sig = hex_lit(
    "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b",
  )
  match @crypto_exec.ed25519_verify_strict(ed25519_pub, b"", ed25519_sig) {
    Ok(_) => ()
    Err(_) =>
      return Err(
        @mt.MtBatchError::HandshakeMismatch(
          "crypto public-table self-check failed: ed25519 positive KAT",
        ),
      )
  }
  match
    @crypto_exec.ed25519_verify_strict(
      ed25519_pub,
      b"",
      flip_first_byte(ed25519_sig),
    ) {
    Err(_) => ()
    Ok(_) =>
      return Err(
        @mt.MtBatchError::HandshakeMismatch(
          "crypto public-table self-check failed: ed25519 negative KAT",
        ),
      )
  }

  // Exact v3 ABI wire attestation digest (`aa6136bd...` preserved from e02c77eb).
  let hasher = @crypto_codec.Sha256Hasher::new()
  hasher.update(b"silverfire_mt:public-tables:v3:k1+p256-kat-verified:")
  hasher.update(k1_pub)
  hasher.update(p256_pub)
  hasher.update(b"\x01\x01\x01\x00\x00\x00")
  let v3_dig = hasher.finalize_bytes()

  // Extended v4 attestation binds all 10 KAT inputs/verdicts across k1+p256+bip340+ed25519.
  let h4 = @crypto_codec.Sha256Hasher::new()
  h4.update(
    b"silverfire_mt:public-tables:v4:10-kat-k1+p256+bip340+ed25519-non-image:",
  )
  h4.update(k1_pub)
  h4.update(p256_pub)
  h4.update(bip340_pub)
  h4.update(ed25519_pub)
  h4.update(b"\x01\x01\x01\x01\x01\x00\x00\x00\x00\x00")
  let v4_dig = h4.finalize_bytes()

  let rec : CryptoPublicTableIdentityRecord = {
    attestation_scope: "10-kat-k1+p256+bip340+ed25519-self-check-non-raw-table-image",
    covers_raw_table_image: false,
    kat_count: 10,
    v3_wire_digest: v3_dig,
    v4_extended_kat_digest: v4_dig,
  }
  cached_crypto_table_identity.val = Some(rec)
  cached_crypto_table_digest.val = Some(v3_dig)
  Ok(rec)
}

///|
/// Warm up AND strictly self-verify `secp256k1` (CIP-49 + Bitcoin DER),
/// `P-256` DER, `BIP-340` Schnorr, and `Ed25519` public verification routes
/// ONCE per process with both positive and negative known-answer vectors
/// (10 KATs total: 5 positive + 5 negative). Fails closed
/// (`Err(HandshakeMismatch)`) if ANY KAT disagrees with its expected verdict.
///
/// Returns the 32-byte deterministic crypto public-table attestation digest
/// (`aa6136bd...`, preserving the `e02c77eb` v3 attestation digest).
pub fn verify_crypto_public_tables_and_digest() -> Result[
  Bytes,
  @mt.MtBatchError,
] {
  match cached_crypto_table_digest.val {
    Some(d) => return Ok(d)
    None => ()
  }
  match compute_crypto_public_table_identity_record() {
    Ok(rec) => {
      if rec.kat_count != 10 ||
        rec.covers_raw_table_image ||
        rec.attestation_scope.length() == 0 ||
        rec.v3_wire_digest.length() != 32 ||
        rec.v4_extended_kat_digest.length() != 32 {
        return Err(
          @mt.MtBatchError::HandshakeMismatch(
            "crypto public-table identity record invariant mismatch",
          ),
        )
      }
      Ok(rec.v3_wire_digest)
    }
    Err(e) => Err(e)
  }
}

///|
/// Verify all 10 crypto public-table KATs (`k1+p256+bip340+ed25519`) and return
/// the extended 32-byte v4 attestation digest binding all four verifier families.
pub fn verify_crypto_public_tables_extended_digest() -> Result[
  Bytes,
  @mt.MtBatchError,
] {
  match compute_crypto_public_table_identity_record() {
    Ok(rec) =>
      if rec.kat_count != 10 || rec.v4_extended_kat_digest.length() != 32 {
        Err(
          @mt.MtBatchError::HandshakeMismatch(
            "crypto public-table extended digest invariant mismatch",
          ),
        )
      } else {
        Ok(rec.v4_extended_kat_digest)
      }
    Err(e) => Err(e)
  }
}

///|
/// Warm up and assert all crypto public-table KATs, returning the verified
/// 32-byte attestation digest (aborts fail-closed on KAT failure).
pub fn warm_crypto_public_tables_and_digest() -> Bytes {
  match verify_crypto_public_tables_and_digest() {
    Ok(dig) => dig
    Err(e) => abort("silverfire_mt_crypto public-table KAT failure: \{e}")
  }
}

///|
fn eval_ed25519_item(item : Bytes) -> (Int, Bytes) {
  match @mt.decode_verify_triple_item(item) {
    Err(_) => (@mt.VERDICT_INVALID_ITEM, b"malformed_verify_item")
    Ok((pk, msg, sig)) =>
      match @crypto_exec.ed25519_verify_strict(pk, msg, sig) {
        Ok(_) => (@mt.VERDICT_OK, k_interned_valid_bytes)
        Err(_) => (@mt.VERDICT_INVALID_SIG, b"ed25519_invalid")
      }
  }
}

///|
fn eval_ecdsa_secp256k1_cip49_item(item : Bytes) -> (Int, Bytes) {
  match @mt.decode_verify_triple_item(item) {
    Err(_) => (@mt.VERDICT_INVALID_ITEM, b"malformed_verify_item")
    Ok((pk, dig, sig)) =>
      match @crypto_ecdsa.verify_secp256k1_cip49(pk, dig, sig) {
        Valid => (@mt.VERDICT_OK, k_interned_valid_bytes)
        InvalidSignature(_) => (@mt.VERDICT_INVALID_SIG, b"cip49_invalid")
        MalformedInputError(_, _) =>
          (@mt.VERDICT_MALFORMED_CRYPTO, b"cip49_malformed")
      }
  }
}

///|
fn eval_ecdsa_secp256k1_der_item(item : Bytes) -> (Int, Bytes) {
  match @mt.decode_verify_triple_item(item) {
    Err(_) => (@mt.VERDICT_INVALID_ITEM, b"malformed_verify_item")
    Ok((pk, dig, sig)) =>
      match @crypto_ecdsa.verify_secp256k1_bitcoin_der(pk, dig, sig).outcome {
        Valid => (@mt.VERDICT_OK, k_interned_valid_bytes)
        InvalidSignature => (@mt.VERDICT_INVALID_SIG, b"secp256k1_der_invalid")
        MalformedInputError =>
          (@mt.VERDICT_MALFORMED_CRYPTO, b"secp256k1_der_malformed")
      }
  }
}

///|
fn eval_ecdsa_p256_der_item(item : Bytes) -> (Int, Bytes) {
  match @mt.decode_verify_triple_item(item) {
    Err(_) => (@mt.VERDICT_INVALID_ITEM, b"malformed_verify_item")
    Ok((pk, dig, sig)) =>
      match @crypto_ecdsa.verify_p256_der(pk, dig, sig).outcome {
        Valid => (@mt.VERDICT_OK, k_interned_valid_bytes)
        InvalidSignature => (@mt.VERDICT_INVALID_SIG, b"p256_der_invalid")
        MalformedInputError =>
          (@mt.VERDICT_MALFORMED_CRYPTO, b"p256_der_malformed")
      }
  }
}

///|
fn eval_conway_precheck_item(item : Bytes) -> (Int, Bytes) {
  let frame = @cardano_ledger.eval_conway_precheck_item(item)
  let code = if frame.length() > 0 {
    frame[0].to_int()
  } else {
    @mt.VERDICT_INVALID_ITEM
  }
  (code, frame)
}

///|
fn eval_bip340_item(item : Bytes) -> (Int, Bytes) {
  match @mt.decode_verify_triple_item(item) {
    Err(_) => (@mt.VERDICT_INVALID_ITEM, b"malformed_verify_item")
    Ok((pk, msg, sig)) =>
      match @crypto_ecdsa.verify_schnorr_secp256k1(pk, msg, sig) {
        Valid => (@mt.VERDICT_OK, k_interned_valid_bytes)
        InvalidSignature(_) => (@mt.VERDICT_INVALID_SIG, b"bip340_invalid")
        MalformedInputError(_) =>
          (@mt.VERDICT_MALFORMED_CRYPTO, b"bip340_malformed")
      }
  }
}

///|
/// Evaluate one item directly across all 7 domain opcodes (and built-in `Sha256`).
pub fn eval_crypto_op_item(op : @mt.MtOpKind, item : Bytes) -> (Int, Bytes) {
  match op {
    Sha256 => (@mt.VERDICT_OK, @mt.sfmt_sha256_bytes(item))
    Ed25519Verify => eval_ed25519_item(item)
    EcdsaSecp256k1Cip49 => eval_ecdsa_secp256k1_cip49_item(item)
    EcdsaSecp256k1Der => eval_ecdsa_secp256k1_der_item(item)
    EcdsaP256Der => eval_ecdsa_p256_der_item(item)
    ConwayUtxoPrecheck => eval_conway_precheck_item(item)
    Bip340SchnorrVerify | Bip340SchnorrBatchProbabilistic =>
      eval_bip340_item(item)
  }
}

///|
/// Portable 4-target chunked batch evaluator using Montgomery batch inversion
/// (`@crypto_curve.batch_verify_ecdsa_*`) for ECDSA (`EcdsaSecp256k1Cip49`,
/// `EcdsaSecp256k1Der`, `EcdsaP256Der`) and exact per-index evaluation for
/// `Ed25519Verify`, `ConwayUtxoPrecheck`, and BIP-340 Schnorr.
fn eval_chunk_crypto_portable(
  op : @mt.MtOpKind,
  items : Array[Bytes],
) -> Array[(Int, Bytes)] {
  let n = items.length()
  if n == 0 {
    return []
  }
  let out : Array[(Int, Bytes)] = Array::make(
    n,
    (@mt.VERDICT_INVALID_ITEM, b""),
  )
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
        match @mt.decode_verify_triple_item(item) {
          Err(_) =>
            out[i] = (@mt.VERDICT_INVALID_ITEM, b"malformed_verify_item")
          Ok((pk, dig, sig)) => {
            if pk.length() != 33 ||
              (pk[0] != b'\x02' && pk[0] != b'\x03') ||
              dig.length() != 32 ||
              sig.length() != 64 {
              out[i] = (@mt.VERDICT_MALFORMED_CRYPTO, b"cip49_malformed")
              continue
            }
            let q = match
              @crypto_curve.AffinePointSecp256k1::from_sec1_bytes(pk) {
              Ok(pt) => pt
              Err(_) => {
                out[i] = (@mt.VERDICT_MALFORMED_CRYPTO, b"cip49_malformed")
                continue
              }
            }
            let d32 = match @crypto_types.Digest32::from_bytes(dig) {
              Some(d) => d
              None => {
                out[i] = (@mt.VERDICT_MALFORMED_CRYPTO, b"cip49_malformed")
                continue
              }
            }
            let r_fn = match
              @crypto_field.FnSecp256k1::from_be_bytes(
                slice_bytes_safe(sig, 0, 32),
              ) {
              Ok(v) => v
              Err(_) => {
                out[i] = (@mt.VERDICT_MALFORMED_CRYPTO, b"cip49_malformed")
                continue
              }
            }
            let s_fn = match
              @crypto_field.FnSecp256k1::from_be_bytes(
                slice_bytes_safe(sig, 32, 32),
              ) {
              Ok(v) => v
              Err(_) => {
                out[i] = (@mt.VERDICT_MALFORMED_CRYPTO, b"cip49_malformed")
                continue
              }
            }
            let r_nz = match r_fn.to_nonzero() {
              Some(v) => v
              None => {
                out[i] = (@mt.VERDICT_INVALID_SIG, b"cip49_invalid")
                continue
              }
            }
            let s_nz = match s_fn.to_nonzero() {
              Some(v) => v
              None => {
                out[i] = (@mt.VERDICT_INVALID_SIG, b"cip49_invalid")
                continue
              }
            }
            if !@crypto_field.is_low_s_secp256k1(s_nz) {
              out[i] = (@mt.VERDICT_INVALID_SIG, b"cip49_invalid")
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
            Matches => (@mt.VERDICT_OK, k_interned_valid_bytes)
            InfinityResult | Mismatch =>
              (@mt.VERDICT_INVALID_SIG, b"cip49_invalid")
          }
        }
      }
      out
    }
    EcdsaSecp256k1Der => {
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
        match @mt.decode_verify_triple_item(item) {
          Err(_) =>
            out[i] = (@mt.VERDICT_INVALID_ITEM, b"malformed_verify_item")
          Ok((pk, dig, sig)) => {
            let q = match
              @crypto_curve.AffinePointSecp256k1::from_sec1_bytes(pk) {
              Ok(pt) => pt
              Err(_) => {
                out[i] = (
                  @mt.VERDICT_MALFORMED_CRYPTO,
                  b"secp256k1_der_malformed",
                )
                continue
              }
            }
            let d32 = match @crypto_types.Digest32::from_bytes(dig) {
              Some(d) => d
              None => {
                out[i] = (
                  @mt.VERDICT_MALFORMED_CRYPTO,
                  b"secp256k1_der_malformed",
                )
                continue
              }
            }
            let raw = try {
              @crypto_codec.decode_ecdsa_der_bip66(sig)
            } catch {
              _ => {
                out[i] = (
                  @mt.VERDICT_MALFORMED_CRYPTO,
                  b"secp256k1_der_malformed",
                )
                continue
              }
            }
            let r_fn = match @crypto_field.FnSecp256k1::from_be_bytes(raw.r) {
              Ok(v) => v
              Err(_) => {
                out[i] = (@mt.VERDICT_INVALID_SIG, b"secp256k1_der_invalid")
                continue
              }
            }
            let s_fn = match @crypto_field.FnSecp256k1::from_be_bytes(raw.s) {
              Ok(v) => v
              Err(_) => {
                out[i] = (@mt.VERDICT_INVALID_SIG, b"secp256k1_der_invalid")
                continue
              }
            }
            // BIP-146 IsLowDERSignature precedes zero-component check:
            // high-S -> MalformedInputError, s == 0 -> InvalidSignature.
            let s_nz = match s_fn.to_nonzero() {
              Some(v) =>
                if !@crypto_field.is_low_s_secp256k1(v) {
                  out[i] = (
                    @mt.VERDICT_MALFORMED_CRYPTO,
                    b"secp256k1_der_malformed",
                  )
                  continue
                } else {
                  v
                }
              None => {
                out[i] = (@mt.VERDICT_INVALID_SIG, b"secp256k1_der_invalid")
                continue
              }
            }
            let r_nz = match r_fn.to_nonzero() {
              Some(v) => v
              None => {
                out[i] = (@mt.VERDICT_INVALID_SIG, b"secp256k1_der_invalid")
                continue
              }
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
            Matches => (@mt.VERDICT_OK, k_interned_valid_bytes)
            InfinityResult | Mismatch =>
              (@mt.VERDICT_INVALID_SIG, b"secp256k1_der_invalid")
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
        match @mt.decode_verify_triple_item(item) {
          Err(_) =>
            out[i] = (@mt.VERDICT_INVALID_ITEM, b"malformed_verify_item")
          Ok((pk, dig, sig)) => {
            let q = match @crypto_curve.AffinePointP256::from_sec1_bytes(pk) {
              Ok(pt) => pt
              Err(_) => {
                out[i] = (@mt.VERDICT_MALFORMED_CRYPTO, b"p256_der_malformed")
                continue
              }
            }
            let d32 = match @crypto_types.Digest32::from_bytes(dig) {
              Some(d) => d
              None => {
                out[i] = (@mt.VERDICT_MALFORMED_CRYPTO, b"p256_der_malformed")
                continue
              }
            }
            let raw = try {
              @crypto_codec.decode_ecdsa_der_strict(sig)
            } catch {
              _ => {
                out[i] = (@mt.VERDICT_MALFORMED_CRYPTO, b"p256_der_malformed")
                continue
              }
            }
            let r_fn = match @crypto_field.FnP256::from_be_bytes(raw.r) {
              Ok(v) => v
              Err(_) => {
                out[i] = (@mt.VERDICT_INVALID_SIG, b"p256_der_invalid")
                continue
              }
            }
            let s_fn = match @crypto_field.FnP256::from_be_bytes(raw.s) {
              Ok(v) => v
              Err(_) => {
                out[i] = (@mt.VERDICT_INVALID_SIG, b"p256_der_invalid")
                continue
              }
            }
            let r_nz = match r_fn.to_nonzero() {
              Some(v) => v
              None => {
                out[i] = (@mt.VERDICT_INVALID_SIG, b"p256_der_invalid")
                continue
              }
            }
            let s_nz = match s_fn.to_nonzero() {
              Some(v) => v
              None => {
                out[i] = (@mt.VERDICT_INVALID_SIG, b"p256_der_invalid")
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
            Matches => (@mt.VERDICT_OK, k_interned_valid_bytes)
            InfinityResult | Mismatch =>
              (@mt.VERDICT_INVALID_SIG, b"p256_der_invalid")
          }
        }
      }
      out
    }
    _ => {
      for i = 0; i < n; i = i + 1 {
        out[i] = eval_crypto_op_item(op, items[i])
      }
      out
    }
  }
}

///|
fn effective_bip340_flags(op : @mt.MtOpKind, flags : Int) -> Int {
  match op {
    Bip340SchnorrVerify => flags | @mt.SFJ_BATCH_FLAG_EXACT_ONLY
    Bip340SchnorrBatchProbabilistic => flags
    _ => flags
  }
}

///|
/// Evaluate a chunk with explicit control flags (internal & wbtest entry point).
fn eval_crypto_op_chunk_with_flags(
  op : @mt.MtOpKind,
  items : Array[Bytes],
  flags : Int,
) -> Array[(Int, Bytes)] {
  let n = items.length()
  if n == 0 {
    return []
  }
  match op {
    EcdsaSecp256k1Cip49 | EcdsaSecp256k1Der | EcdsaP256Der =>
      eval_chunk_crypto_accel(op, items, flags)
    Bip340SchnorrVerify | Bip340SchnorrBatchProbabilistic =>
      eval_chunk_crypto_accel(op, items, effective_bip340_flags(op, flags))
    Sha256 | Ed25519Verify | ConwayUtxoPrecheck => {
      let out : Array[(Int, Bytes)] = Array(capacity=n)
      for i = 0; i < n; i = i + 1 {
        out.push(eval_crypto_op_item(op, items[i]))
      }
      out
    }
  }
}

///|
/// Register ALL 7 live crypto and Cardano Conway opcode handlers onto
/// `hoskinson/silverfire_mt` via `@mt.register_op_handler` and
/// `@mt.MtOpHandler::from_chunk_and_item`:
/// - `Ed25519Verify`
/// - `EcdsaSecp256k1Cip49` (Montgomery batch inversion)
/// - `EcdsaSecp256k1Der` (Montgomery batch inversion, Bitcoin BIP-66 + BIP-146)
/// - `EcdsaP256Der` (Montgomery batch inversion)
/// - `ConwayUtxoPrecheck` (`@cardano_ledger.eval_conway_precheck_item`)
/// - `Bip340SchnorrVerify` (unconditionally exact per-index)
/// - `Bip340SchnorrBatchProbabilistic` (opt-in 128-bit randomized GLV MSM with
///   automatic exact serial fallback)
pub fn register_crypto_domain_ops() -> Result[Unit, @mt.MtBatchError] {
  let registrations : Array[(@mt.MtOpKind, @mt.MtOpHandler)] = [
    (
      @mt.MtOpKind::Ed25519Verify,
      @mt.MtOpHandler::from_chunk_and_item(
        eval_ed25519_item,
        fn(items, flags) {
          eval_crypto_op_chunk_with_flags(
            @mt.MtOpKind::Ed25519Verify,
            items,
            flags,
          )
        },
      ),
    ),
    (
      @mt.MtOpKind::EcdsaSecp256k1Cip49,
      @mt.MtOpHandler::from_chunk_and_item(
        eval_ecdsa_secp256k1_cip49_item,
        fn(items, flags) {
          eval_crypto_op_chunk_with_flags(
            @mt.MtOpKind::EcdsaSecp256k1Cip49,
            items,
            flags,
          )
        },
      ),
    ),
    (
      @mt.MtOpKind::EcdsaSecp256k1Der,
      @mt.MtOpHandler::from_chunk_and_item(
        eval_ecdsa_secp256k1_der_item,
        fn(items, flags) {
          eval_crypto_op_chunk_with_flags(
            @mt.MtOpKind::EcdsaSecp256k1Der,
            items,
            flags,
          )
        },
      ),
    ),
    (
      @mt.MtOpKind::EcdsaP256Der,
      @mt.MtOpHandler::from_chunk_and_item(
        eval_ecdsa_p256_der_item,
        fn(items, flags) {
          eval_crypto_op_chunk_with_flags(
            @mt.MtOpKind::EcdsaP256Der,
            items,
            flags,
          )
        },
      ),
    ),
    (
      @mt.MtOpKind::ConwayUtxoPrecheck,
      @mt.MtOpHandler::from_chunk_and_item(
        eval_conway_precheck_item,
        fn(items, flags) {
          eval_crypto_op_chunk_with_flags(
            @mt.MtOpKind::ConwayUtxoPrecheck,
            items,
            flags,
          )
        },
      ),
    ),
    (
      @mt.MtOpKind::Bip340SchnorrVerify,
      @mt.MtOpHandler::from_chunk_and_item(
        eval_bip340_item,
        fn(items, flags) {
          eval_crypto_op_chunk_with_flags(
            @mt.MtOpKind::Bip340SchnorrVerify,
            items,
            flags,
          )
        },
      ),
    ),
    (
      @mt.MtOpKind::Bip340SchnorrBatchProbabilistic,
      @mt.MtOpHandler::from_chunk_and_item(
        eval_bip340_item,
        fn(items, flags) {
          eval_crypto_op_chunk_with_flags(
            @mt.MtOpKind::Bip340SchnorrBatchProbabilistic,
            items,
            flags,
          )
        },
      ),
    ),
  ]
  for i = 0; i < registrations.length(); i = i + 1 {
    let (op, handler) = registrations[i]
    match @mt.register_op_handler(op, handler) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(())
}

///|
/// Unregister all 7 crypto and Conway domain opcode handlers from
/// `hoskinson/silverfire_mt` (retaining built-in `Sha256`).
pub fn unregister_crypto_domain_ops() -> Unit {
  @mt.unregister_op_handler(@mt.MtOpKind::Ed25519Verify)
  @mt.unregister_op_handler(@mt.MtOpKind::EcdsaSecp256k1Cip49)
  @mt.unregister_op_handler(@mt.MtOpKind::EcdsaSecp256k1Der)
  @mt.unregister_op_handler(@mt.MtOpKind::EcdsaP256Der)
  @mt.unregister_op_handler(@mt.MtOpKind::ConwayUtxoPrecheck)
  @mt.unregister_op_handler(@mt.MtOpKind::Bip340SchnorrVerify)
  @mt.unregister_op_handler(@mt.MtOpKind::Bip340SchnorrBatchProbabilistic)
}

///|
/// Return `true` iff all 7 crypto and Conway domain opcode handlers are
/// currently registered in `hoskinson/silverfire_mt`.
pub fn crypto_domain_ops_registered() -> Bool {
  @mt.has_op_handler(@mt.MtOpKind::Ed25519Verify) &&
  @mt.has_op_handler(@mt.MtOpKind::EcdsaSecp256k1Cip49) &&
  @mt.has_op_handler(@mt.MtOpKind::EcdsaSecp256k1Der) &&
  @mt.has_op_handler(@mt.MtOpKind::EcdsaP256Der) &&
  @mt.has_op_handler(@mt.MtOpKind::ConwayUtxoPrecheck) &&
  @mt.has_op_handler(@mt.MtOpKind::Bip340SchnorrVerify) &&
  @mt.has_op_handler(@mt.MtOpKind::Bip340SchnorrBatchProbabilistic)
}
