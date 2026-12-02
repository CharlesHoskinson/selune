// End-to-end native guarded ECDSA signing & POSIX journal recovery tests (`SOL-02`, `SOL-03`).

///|
fn cleanup_journal_dir(dir : String) -> Unit {
  let entries : Array[String] = try {
    let view = @fs.read_dir(dir)
    let out : Array[String] = []
    for name in view {
      out.push(name)
    }
    out
  } catch {
    _ => []
  }
  for name in entries {
    try {
      @fs.remove_file(dir + "/" + name)
    } catch {
      _ => ()
    }
  }
  try {
    @fs.remove_dir(dir)
  } catch {
    _ => ()
  }
}

///|
fn fresh_dir_and_signer(
  prefix : String,
  seed : Bytes,
  authority_id : String,
) -> (String, @ecdsa.EcdsaCustodySigner, @ecdsa.PrehashAuthority) {
  for idx = 0; idx < 10000; idx = idx + 1 {
    let dir = "/tmp/" + prefix + "-" + idx.to_string()
    match
      @ecdsa_vault.new_durable_signer_with_prehash_authority(
        dir, seed, authority_id,
      ) {
      Ok((signer, auth)) => return (dir, signer, auth)
      Err(@crypto_types.ProtocolErrorCode::ConflictDetected) => ()
      Err(e) => abort("unexpected new_durable_signer error: " + e.code().to_string())
    }
  }
  abort("exhausted fresh journal dir search")
}

///|
fn make_transcript(tag : String, payload : Bytes) -> @codec.Transcript {
  let hdr : @crypto_types.TranscriptHeader = {
    protocol_id: "selune.ecdsa.vault.test",
    version: 1,
    suite: @crypto_types.CryptoSuite::Ed25519Pure,
    role: "signer",
    message_type: tag,
  }
  let t = @codec.Transcript::new(hdr)
  t.append_bytes("payload", payload)
  t
}

///|
test "ecdsa_vault: strict policy flags active (0x1E == GUARD_PAGES|DONTFORK|DONTDUMP|MLOCK)" {
  let v = @ecdsa_vault.new_strict_guarded_vault().unwrap()
  assert_true(v.has_strict_policy())
  let flags = @ffi.secret_arena_policy_flags()
  assert_eq(
    flags & @ecdsa.VAULT_REQUIRED_POLICY_FLAGS,
    @ecdsa.VAULT_REQUIRED_POLICY_FLAGS,
  )
}

///|
test "ecdsa_vault: volatile EcdsaCustodySigner::new fails closed on signing even with strict vault (SOL-02)" {
  let seed = b"sol02-volatile-signer-seed-32byt"
  let strict_vault = @ecdsa_vault.new_strict_guarded_vault().unwrap()
  let (signer, auth) = @ecdsa.EcdsaCustodySigner::new_with_prehash_authority(
    @crypto_types.TargetArch::Native,
    seed,
    "vol-auth",
    vault=Some(strict_vault),
  ).unwrap()
  let d_k1 = @core.U256::one().to_be_bytes()
  let res_imp = signer.import_secp256k1_key_with_policy(
    "vol-k1",
    "phys-vol-k1",
    1L,
    d_k1,
    @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
  )
  match res_imp {
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability) => ()
    Ok(h) => {
      let cap = signer.authorize_prehashed_cap(auth, h, "vol-test").unwrap()
      let dig = @codec.sha256_digest(b"sample")
      assert_eq(
        signer.sign_prehashed(h, "Secp256k1BitcoinDer", dig, cap),
        Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
      )
      assert_eq(
        signer.sign_transcript(h, "Secp256k1BitcoinDer", make_transcript("vol", b"sample")),
        Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
      )
    }
    Err(other) => fail("unexpected error on volatile signer: " + other.code().to_string())
  }
  assert_eq(signer.close(), Ok(()))
  assert_eq(@ffi.secret_arena_active_count(), 0U)
}

