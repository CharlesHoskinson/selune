///|
/// Silverfire native ECDSA sign/verify batch CLI for CAG-31 bidirectional
/// 4-oracle differential interop (`C13`).
///
/// Modes:
///   sign-batch   <secp256k1|p256> <in.tsv> <out.tsv> <journal_tmp_dir>
///   verify-batch <secp256k1|p256> <in.tsv> <out_summary.json>
///
/// Uses the REAL shipped `EcdsaCustodySigner` (backed by strict native
/// `GuardedSecretVault` + POSIX `FileJournalSink`) and real shipped
/// `verify_profile_typed` / `verify_secp256k1_cip49_typed`.

///|
fn bytes_to_hex(bs : Bytes) -> String {
  let digits = "0123456789abcdef"
  let sb = StringBuilder(capacity=bs.length() * 2)
  for i = 0; i < bs.length(); i = i + 1 {
    let b = bs[i].to_int()
    sb.write_char(Int::unsafe_to_char(digits.code_unit_at((b >> 4) & 0x0F).to_int()))
    sb.write_char(Int::unsafe_to_char(digits.code_unit_at(b & 0x0F).to_int()))
  }
  sb.to_string()
}

///|
fn split_lines(text : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder(capacity=256)
  for c in text {
    if c == '\n' {
      let line = sb.to_string()
      sb.reset()
      if line.length() > 0 {
        out.push(line)
      }
    } else if c != '\r' {
      sb.write_char(c)
    }
  }
  let tail = sb.to_string()
  if tail.length() > 0 {
    out.push(tail)
  }
  out
}

///|
fn split_tabs(line : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder(capacity=128)
  for c in line {
    if c == '\t' {
      out.push(sb.to_string())
      sb.reset()
    } else {
      sb.write_char(c)
    }
  }
  out.push(sb.to_string())
  out
}

///|
fn concat_bytes(a : Bytes, b : Bytes) -> Bytes {
  let out : Array[Byte] = Array(capacity=a.length() + b.length())
  for i = 0; i < a.length(); i = i + 1 {
    out.push(a[i])
  }
  for i = 0; i < b.length(); i = i + 1 {
    out.push(b[i])
  }
  Bytes::from_array(out)
}

///|
fn flip_bit_at(bs : Bytes, byte_idx : Int, bit_mask : Int) -> Bytes {
  let out : Array[Byte] = Array(capacity=bs.length())
  for i = 0; i < bs.length(); i = i + 1 {
    if i == byte_idx {
      out.push((bs[i].to_int() ^ bit_mask).to_byte())
    } else {
      out.push(bs[i])
    }
  }
  Bytes::from_array(out)
}

///|
fn cleanup_dir_recursive(dir : String) -> Unit {
  if @fs.path_exists(dir) {
    let entries = try {
      @fs.read_dir(dir)
    } catch {
      _ => []
    }
    for name in entries {
      let full = dir + "/" + name
      let is_d = try {
        @fs.is_dir(full)
      } catch {
        _ => false
      }
      if is_d {
        cleanup_dir_recursive(full)
      } else {
        try {
          @fs.remove_file(full)
        } catch {
          _ => ()
        }
      }
    }
    try {
      @fs.remove_dir(dir)
    } catch {
      _ => ()
    }
  }
}

///|
fn decode_hex(s : String) -> Bytes {
  try! @codec.hex_to_bytes(s)
}

