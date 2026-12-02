///|
/// Canonical shipped-path linked native CT audit target (`R1-17`, `R1-18`, `V032-H-042`).
///
/// Links and exercises the live production implementations of:
/// - Both concrete Fe9 small-multiplication CT exports (`fe9_secp_mul_small_bounded`
///   and `fe9_secp_mul_small_ct`) alongside general `fe9_secp_mul_small`,
/// - All four SafeGCD30 constant-time inversion kernels (`sg30_update_de_30`,
///   `sg30_update_fg_30_ct`, `sg30_normalize_30`, `sg30_invert_ct_core`),
/// - Pure-MoonBit RFC 6979 deterministic nonce derivation (`SecretScalar*::derive_rfc6979_k`),
/// - Guarded-vault ECDSA signing (`sign_guarded`, `sf_ecdsa_vault_sign_s_rfc6979_ct`,
///   `mbcrypto_rfc6979_select_candidate_ct`, `mbcrypto_hmac_sha256`, `mbcrypto_ct_modinv_u256`),
/// - Constant-time curve scalar multiplication (`scalar_mul_base_ct`).

///|
fn run_field_and_safegcd30_hotpaths(selector : Int, k_in : UInt64) -> UInt64 {
  let a = @field.fe9_secp_zero()
  @field.fe9_secp_set_u64(a, 0x1234_5678_9ABC_DEF1UL ^ k_in)
  let out1 = @field.fe9_secp_zero()
  let out2 = @field.fe9_secp_zero()
  let out3 = @field.fe9_secp_zero()
  // Dispatch table forces the compiler to retain standalone ELF symbol identities
  // for both `fe9__secp__mul__small__ct` and `fe9__secp__mul__small` while
  // `fe9_secp_mul3` / `fe9_secp_mul_small_ct` exercise `fe9__secp__mul__small__bounded`.
  let small_muls : Array[(@field.Fe9Secp256k1, @field.Fe9Secp256k1, UInt64) -> Unit] = [
    @field.fe9_secp_mul_small_ct,
    @field.fe9_secp_mul_small,
  ]
  small_muls[selector & 1](out1, a, k_in)
  small_muls[(selector + 1) & 1](out2, out1, k_in ^ 7UL)
  @field.fe9_secp_mul3(out3, out2)

  // Exercise all 4 SafeGCD30 CT inversion entrypoints (secp256k1 p/n, P-256 p/n)
  let inv_k1_p = @field.fe9_secp_zero()
  @field.fe9_secp_inv_ct(inv_k1_p, out3)
  let a_p2 = @field.fe9_p256_zero()
  @field.fe9_p256_set_u64(a_p2, 0xCAFE_BABE_0000_0001UL ^ k_in)
  let inv_p2_p = @field.fe9_p256_zero()
  @field.fe9_p256_inv_ct(inv_p2_p, a_p2)

  let s_k1 = @field.FnSecp256k1::from_u256_checked(
    @core.U256::from_u64(3UL | (k_in & 0xFFFFUL)),
  ).unwrap()
  let s_k1_inv = s_k1.inv_ct()
  let s_p2 = @field.FnP256::from_u256_checked(
    @core.U256::from_u64(5UL | (k_in & 0xFFFFUL)),
  ).unwrap()
  let s_p2_inv = s_p2.inv_ct()

  // Exercise pure-MoonBit RFC 6979 & constant-time curve base scalar multiplication
  let d_k1 = @field.SecretScalarSecp256k1::from_be_bytes(
    @core.U256::from_u64(7UL | (k_in & 0xFFUL)).to_be_bytes(),
  ).unwrap()
  let d_p2 = @field.SecretScalarP256::from_be_bytes(
    @core.U256::from_u64(11UL | (k_in & 0xFFUL)).to_be_bytes(),
  ).unwrap()
  let dig = @codec.sha256_digest(b"silverfire-ct-target-digest-v032")
  let k_k1 = d_k1.derive_rfc6979_k(dig).unwrap()
  let k_p2 = d_p2.derive_rfc6979_k(dig).unwrap()
  let q_k1 = @curve.ProjectivePointSecp256k1::scalar_mul_base_ct(k_k1)
  let q_p2 = @curve.ProjectivePointP256::scalar_mul_base_ct(k_p2)

  let u1 = @field.fe9_secp_to_fp(inv_k1_p).to_u256()
  let u2 = @field.fe9_p256_to_fp(inv_p2_p).to_u256()
  let u3 = s_k1_inv.to_u256()
  let u4 = s_p2_inv.to_u256()
  let x1 = match q_k1.to_affine() {
    Some(p) => p.x().to_u256().l0
    None => 0UL
  }
  let x2 = match q_p2.to_affine() {
    Some(p) => p.x().to_u256().l0
    None => 0UL
  }
  u1.l0 ^ u2.l0 ^ u3.l0 ^ u4.l0 ^ x1 ^ x2
}