///|
test "ecdsa_vault: end-to-end native guarded secp256k1 & P-256 signing, RFC 6979 KATs, revoke & close wipe" {
  assert_eq(@ffi.secret_arena_active_count(), 0U)
  let seed = b"sol03-guarded-vault-e2e-seed-001"
  let (dir, signer, auth) = fresh_dir_and_signer(
    "selune-ecdsa-vault-e2e",
    seed,
    "sol03-e2e-auth",
  )

  let k1_priv = try! @codec.hex_to_bytes(
    "0000000000000000000000000000000000000000000000000000000000000001",
  )
  let p256_priv = try! @codec.hex_to_bytes(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )

  // Importing each key allocates exactly 1 live slot in the guarded mbcrypto arena
  let h_k1 = signer
    .import_secp256k1_key_with_policy(
      "e2e-k1",
      "phys-e2e-k1",
      1L,
      k1_priv,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    )
    .unwrap()
  assert_eq(@ffi.secret_arena_active_count(), 1U)

  let h_p2 = signer
    .import_p256_key_with_policy(
      "e2e-p2",
      "phys-e2e-p2",
      1L,
      p256_priv,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    )
    .unwrap()
  assert_eq(@ffi.secret_arena_active_count(), 2U)

  let pk_k1 = match signer.stored_public_key(h_k1).unwrap() {
    @ecdsa.EcdsaStoredPublicKey::Secp256k1(pt) => pt.to_sec1_compressed()
    _ => abort("expected secp256k1 pubkey")
  }
  let pk_p2 = match signer.stored_public_key(h_p2).unwrap() {
    @ecdsa.EcdsaStoredPublicKey::P256(pt) => pt.to_sec1_compressed()
    _ => abort("expected p256 pubkey")
  }

  let cap_k1 = signer.authorize_prehashed_cap(auth, h_k1, "kat-k1").unwrap()
  let cap_p2 = signer.authorize_prehashed_cap(auth, h_p2, "kat-p2").unwrap()
  let dig_sample = @codec.sha256_digest(b"sample")

  // 1. Prehashed RFC 6979 KAT on secp256k1 (priv=1, msg="sample")
  let reads0 = @ffi.secret_arena_read_count()
  let wipes0 = @ffi.secret_arena_wipe_count()
  let out_k1 = signer
    .sign_prehashed(h_k1, "Secp256k1Cip49", dig_sample, cap_k1)
    .unwrap()
  assert_eq(
    @codec.bytes_to_hex(out_k1.r_bytes),
    "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501",
  )
  assert_eq(
    @codec.bytes_to_hex(out_k1.s_bytes),
    "3a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  assert_eq(
    @ecdsa.verify_secp256k1_cip49(pk_k1, dig_sample.to_bytes(), out_k1.p1363_bytes),
    @ecdsa.Cip49VerifyOutcome::Valid,
  )
  assert_true(@ffi.secret_arena_read_count() > reads0)
  assert_true(@ffi.secret_arena_wipe_count() > wipes0)
  // Ephemeral k handle was freed; only the 2 long-term keys remain active
  assert_eq(@ffi.secret_arena_active_count(), 2U)

  // 2. Prehashed RFC 6979 Appendix A.2.5 KAT on P-256 (msg="sample")
  let reads1 = @ffi.secret_arena_read_count()
  let wipes1 = @ffi.secret_arena_wipe_count()
  let out_p2 = signer
    .sign_prehashed(h_p2, "P256Der", dig_sample, cap_p2)
    .unwrap()
  assert_eq(
    @codec.bytes_to_hex(out_p2.r_bytes),
    "efd48b2aacb6a8fd1140dd9cd45e81d69d2c877b56aaf991c34d0ea84eaf3716",
  )
  assert_eq(
    @codec.bytes_to_hex(out_p2.s_bytes),
    "f7cb1c942d657c41d436c7a1b6e29f65f3e900dbb9aff4064dc4ab2f843acda8",
  )
  assert_true(
    @ecdsa.verify_p256_der(pk_p2, dig_sample.to_bytes(), out_p2.der_bytes).is_valid(),
  )
  assert_true(@ffi.secret_arena_read_count() > reads1)
  assert_true(@ffi.secret_arena_wipe_count() > wipes1)
  assert_eq(@ffi.secret_arena_active_count(), 2U)

  // 3. Domain-separated sign_transcript on BOTH curves
  let tr_k1 = make_transcript("k1-msg", b"sol03-guarded-transcript-k1")
  let tr_k1_dig = (try! tr_k1.digest()).to_bytes()
  let out_tk1 = signer
    .sign_transcript(h_k1, "Secp256k1BitcoinDer", tr_k1)
    .unwrap()
  assert_true(
    @ecdsa.verify_secp256k1_bitcoin_der(pk_k1, tr_k1_dig, out_tk1.der_bytes).is_valid(),
  )
  assert_eq(@ffi.secret_arena_active_count(), 2U)

  let tr_p2 = make_transcript("p2-msg", b"sol03-guarded-transcript-p2")
  let tr_p2_dig = (try! tr_p2.digest()).to_bytes()
  let out_tp2 = signer
    .sign_transcript(h_p2, "P256FipsCustody", tr_p2)
    .unwrap()
  assert_true(
    @ecdsa.verify_p256_fips_custody(pk_p2, tr_p2_dig, out_tp2.der_bytes).is_valid(),
  )
  assert_eq(@ffi.secret_arena_active_count(), 2U)

  // 4. revoke_key wipes & frees the secp256k1 slot immediately
  let wipes_before_rev = @ffi.secret_arena_wipe_count()
  assert_eq(signer.revoke_key(h_k1), Ok(()))
  assert_eq(@ffi.secret_arena_wipe_count(), wipes_before_rev + 1UL)
  assert_eq(@ffi.secret_arena_active_count(), 1U)

  // 5. close() wipes & frees the remaining P-256 slot -> 0 live slots
  let wipes_before_close = @ffi.secret_arena_wipe_count()
  assert_eq(signer.close(), Ok(()))
  assert_eq(@ffi.secret_arena_wipe_count(), wipes_before_close + 1UL)
  assert_eq(@ffi.secret_arena_active_count(), 0U)
  cleanup_journal_dir(dir)
}