///|
fn run_sign_batch(
  curve : String,
  in_path : String,
  out_path : String,
  journal_root : String,
) -> Unit {
  let text = try! @fs.read_file_to_string(in_path)
  let lines = split_lines(text)
  let seed = decode_hex(
    "c3a131c3a131c3a131c3a131c3a131c3a131c3a131c3a131c3a131c3a131c3a1",
  )
  let vault = match @ecdsa.GuardedSecretVault::open_native_strict() {
    Ok(v) => v
    Err(e) => abort("GuardedSecretVault::open_native_strict failed: " + e.code().to_string())
  }
  cleanup_dir_recursive(journal_root)
  try! @fs.create_dir(journal_root)

  let out_sb = StringBuilder(capacity=lines.length() * 420)
  let batch_size = 16
  let mut idx = 0
  let mut batch_num = 0
  while idx < lines.length() {
    let bdir = journal_root + "/b_" + batch_num.to_string()
    cleanup_dir_recursive(bdir)
    let (signer, auth) = match
      @ecdsa.EcdsaCustodySigner::new_durable_with_prehash_authority(
        bdir,
        seed,
        "cag31-interop-" + curve + "-" + batch_num.to_string(),
        vault~,
      ) {
      Ok(pair) => pair
      Err(e) => abort("EcdsaCustodySigner::new_durable failed: " + e.code().to_string())
    }
    let end = if idx + batch_size < lines.length() {
      idx + batch_size
    } else {
      lines.length()
    }
    for j = idx; j < end; j = j + 1 {
      let cols = split_tabs(lines[j])
      if cols.length() < 4 {
        abort("malformed sign-batch input row at line " + j.to_string())
      }
      let case_id = cols[0]
      let priv_bytes = decode_hex(cols[1])
      let digest_hex = cols[3]
      let digest_bytes = decode_hex(digest_hex)
      let digest = match @ct.Digest32::from_bytes(digest_bytes) {
        Some(d) => d
        None => abort("invalid 32-byte digest at row " + case_id)
      }
      let policy = @ecdsa.EcdsaKeyImportPolicy::with_prehashed()
      let key_label = "cag31-" + curve + "-" + case_id
      let phys_id = "phys-cag31-" + curve + "-" + case_id
      let (handle, profile) = if curve == "secp256k1" {
        let h = match
          signer.import_secp256k1_key_with_policy(
            key_label, phys_id, 1L, priv_bytes, policy,
          ) {
          Ok(v) => v
          Err(e) => abort("import_secp256k1_key failed at " + case_id + ": " + e.code().to_string())
        }
        (h, @ecdsa.EcdsaProfile::Cip49Secp256k1)
      } else if curve == "p256" {
        let h = match
          signer.import_p256_key_with_policy(
            key_label, phys_id, 1L, priv_bytes, policy,
          ) {
          Ok(v) => v
          Err(e) => abort("import_p256_key failed at " + case_id + ": " + e.code().to_string())
        }
        (h, @ecdsa.EcdsaProfile::FipsCustodyP256)
      } else {
        abort("unsupported curve: " + curve)
      }
      let cap = match
        signer.authorize_prehashed_cap(auth, handle, "cag31-case-" + case_id) {
        Ok(c) => c
        Err(e) => abort("authorize_prehashed_cap failed at " + case_id + ": " + e.code().to_string())
      }
      let signed = match
        signer.sign_prehashed_typed(handle, profile, digest, cap) {
        Ok(s) => s
        Err(e) => abort("sign_prehashed_typed failed at " + case_id + ": " + e.code().to_string())
      }
      let (pub_comp, pub_uncomp) = match signer.stored_public_key(handle) {
        Ok(@ecdsa.EcdsaStoredPublicKey::Secp256k1(pt)) =>
          (pt.to_sec1_compressed(), pt.to_sec1_uncompressed())
        Ok(@ecdsa.EcdsaStoredPublicKey::P256(pt)) =>
          (pt.to_sec1_compressed(), pt.to_sec1_uncompressed())
        Err(e) => abort("stored_public_key failed at " + case_id + ": " + e.code().to_string())
      }
      out_sb.write_string(case_id)
      out_sb.write_char('\t')
      out_sb.write_string(bytes_to_hex(pub_comp))
      out_sb.write_char('\t')
      out_sb.write_string(bytes_to_hex(pub_uncomp))
      out_sb.write_char('\t')
      out_sb.write_string(digest_hex)
      out_sb.write_char('\t')
      out_sb.write_string(bytes_to_hex(signed.r_bytes()))
      out_sb.write_char('\t')
      out_sb.write_string(bytes_to_hex(signed.s_bytes()))
      out_sb.write_char('\t')
      out_sb.write_string(bytes_to_hex(signed.der_bytes()))
      out_sb.write_char('\n')
    }
    signer.close().unwrap()
    cleanup_dir_recursive(bdir)
    idx = end
    batch_num = batch_num + 1
  }
  cleanup_dir_recursive(journal_root)
  try! @fs.write_string_to_file(out_path, out_sb.to_string())
}