///|
fn run_guarded_ecdsa_hotpaths(journal_dir : String) -> UInt64 {
  let vault = match @ecdsa.GuardedSecretVault::open_native_strict() {
    Ok(v) => v
    Err(_) => return 0UL
  }
  let seed = b"123456789:;<=>?@ABCDEFGHIJKLMNOP"
  let fsink = match
    (try Some(@custody.FileJournalSink::open(journal_dir)) catch {
      _ => None
    }) {
    Some(s) => s
    None => return 0UL
  }
  let signer = match
    @ecdsa.EcdsaCustodySigner::with_journal_sink(
      @crypto_types.TargetArch::Native,
      seed,
      fsink,
      vault~,
    ) {
    Ok(s) => s
    Err(_) => {
      fsink.close()
      return 0UL
    }
  }
  let d_k1 = @core.U256::from_u64(5UL).to_be_bytes()
  let d_p2 = @core.U256::from_u64(11UL).to_be_bytes()
  let mut acc = 0UL
  match signer.import_secp256k1_key("ct-k1", "phys-ct-k1", 1L, d_k1) {
    Ok(h_k1) => {
      let tr = @codec.Transcript::new({
        protocol_id: "selune.ecdsa.v1",
        version: 1,
        suite: @crypto_types.CryptoSuite::Sha256,
        role: "custody-signer",
        message_type: "selune.ct_target.k1",
      })
      tr.append_bytes("payload", b"ct-target-k1")
      match signer.sign_transcript(h_k1, "Secp256k1Cip49", tr) {
        Ok(sig) => acc = acc ^ sig.der_bytes.length().to_uint64()
        Err(_) => ()
      }
    }
    Err(_) => ()
  }
  match signer.import_p256_key("ct-p2", "phys-ct-p2", 2L, d_p2) {
    Ok(h_p2) => {
      let tr = @codec.Transcript::new({
        protocol_id: "selune.ecdsa.v1",
        version: 1,
        suite: @crypto_types.CryptoSuite::Sha256,
        role: "custody-signer",
        message_type: "selune.ct_target.p256",
      })
      tr.append_bytes("payload", b"ct-target-p256")
      match signer.sign_transcript(h_p2, "P256Strict", tr) {
        Ok(sig) => acc = acc ^ sig.der_bytes.length().to_uint64()
        Err(_) => ()
      }
    }
    Err(_) => ()
  }
  ignore(signer.close())
  fsink.close()
  acc
}

///|
fn main {
  let args = @env.args()
  let sel = args.length()
  let k_in = (sel.to_uint64() & 31UL) | 3UL
  let mut acc = run_field_and_safegcd30_hotpaths(sel, k_in)
  if args.length() >= 3 && args[1] == "--smoke-journal" {
    acc = acc ^ run_guarded_ecdsa_hotpaths(args[2])
  }
  println("silverfire_ct_target_ok=" + acc.to_string())
}