///|
test "ecdsa_vault: full POSIX durable journal restart recovery with strict guarded vault" {
  assert_eq(@ffi.secret_arena_active_count(), 0U)
  let seed = b"sol03-durable-recovery-seed-0002"
  let (dir, s1, auth1) = fresh_dir_and_signer(
    "selune-ecdsa-vault-recover",
    seed,
    "recover-auth",
  )

  let d_k1 = try! @codec.hex_to_bytes(
    "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
  )
  let d_p2 = try! @codec.hex_to_bytes(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )

  let h_k1 = s1
    .import_secp256k1_key_with_policy(
      "rec-k1",
      "phys-rec-k1",
      1L,
      d_k1,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    )
    .unwrap()
  let h_p2 = s1
    .import_p256_key_with_policy(
      "rec-p2",
      "phys-rec-p2",
      1L,
      d_p2,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    )
    .unwrap()
  assert_eq(@ffi.secret_arena_active_count(), 2U)

  let cap1_k1 = s1.authorize_prehashed_cap(auth1, h_k1, "rec-k1").unwrap()
  let cap1_p2 = s1.authorize_prehashed_cap(auth1, h_p2, "rec-p2").unwrap()
  let dig1 = @codec.sha256_digest(b"before-restart-msg")
  let dig2 = @codec.sha256_digest(b"after-restart-msg")

  let sig1_k1 = s1.sign_prehashed(h_k1, "Secp256k1Cip49", dig1, cap1_k1).unwrap()
  let sig1_p2 = s1.sign_prehashed(h_p2, "P256Der", dig1, cap1_p2).unwrap()
  assert_eq(s1.close(), Ok(()))
  assert_eq(@ffi.secret_arena_active_count(), 0U)

  // Recover from the exact same on-disk POSIX journal directory
  let (s2, auth2) = @ecdsa_vault.recover_durable_signer_with_prehash_authority(
    dir, seed, "recover-auth",
  ).unwrap()
  let h2_k1 = s2
    .reload_recovered_secp256k1_key(
      "rec-k1",
      "phys-rec-k1",
      1L,
      d_k1,
      policy=@ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    )
    .unwrap()
  let h2_p2 = s2
    .reload_recovered_p256_key(
      "rec-p2",
      "phys-rec-p2",
      1L,
      d_p2,
      policy=@ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    )
    .unwrap()
  assert_eq(@ffi.secret_arena_active_count(), 2U)

  let cap2_k1 = s2.authorize_prehashed_cap(auth2, h2_k1, "rec-k1").unwrap()
  let cap2_p2 = s2.authorize_prehashed_cap(auth2, h2_p2, "rec-p2").unwrap()

  // Replay of already-resolved digest MUST fail closed with NonceAlreadyReserved
  assert_eq(
    s2.sign_prehashed(h2_k1, "Secp256k1Cip49", dig1, cap2_k1),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  assert_eq(
    s2.sign_prehashed(h2_p2, "P256Der", dig1, cap2_p2),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )

  // Fresh digest after restart signs cleanly and verifies
  let sig2_k1 = s2.sign_prehashed(h2_k1, "Secp256k1Cip49", dig2, cap2_k1).unwrap()
  let sig2_p2 = s2.sign_prehashed(h2_p2, "P256Der", dig2, cap2_p2).unwrap()
  assert_true(sig2_k1.r_bytes != sig1_k1.r_bytes)
  assert_true(sig2_p2.r_bytes != sig1_p2.r_bytes)
  let pk_k1 = match s2.stored_public_key(h2_k1).unwrap() {
    @ecdsa.EcdsaStoredPublicKey::Secp256k1(pt) => pt.to_sec1_compressed()
    _ => abort("expected secp256k1")
  }
  let pk_p2 = match s2.stored_public_key(h2_p2).unwrap() {
    @ecdsa.EcdsaStoredPublicKey::P256(pt) => pt.to_sec1_compressed()
    _ => abort("expected p256")
  }
  assert_eq(
    @ecdsa.verify_secp256k1_cip49(pk_k1, dig2.to_bytes(), sig2_k1.p1363_bytes),
    @ecdsa.Cip49VerifyOutcome::Valid,
  )
  assert_true(
    @ecdsa.verify_p256_der(pk_p2, dig2.to_bytes(), sig2_p2.der_bytes).is_valid(),
  )

  assert_eq(s2.close(), Ok(()))
  assert_eq(@ffi.secret_arena_active_count(), 0U)
  cleanup_journal_dir(dir)

  // Also cover transcript-only convenience constructors new_durable_signer + recover_durable_signer
  let mut dir2 = ""
  let mut s_tr_opt : @ecdsa.EcdsaCustodySigner? = None
  for idx = 0; idx < 10000; idx = idx + 1 {
    let cand = "/tmp/selune-ecdsa-vault-tr-" + idx.to_string()
    match @ecdsa_vault.new_durable_signer(cand, seed) {
      Ok(s) => {
        dir2 = cand
        s_tr_opt = Some(s)
        break
      }
      Err(@crypto_types.ProtocolErrorCode::ConflictDetected) => ()
      Err(e) => fail("unexpected new_durable_signer error: " + e.code().to_string())
    }
  }
  let s_tr = s_tr_opt.unwrap()
  let h_tr = s_tr.import_secp256k1_key("tr-k1", "phys-tr-k1", 1L, d_k1).unwrap()
  let tr1 = make_transcript("dur-tr-1", b"transcript-before-restart")
  let _ = s_tr.sign_transcript(h_tr, "Secp256k1BitcoinDer", tr1).unwrap()
  assert_eq(s_tr.close(), Ok(()))
  assert_eq(@ffi.secret_arena_active_count(), 0U)

  let s_tr2 = @ecdsa_vault.recover_durable_signer(dir2, seed).unwrap()
  let h_tr2 = s_tr2.reload_recovered_secp256k1_key("tr-k1", "phys-tr-k1", 1L, d_k1).unwrap()
  assert_eq(
    s_tr2.sign_transcript(h_tr2, "Secp256k1BitcoinDer", tr1),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  let tr2 = make_transcript("dur-tr-2", b"transcript-after-restart")
  let _ = s_tr2.sign_transcript(h_tr2, "Secp256k1BitcoinDer", tr2).unwrap()
  assert_eq(s_tr2.close(), Ok(()))
  assert_eq(@ffi.secret_arena_active_count(), 0U)
  cleanup_journal_dir(dir2)
}

///|
test "ecdsa_vault: isolated ECDSA vault domain & HMAC-before-vault strict policy (#6, #19)" {
  assert_eq(@ffi.secret_arena_active_count(), 0U)
  // Allocate an HMAC key BEFORE opening the strict vault (#19)
  let hk = @ffi.hmac_key_new_utf8("vault-coexistence-hmac-key")
  let seed = b"sol03-domain-isolation-seed-0003"
  let (dir, signer, auth) = fresh_dir_and_signer(
    "selune-ecdsa-vault-iso",
    seed,
    "iso-auth",
  )

  let k1_priv = try! @codec.hex_to_bytes(
    "0000000000000000000000000000000000000000000000000000000000000001",
  )
  let h_k1 = signer
    .import_secp256k1_key_with_policy(
      "iso-k1",
      "phys-iso-k1",
      1L,
      k1_priv,
      @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
    )
    .unwrap()

  // Vault slot lives strictly in MBCRYPTO_DOMAIN_ECDSA_VAULT (NOT MBCRYPTO_DOMAIN_GENERAL)
  assert_eq(
    @ffi.secret_arena_domain_active_count(@ffi.MBCRYPTO_DOMAIN_ECDSA_VAULT),
    1U,
  )
  assert_eq(
    @ffi.secret_arena_domain_active_count(@ffi.MBCRYPTO_DOMAIN_GENERAL),
    0U,
  )

  // General crypto_ffi secret buffers occupy MBCRYPTO_DOMAIN_GENERAL independently
  let gen_buf = @ffi.ScopedSecretBuffer::from_bytes_strict(
    Bytes::make(32, b'\x55'),
  )
  assert_eq(
    @ffi.secret_arena_domain_active_count(@ffi.MBCRYPTO_DOMAIN_GENERAL),
    1U,
  )
  assert_eq(
    @ffi.secret_arena_domain_active_count(@ffi.MBCRYPTO_DOMAIN_ECDSA_VAULT),
    1U,
  )
  assert_eq(@ffi.secret_arena_active_count(), 2U)
  gen_buf.wipe_free()
  assert_eq(
    @ffi.secret_arena_domain_active_count(@ffi.MBCRYPTO_DOMAIN_GENERAL),
    0U,
  )
  assert_eq(
    @ffi.secret_arena_domain_active_count(@ffi.MBCRYPTO_DOMAIN_ECDSA_VAULT),
    1U,
  )

  // ECDSA signer signs the exact RFC 6979 KAT undisturbed after general-domain activity
  let cap = signer.authorize_prehashed_cap(auth, h_k1, "iso-kat").unwrap()
  let dig_sample = @codec.sha256_digest(b"sample")
  let sig = signer
    .sign_prehashed(h_k1, "Secp256k1Cip49", dig_sample, cap)
    .unwrap()
  assert_eq(
    @codec.bytes_to_hex(sig.r_bytes),
    "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501",
  )
  assert_eq(
    @codec.bytes_to_hex(sig.s_bytes),
    "3a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )

  assert_eq(signer.close(), Ok(()))
  let _ = hk.free()
  assert_eq(@ffi.secret_arena_active_count(), 0U)
  cleanup_journal_dir(dir)
}