///|
fn run_verify_batch(
  curve : String,
  in_path : String,
  out_json_path : String,
) -> Unit {
  let text = try! @fs.read_file_to_string(in_path)
  let lines = split_lines(text)
  let mut total = 0
  let mut valid_passed = 0
  let mut mismatches = 0
  let mut tamper_checks = 0
  let mut tamper_kills = 0
  let mut high_s_observed = 0
  let mut high_s_rejected_cip49 = 0
  let mut high_s_accepted_after_low_s_norm = 0

  for i = 0; i < lines.length(); i = i + 1 {
    let cols = split_tabs(lines[i])
    if cols.length() < 6 {
      abort("malformed verify-batch input row at line " + i.to_string())
    }
    total = total + 1
    let pub_comp = decode_hex(cols[1])
    let pub_uncomp = decode_hex(cols[2])
    let digest = decode_hex(cols[3])
    let r_bytes = decode_hex(cols[4])
    let s_bytes = decode_hex(cols[5])
    let der_bytes = if cols.length() >= 7 && cols[6].length() > 0 {
      decode_hex(cols[6])
    } else {
      b""
    }
    let sig64 = concat_bytes(r_bytes, s_bytes)

    if curve == "secp256k1" {
      let mut case_ok = true
      // 1. P1363Secp256k1 (AllowHighS) MUST accept raw oracle signature
      if !@ecdsa.verify_profile_typed(
          @ecdsa.EcdsaProfile::P1363Secp256k1,
          pub_uncomp,
          digest,
          sig64,
        ).is_valid() {
        case_ok = false
      }
      // 2. DerSecp256k1 (AllowHighS) MUST accept DER signature when present
      if der_bytes.length() > 0 {
        if !@ecdsa.verify_profile_typed(
            @ecdsa.EcdsaProfile::DerSecp256k1,
            pub_uncomp,
            digest,
            der_bytes,
          ).is_valid() {
          case_ok = false
        }
      }
      // 3. Low-S policy check under Cip49Secp256k1 (StrictLowS)
      match @field.NonZeroScalarSecp256k1::from_be_bytes(s_bytes) {
        Ok(s_nz) =>
          if @field.is_low_s_secp256k1(s_nz) {
            if !@ecdsa.verify_secp256k1_cip49_typed(pub_comp, digest, sig64).is_valid() {
              case_ok = false
            }
          } else {
            high_s_observed = high_s_observed + 1
            match @ecdsa.verify_secp256k1_cip49_typed(pub_comp, digest, sig64) {
              @ecdsa.Cip49TypedOutcome::InvalidSignature(
                @ecdsa.EcdsaRejectReason::HighSRejected,
              ) => high_s_rejected_cip49 = high_s_rejected_cip49 + 1
              _ => case_ok = false
            }
            let (s_low, _) = @field.normalize_low_s_secp256k1(s_nz)
            let sig64_low = concat_bytes(r_bytes, s_low.to_u256().to_be_bytes())
            if @ecdsa.verify_secp256k1_cip49_typed(pub_comp, digest, sig64_low).is_valid() {
              high_s_accepted_after_low_s_norm = high_s_accepted_after_low_s_norm + 1
            } else {
              case_ok = false
            }
          }
        Err(_) => case_ok = false
      }
      if case_ok {
        valid_passed = valid_passed + 1
      } else {
        mismatches = mismatches + 1
      }

      // 4. Tamper bit-flip rejection check (rotate r / s / digest)
      tamper_checks = tamper_checks + 1
      let mode = i % 3
      let tamper_rejected = if mode == 0 {
        let bad_sig = flip_bit_at(sig64, i % 32, 1 << (i % 8))
        !@ecdsa.verify_profile_typed(
          @ecdsa.EcdsaProfile::P1363Secp256k1,
          pub_uncomp,
          digest,
          bad_sig,
        ).is_valid()
      } else if mode == 1 {
        let bad_sig = flip_bit_at(sig64, 32 + (i % 32), 1 << (i % 8))
        !@ecdsa.verify_profile_typed(
          @ecdsa.EcdsaProfile::P1363Secp256k1,
          pub_uncomp,
          digest,
          bad_sig,
        ).is_valid()
      } else {
        let bad_dig = flip_bit_at(digest, i % 32, 1 << (i % 8))
        !@ecdsa.verify_profile_typed(
          @ecdsa.EcdsaProfile::P1363Secp256k1,
          pub_uncomp,
          bad_dig,
          sig64,
        ).is_valid()
      }
      if tamper_rejected {
        tamper_kills = tamper_kills + 1
      }
    } else if curve == "p256" {
      let mut case_ok = true
      if !@ecdsa.verify_profile_typed(
          @ecdsa.EcdsaProfile::P1363P256,
          pub_uncomp,
          digest,
          sig64,
        ).is_valid() {
        case_ok = false
      }
      if der_bytes.length() > 0 {
        if !@ecdsa.verify_profile_typed(
            @ecdsa.EcdsaProfile::FipsCustodyP256,
            pub_uncomp,
            digest,
            der_bytes,
          ).is_valid() {
          case_ok = false
        }
      }
      match @field.NonZeroScalarP256::from_be_bytes(s_bytes) {
        Ok(s_nz) =>
          if !@field.is_low_s_p256(s_nz) {
            high_s_observed = high_s_observed + 1
          }
        Err(_) => case_ok = false
      }
      if case_ok {
        valid_passed = valid_passed + 1
      } else {
        mismatches = mismatches + 1
      }

      // Tamper bit-flip rejection check (rotate r / s / digest)
      tamper_checks = tamper_checks + 1
      let mode = i % 3
      let tamper_rejected = if mode == 0 {
        let bad_sig = flip_bit_at(sig64, i % 32, 1 << (i % 8))
        !@ecdsa.verify_profile_typed(
          @ecdsa.EcdsaProfile::P1363P256,
          pub_uncomp,
          digest,
          bad_sig,
        ).is_valid()
      } else if mode == 1 {
        let bad_sig = flip_bit_at(sig64, 32 + (i % 32), 1 << (i % 8))
        !@ecdsa.verify_profile_typed(
          @ecdsa.EcdsaProfile::P1363P256,
          pub_uncomp,
          digest,
          bad_sig,
        ).is_valid()
      } else {
        let bad_dig = flip_bit_at(digest, i % 32, 1 << (i % 8))
        !@ecdsa.verify_profile_typed(
          @ecdsa.EcdsaProfile::P1363P256,
          pub_uncomp,
          bad_dig,
          sig64,
        ).is_valid()
      }
      if tamper_rejected {
        tamper_kills = tamper_kills + 1
      }
    } else {
      abort("unsupported curve: " + curve)
    }
  }

  let json = "{\n" +
    "  \"curve\": \"" + curve + "\",\n" +
    "  \"total\": " + total.to_string() + ",\n" +
    "  \"valid_passed\": " + valid_passed.to_string() + ",\n" +
    "  \"mismatches\": " + mismatches.to_string() + ",\n" +
    "  \"tamper_checks\": " + tamper_checks.to_string() + ",\n" +
    "  \"tamper_kills\": " + tamper_kills.to_string() + ",\n" +
    "  \"high_s_observed\": " + high_s_observed.to_string() + ",\n" +
    "  \"high_s_rejected_cip49\": " + high_s_rejected_cip49.to_string() + ",\n" +
    "  \"high_s_accepted_after_low_s_norm\": " + high_s_accepted_after_low_s_norm.to_string() + "\n" +
    "}\n"
  try! @fs.write_string_to_file(out_json_path, json)
}

///|
fn main {
  let args = @env.args()
  if args.length() < 5 {
    abort("usage: cag31_silverfire_oracle <sign-batch|verify-batch> <curve> <in.tsv> <out> [journal_dir]")
  }
  let cmd = args[1]
  let curve = args[2]
  let in_path = args[3]
  let out_path = args[4]
  if cmd == "sign-batch" {
    let jdir = if args.length() >= 6 { args[5] } else { "/mnt/ai-scratch/selune-cag31-jbatch" }
    run_sign_batch(curve, in_path, out_path, jdir)
  } else if cmd == "verify-batch" {
    run_verify_batch(curve, in_path, out_path)
  } else {
    abort("unknown command: " + cmd)
  }
}
