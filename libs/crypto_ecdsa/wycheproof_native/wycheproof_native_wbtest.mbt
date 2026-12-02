///|
fn read_wycheproof_file(filename : String) -> String {
  let prefixes = [
    "../../examples/oracles/ecdsa/wycheproof/",
    "../../../examples/oracles/ecdsa/wycheproof/",
    "examples/oracles/ecdsa/wycheproof/",
  ]
  for prefix in prefixes {
    let path = prefix + filename
    let content : String? = try {
      Some(@fs.read_file_to_string(path))
    } catch {
      _ => None
    }
    match content {
      Some(s) => return s
      None => ()
    }
  }
  abort("Could not locate Wycheproof file: " + filename)
}

///|
fn json_obj(j : Json, ctx : String) -> Map[String, Json] {
  match j {
    Object(m) => m
    _ => abort("Expected JSON object at " + ctx)
  }
}

///|
fn json_arr(j : Json, ctx : String) -> Array[Json] {
  match j {
    Array(a) => a
    _ => abort("Expected JSON array at " + ctx)
  }
}

///|
fn json_str(m : Map[String, Json], key : String, ctx : String) -> String {
  match m.get(key) {
    Some(String(s)) => s
    _ => abort("Expected JSON string field '" + key + "' at " + ctx)
  }
}

///|
fn json_int(m : Map[String, Json], key : String, ctx : String) -> Int {
  match m.get(key) {
    Some(Number(n, ..)) => n.to_int()
    _ => abort("Expected JSON number field '" + key + "' at " + ctx)
  }
}

///|
priv struct WycheproofCounts {
  total : Int
  valid_count : Int
  invalid_count : Int
  acceptable_count : Int
  mismatches : Int
  first_mismatch : String
}

///|
fn run_wycheproof_profile(
  filename : String,
  profile_id : String,
) -> WycheproofCounts {
  let raw = read_wycheproof_file(filename)
  let root = json_obj(
    @json.parse(raw) catch {
      _ => abort("Failed to parse JSON: " + filename)
    },
    filename,
  )
  let declared_total = json_int(root, "numberOfTests", filename)
  let groups = json_arr(
    match root.get("testGroups") {
      Some(v) => v
      None => abort("Missing testGroups in " + filename)
    },
    filename + ".testGroups",
  )
  let mut total = 0
  let mut valid_count = 0
  let mut invalid_count = 0
  let mut acceptable_count = 0
  let mut mismatches = 0
  let mut first_mismatch = ""

  for g_idx = 0; g_idx < groups.length(); g_idx = g_idx + 1 {
    let grp = json_obj(groups[g_idx], filename + ".group")
    let pub_obj = json_obj(
      match grp.get("publicKey") {
        Some(v) => v
        None => abort("Missing publicKey in " + filename)
      },
      filename + ".publicKey",
    )
    let uncomp_hex = json_str(pub_obj, "uncompressed", filename + ".uncompressed")
    let pub_bytes = @codec.hex_to_bytes(uncomp_hex) catch {
      _ => abort("Invalid pubkey hex in " + filename)
    }
    let tests = json_arr(
      match grp.get("tests") {
        Some(v) => v
        None => abort("Missing tests in " + filename)
      },
      filename + ".tests",
    )
    for t_idx = 0; t_idx < tests.length(); t_idx = t_idx + 1 {
      let tc = json_obj(tests[t_idx], filename + ".tc")
      let tc_id = json_int(tc, "tcId", filename + ".tcId")
      let msg_hex = json_str(tc, "msg", filename + ".msg")
      let sig_hex = json_str(tc, "sig", filename + ".sig")
      let expected = json_str(tc, "result", filename + ".result")
      total = total + 1
      let msg_bytes = @codec.hex_to_bytes(msg_hex) catch {
        _ => abort("Invalid msg hex in " + filename + " tcId=" + tc_id.to_string())
      }
      let digest_bytes = @codec.sha256_digest(msg_bytes).to_bytes()
      let sig_bytes_opt : Bytes? = try {
        Some(@codec.hex_to_bytes(sig_hex))
      } catch {
        _ => None
      }
      let actual_valid = match sig_bytes_opt {
        Some(sig_bytes) =>
          match @ecdsa.verify_profile(profile_id, pub_bytes, digest_bytes, sig_bytes).outcome {
            Valid => true
            InvalidSignature | MalformedInputError => false
          }
        None => false
      }
      if expected == "valid" {
        valid_count = valid_count + 1
        if !actual_valid {
          mismatches = mismatches + 1
          if first_mismatch == "" {
            first_mismatch = filename + " tcId=" + tc_id.to_string() + " expected=valid actual=reject"
          }
        }
      } else if expected == "invalid" {
        invalid_count = invalid_count + 1
        if actual_valid {
          mismatches = mismatches + 1
          if first_mismatch == "" {
            first_mismatch = filename + " tcId=" + tc_id.to_string() + " expected=invalid actual=valid"
          }
        }
      } else {
        acceptable_count = acceptable_count + 1
      }
    }
  }
  if total != declared_total {
    abort(
      "Count mismatch in " +
      filename +
      ": parsed=" +
      total.to_string() +
      " declared=" +
      declared_total.to_string(),
    )
  }
  { total, valid_count, invalid_count, acceptable_count, mismatches, first_mismatch }
}

///|
/// Replay `ecdsa_secp256k1_sha256_p1363_test.json` under `Secp256k1Cip49`:
/// - compresses each group's 65-byte pubkey to 33-byte SEC1 compressed format
/// - verifies every valid low-S vector returns `Valid`
/// - verifies every valid high-S vector flips to `InvalidSignature("HighSRejected")`
/// - verifies every invalid 64-byte vector with `r >= n` or `s >= n` (all 44 Wycheproof
///   `parse_compact` overflow cases: 36 nonzero-component + 8 mixed zero/overflow)
///   returns `MalformedInputError(InvalidEncoding, MalformedSig64)` (Plutus evaluation error!)
/// - verifies every invalid vector with `len != 64` returns `MalformedInputError(_, MalformedSig64)`
/// - verifies every invalid 64-byte vector with `r < n` and `s < n` (including `r == 0` / `s == 0`)
///   returns `InvalidSignature(_)` (Plutus `False`)
fn run_wycheproof_cip49(filename : String) -> (Int, Int, Int, Int, Int, String) {
  let raw = read_wycheproof_file(filename)
  let root = json_obj(
    @json.parse(raw) catch {
      _ => abort("Failed to parse JSON: " + filename)
    },
    filename,
  )
  let groups = json_arr(
    match root.get("testGroups") {
      Some(v) => v
      None => abort("Missing testGroups")
    },
    filename,
  )
  let mut total = 0
  let mut low_s_valid = 0
  let mut high_s_flipped = 0
  let mut oor_malformed = 0
  let mut mismatches = 0
  let mut first_mismatch = ""

  for g_idx = 0; g_idx < groups.length(); g_idx = g_idx + 1 {
    let grp = json_obj(groups[g_idx], filename)
    let pub_obj = json_obj(
      match grp.get("publicKey") {
        Some(v) => v
        None => abort("Missing publicKey")
      },
      filename,
    )
    let uncomp_bytes = @codec.hex_to_bytes(
      json_str(pub_obj, "uncompressed", filename),
    ) catch {
      _ => abort("Bad uncompressed pubkey hex")
    }
    let pt = match @curve.AffinePointSecp256k1::from_sec1_bytes(uncomp_bytes) {
      Ok(p) => p
      Err(_) => abort("Wycheproof pubkey failed SEC1 parse")
    }
    let comp_bytes = pt.to_sec1_compressed()
    let tests = json_arr(
      match grp.get("tests") {
        Some(v) => v
        None => abort("Missing tests")
      },
      filename,
    )
    for t_idx = 0; t_idx < tests.length(); t_idx = t_idx + 1 {
      let tc = json_obj(tests[t_idx], filename)
      let tc_id = json_int(tc, "tcId", filename)
      let msg_bytes = @codec.hex_to_bytes(json_str(tc, "msg", filename)) catch {
        _ => abort("Bad msg hex")
      }
      let digest_bytes = @codec.sha256_digest(msg_bytes).to_bytes()
      let sig_bytes = @codec.hex_to_bytes(json_str(tc, "sig", filename)) catch {
        _ => abort("Bad sig hex")
      }
      let expected = json_str(tc, "result", filename)
      total = total + 1
      let out = @ecdsa.verify_secp256k1_cip49_typed(
        comp_bytes,
        digest_bytes,
        sig_bytes,
      )
      let out_wire = @ecdsa.verify_secp256k1_cip49(
        comp_bytes,
        digest_bytes,
        sig_bytes,
      )
      if out.to_wire_outcome() != out_wire {
        abort("cip49 typed vs wire outcome mismatch at tcId=" + tc_id.to_string())
      }
      if expected == "valid" {
        let raw_sig = @codec.decode_ecdsa_p1363_exact(sig_bytes) catch {
          _ => abort("Valid P1363 test was not 64 bytes")
        }
        let s_fn = match @field.FnSecp256k1::from_be_bytes(raw_sig.s) {
          Ok(v) => v
          Err(_) => abort("Valid P1363 s out of range")
        }
        let s_nz = match s_fn.to_nonzero() {
          Some(v) => v
          None => abort("Valid P1363 s == 0")
        }
        let (_, is_high_s) = @field.normalize_low_s_typed_secp256k1(s_nz)
        if is_high_s {
          match out {
            InvalidSignature(HighSRejected) =>
              high_s_flipped = high_s_flipped + 1
            InvalidSignature(other_reason) => {
              mismatches = mismatches + 1
              if first_mismatch == "" {
                first_mismatch = "cip49 high-s tcId=" +
                  tc_id.to_string() +
                  " reason=" +
                  other_reason.reason_code()
              }
            }
            Valid => {
              mismatches = mismatches + 1
              if first_mismatch == "" {
                first_mismatch = "cip49 high-s accepted tcId=" + tc_id.to_string()
              }
            }
            MalformedInputError(detail) => {
              mismatches = mismatches + 1
              if first_mismatch == "" {
                first_mismatch = "cip49 high-s malformed tcId=" +
                  tc_id.to_string() +
                  " " +
                  detail.reason_code()
              }
            }
          }
        } else {
          match out {
            Valid => low_s_valid = low_s_valid + 1
            InvalidSignature(_) | MalformedInputError(_) => {
              mismatches = mismatches + 1
              if first_mismatch == "" {
                first_mismatch = "cip49 low-s rejected tcId=" + tc_id.to_string()
              }
            }
          }
        }
      } else if sig_bytes.length() != 64 {
        match out {
          MalformedInputError(detail) =>
            if detail.cause() != @ecdsa.EcdsaMalformedCause::MalformedSig64 {
              mismatches = mismatches + 1
              if first_mismatch == "" {
                first_mismatch = "cip49 badlen wrong cause tcId=" +
                  tc_id.to_string() +
                  " " +
                  detail.reason_code()
              }
            }
          Valid | InvalidSignature(_) => {
            mismatches = mismatches + 1
            if first_mismatch == "" {
              first_mismatch = "cip49 badlen expected MalformedInputError tcId=" +
                tc_id.to_string()
            }
          }
        }
      } else {
        let r_arr = FixedArray::make(32, b'\x00')
        let s_arr = FixedArray::make(32, b'\x00')
        for bi = 0; bi < 32; bi = bi + 1 {
          r_arr[bi] = sig_bytes[bi]
          s_arr[bi] = sig_bytes[32 + bi]
        }
        let r_oor = @field.FnSecp256k1::from_be_bytes(Bytes::from_array(r_arr))
          is Err(_)
        let s_oor = @field.FnSecp256k1::from_be_bytes(Bytes::from_array(s_arr))
          is Err(_)
        if r_oor || s_oor {
          match out {
            MalformedInputError(detail) =>
              if detail.cause() == @ecdsa.EcdsaMalformedCause::MalformedSig64 {
                oor_malformed = oor_malformed + 1
              } else {
                mismatches = mismatches + 1
                if first_mismatch == "" {
                  first_mismatch = "cip49 oor wrong cause tcId=" +
                    tc_id.to_string() +
                    " " +
                    detail.reason_code()
                }
              }
            Valid | InvalidSignature(_) => {
              mismatches = mismatches + 1
              if first_mismatch == "" {
                first_mismatch = "cip49 r/s>=n expected MalformedInputError tcId=" +
                  tc_id.to_string()
              }
            }
          }
        } else {
          match out {
            InvalidSignature(_) => ()
            Valid | MalformedInputError(_) => {
              mismatches = mismatches + 1
              if first_mismatch == "" {
                first_mismatch = "cip49 in-range invalid expected InvalidSignature tcId=" +
                  tc_id.to_string()
              }
            }
          }
        }
      }
    }
  }
  (total, low_s_valid, high_s_flipped, oor_malformed, mismatches, first_mismatch)
}

///|
/// Deliberately lenient DER stripper (positive control): truncates trailing bytes
/// after the declared SEQUENCE length, proving the Wycheproof DER corpus catches
/// trailing-byte leniency.
fn strip_trailing_der_bytes_lenient(sig : Bytes) -> Bytes {
  if sig.length() < 2 || sig[0].to_int() != 0x30 {
    return sig
  }
  let declared_len = sig[1].to_int()
  if declared_len >= 0x80 {
    return sig
  }
  let end = 2 + declared_len
  if end < sig.length() {
    let out = Array::make(end, (0 : Byte))
    for i = 0; i < end; i = i + 1 {
      out[i] = sig[i]
    }
    Bytes::from_array(out)
  } else {
    sig
  }
}

///|
test "wycheproof_v1_all_1938_vectors_exact_pass" {
  let r_k1_der = run_wycheproof_profile(
    "ecdsa_secp256k1_sha256_test.json",
    "Secp256k1Der",
  )
  assert_eq(r_k1_der.total, 476)
  assert_eq(r_k1_der.valid_count, 168)
  assert_eq(r_k1_der.invalid_count, 308)
  assert_eq(r_k1_der.acceptable_count, 0)
  assert_eq(r_k1_der.first_mismatch, "")
  assert_eq(r_k1_der.mismatches, 0)

  let r_k1_btc = run_wycheproof_profile(
    "ecdsa_secp256k1_sha256_bitcoin_test.json",
    "Secp256k1BitcoinDer",
  )
  assert_eq(r_k1_btc.total, 464)
  assert_eq(r_k1_btc.valid_count, 162)
  assert_eq(r_k1_btc.invalid_count, 302)
  assert_eq(r_k1_btc.acceptable_count, 0)
  assert_eq(r_k1_btc.first_mismatch, "")
  assert_eq(r_k1_btc.mismatches, 0)

  let r_k1_p1363 = run_wycheproof_profile(
    "ecdsa_secp256k1_sha256_p1363_test.json",
    "Secp256k1P1363",
  )
  assert_eq(r_k1_p1363.total, 252)
  assert_eq(r_k1_p1363.valid_count, 167)
  assert_eq(r_k1_p1363.invalid_count, 85)
  assert_eq(r_k1_p1363.acceptable_count, 0)
  assert_eq(r_k1_p1363.first_mismatch, "")
  assert_eq(r_k1_p1363.mismatches, 0)

  let (
    cip49_total,
    cip49_low_s,
    cip49_high_s_flips,
    cip49_oor_malformed,
    cip49_mismatches,
    cip49_err,
  ) = run_wycheproof_cip49("ecdsa_secp256k1_sha256_p1363_test.json")
  assert_eq(cip49_total, 252)
  assert_eq(cip49_err, "")
  assert_eq(cip49_mismatches, 0)
  assert_eq(cip49_oor_malformed, 44)
  assert_true(cip49_low_s > 0)
  assert_true(cip49_high_s_flips > 0)
  assert_eq(cip49_low_s + cip49_high_s_flips, r_k1_p1363.valid_count)

  let r_p256_der = run_wycheproof_profile(
    "ecdsa_secp256r1_sha256_test.json",
    "P256Der",
  )
  assert_eq(r_p256_der.total, 484)
  assert_eq(r_p256_der.valid_count, 174)
  assert_eq(r_p256_der.invalid_count, 310)
  assert_eq(r_p256_der.acceptable_count, 0)
  assert_eq(r_p256_der.first_mismatch, "")
  assert_eq(r_p256_der.mismatches, 0)

  let r_p256_p1363 = run_wycheproof_profile(
    "ecdsa_secp256r1_sha256_p1363_test.json",
    "P256P1363",
  )
  assert_eq(r_p256_p1363.total, 262)
  assert_eq(r_p256_p1363.valid_count, 173)
  assert_eq(r_p256_p1363.invalid_count, 89)
  assert_eq(r_p256_p1363.acceptable_count, 0)
  assert_eq(r_p256_p1363.first_mismatch, "")
  assert_eq(r_p256_p1363.mismatches, 0)

  let grand_total = r_k1_der.total +
    r_k1_btc.total +
    r_k1_p1363.total +
    r_p256_der.total +
    r_p256_p1363.total
  assert_eq(grand_total, wycheproof_corpus_expected_total())
}

///|
test "wycheproof_positive_control_lenient_verifiers_must_fail_corpus" {
  // Control 1: lenient high-S verifier (`Secp256k1Der`) MUST fail Bitcoin low-S corpus.
  let lenient_btc = run_wycheproof_profile(
    "ecdsa_secp256k1_sha256_bitcoin_test.json",
    "Secp256k1Der",
  )
  assert_true(lenient_btc.mismatches > 0)

  // Control 2: lenient DER decoder ignoring trailing bytes MUST falsely accept invalid DER vectors.
  let raw = read_wycheproof_file("ecdsa_secp256k1_sha256_test.json")
  let root = json_obj(
    @json.parse(raw) catch {
      _ => abort("Failed to parse JSON")
    },
    "lenient",
  )
  let groups = json_arr(
    match root.get("testGroups") {
      Some(v) => v
      None => abort("Missing testGroups")
    },
    "lenient",
  )
  let mut false_accepts = 0
  for g_idx = 0; g_idx < groups.length(); g_idx = g_idx + 1 {
    let grp = json_obj(groups[g_idx], "lenient")
    let pub_obj = json_obj(
      match grp.get("publicKey") {
        Some(v) => v
        None => abort("Missing publicKey")
      },
      "lenient",
    )
    let pub_bytes = @codec.hex_to_bytes(
      json_str(pub_obj, "uncompressed", "lenient"),
    ) catch {
      _ => abort("Bad pubkey")
    }
    let tests = json_arr(
      match grp.get("tests") {
        Some(v) => v
        None => abort("Missing tests")
      },
      "lenient",
    )
    for t_idx = 0; t_idx < tests.length(); t_idx = t_idx + 1 {
      let tc = json_obj(tests[t_idx], "lenient")
      if json_str(tc, "result", "lenient") == "invalid" {
        let msg_bytes = @codec.hex_to_bytes(json_str(tc, "msg", "lenient")) catch {
          _ => abort("Bad msg")
        }
        let digest_bytes = @codec.sha256_digest(msg_bytes).to_bytes()
        let sig_bytes_opt : Bytes? = try {
          Some(@codec.hex_to_bytes(json_str(tc, "sig", "lenient")))
        } catch {
          _ => None
        }
        match sig_bytes_opt {
          Some(sig_bytes) => {
            let truncated = strip_trailing_der_bytes_lenient(sig_bytes)
            if truncated.length() < sig_bytes.length() {
              match @ecdsa.verify_secp256k1_der(pub_bytes, digest_bytes, truncated).outcome {
                Valid => false_accepts = false_accepts + 1
                _ => ()
              }
            }
          }
          None => ()
        }
      }
    }
  }
  assert_true(false_accepts > 0)
}

///|
fn read_receipt_file(filename : String) -> String {
  let prefixes = [
    "../../../receipts/",
    "../../receipts/",
    "receipts/",
  ]
  for prefix in prefixes {
    let path = prefix + filename
    let content : String? = try {
      Some(@fs.read_file_to_string(path))
    } catch {
      _ => None
    }
    match content {
      Some(s) => return s
      None => ()
    }
  }
  abort("Could not locate receipt file: " + filename)
}

///|
fn json_bool(m : Map[String, Json], key : String, ctx : String) -> Bool {
  match m.get(key) {
    Some(True) => true
    Some(False) => false
    _ => abort("Expected JSON bool field '" + key + "' at " + ctx)
  }
}

///|
fn ascii_bytes_wp(s : String) -> Bytes {
  let out = FixedArray::make(s.length(), b'\x00')
  for i = 0; i < s.length(); i = i + 1 {
    out[i] = (s.code_unit_at(i).to_int() & 0xff).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn slice_bytes_wp(src : Bytes, offset : Int, len : Int) -> Bytes {
  let out = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    out[i] = src[offset + i]
  }
  Bytes::from_array(out)
}

///|
fn wp_outcome_label(o : @ecdsa.ProfileVerifyOutcome) -> String {
  match o {
    Valid => "Valid"
    InvalidSignature => "InvalidSignature"
    MalformedInputError => "MalformedInputError"
  }
}

///|
fn wp_c_abi_from_outcome(o : @ecdsa.ProfileVerifyOutcome) -> Int {
  match o {
    Valid => 0
    InvalidSignature => 1
    MalformedInputError => 2
  }
}

///|
fn eval_precedence_matrix_row(
  api : String,
  profile : String,
  profile_id : String,
  pubkey_hex : String,
  digest_hex : String,
  sig_hex : String,
  c_abi_profile : String,
) -> (String, Int, String, Int) {
  if api == "verify_profile_hex_json" {
    let jstr = @ecdsa.verify_profile_hex_json(
      profile_id, pubkey_hex, digest_hex, sig_hex,
    )
    let jmap = json_obj(
      @json.parse(jstr) catch {
        _ => abort("Invalid JSON from verify_profile_hex_json")
      },
      "hex_json",
    )
    return (
      json_str(jmap, "outcome", "hex_json"),
      json_int(jmap, "code", "hex_json"),
      json_str(jmap, "reason", "hex_json"),
      -1,
    )
  }
  let pk = @codec.hex_to_bytes(pubkey_hex) catch {
    _ => abort("Bad fixture pubkey hex")
  }
  let dig = @codec.hex_to_bytes(digest_hex) catch {
    _ => abort("Bad fixture digest hex")
  }
  let sig = @codec.hex_to_bytes(sig_hex) catch {
    _ => abort("Bad fixture sig hex")
  }
  if api == "verify_schnorr_secp256k1" {
    match @ecdsa.verify_schnorr_secp256k1(pk, dig, sig) {
      Valid => return ("Valid", 0, "Valid", -1)
      InvalidSignature(r) => return ("InvalidSignature", 4003, r.reason_code(), -1)
      MalformedInputError(d) =>
        return ("MalformedInputError", d.code().code(), d.reason_code(), -1)
    }
  }
  if api == "verify_schnorr_secp256k1_bip340" {
    match @ecdsa.verify_schnorr_secp256k1_bip340(pk, dig, sig) {
      Valid => return ("Valid", 0, "Valid", -1)
      InvalidSignature(r) => return ("InvalidSignature", 4003, r, -1)
      MalformedInputError(c, r) => return ("MalformedInputError", c.code(), r, -1)
    }
  }
  if api == "verify_core_secp256k1" {
    let q = match @curve.AffinePointSecp256k1::from_sec1_bytes(pk) {
      Ok(pt) => pt
      Err(_) => abort("Bad core k1 fixture pubkey")
    }
    let d32 = @codec.CanonicalReader::new(dig).read_digest32() catch {
      _ => abort("Bad core k1 fixture digest")
    }
    let r = @field.FnSecp256k1::from_be_bytes(slice_bytes_wp(sig, 0, 32)).unwrap()
    let s = @field.FnSecp256k1::from_be_bytes(slice_bytes_wp(sig, 32, 32)).unwrap()
    let pol : @ecdsa.LowSPolicy = if profile == "CoreSecp256k1StrictLowS" {
      StrictLowS
    } else {
      AllowHighS
    }
    match @ecdsa.verify_core_secp256k1(q, d32, r, s, pol) {
      Valid => return ("Valid", 0, "Valid", -1)
      Invalid(reason) => return ("InvalidSignature", 4003, reason.reason_code(), -1)
    }
  }
  if api == "verify_core_p256" {
    let q = match @curve.AffinePointP256::from_sec1_bytes(pk) {
      Ok(pt) => pt
      Err(_) => abort("Bad core p256 fixture pubkey")
    }
    let d32 = @codec.CanonicalReader::new(dig).read_digest32() catch {
      _ => abort("Bad core p256 fixture digest")
    }
    let r = @field.FnP256::from_be_bytes(slice_bytes_wp(sig, 0, 32)).unwrap()
    let s = @field.FnP256::from_be_bytes(slice_bytes_wp(sig, 32, 32)).unwrap()
    let pol : @ecdsa.LowSPolicy = if profile == "CoreP256StrictLowS" {
      StrictLowS
    } else {
      AllowHighS
    }
    match @ecdsa.verify_core_p256(q, d32, r, s, pol) {
      Valid => return ("Valid", 0, "Valid", -1)
      Invalid(reason) => return ("InvalidSignature", 4003, reason.reason_code(), -1)
    }
  }
  if api == "verify_secp256k1_cip49" {
    match @ecdsa.verify_secp256k1_cip49(pk, dig, sig) {
      Valid => return ("Valid", 0, "Valid", 0)
      InvalidSignature(r) => return ("InvalidSignature", 4003, r, 1)
      MalformedInputError(c, r) => return ("MalformedInputError", c.code(), r, 2)
    }
  }
  let res : @ecdsa.ProfileVerifyResult = match api {
    "verify_secp256k1_cip49_typed" =>
      @ecdsa.verify_secp256k1_cip49_typed(pk, dig, sig).to_profile_result()
    "verify_secp256k1_bitcoin_der" =>
      @ecdsa.verify_secp256k1_bitcoin_der(pk, dig, sig)
    "verify_secp256k1_der" => @ecdsa.verify_secp256k1_der(pk, dig, sig)
    "verify_p256_der" => @ecdsa.verify_p256_der(pk, dig, sig)
    "verify_p256_fips_custody" => @ecdsa.verify_p256_fips_custody(pk, dig, sig)
    "verify_secp256k1_p1363" => @ecdsa.verify_secp256k1_p1363(pk, dig, sig)
    "verify_p256_p1363" => @ecdsa.verify_p256_p1363(pk, dig, sig)
    "verify_profile" => @ecdsa.verify_profile(profile_id, pk, dig, sig)
    "verify_profile_typed" => {
      let prof = match @ecdsa.EcdsaProfile::parse(profile_id) {
        Ok(p) => p
        Err(_) => abort("Bad profile_id for verify_profile_typed: " + profile_id)
      }
      @ecdsa.verify_profile_typed(prof, pk, dig, sig).to_result()
    }
    _ => abort("Unknown API in precedence matrix: " + api)
  }
  let c_abi = if c_abi_profile == "none" {
    -1
  } else {
    wp_c_abi_from_outcome(res.outcome())
  }
  (wp_outcome_label(res.outcome()), res.code().code(), res.reason_code(), c_abi)
}

///|
fn check_precedence_gate_against_matrix(
  raw_json : String,
  flip_key_sig_order_on_id : String,
) -> Result[Int, String] {
  let root = json_obj(
    @json.parse(raw_json) catch {
      _ => return Err("Failed to parse verification-precedence-v032.json")
    },
    "precedence",
  )
  let pinned_sha = json_str(root, "matrix_payload_sha256", "precedence")
  let dispatch = json_arr(
    match root.get("native_abi_dispatch") {
      Some(v) => v
      None => return Err("Missing native_abi_dispatch")
    },
    "precedence.native_abi_dispatch",
  )
  let rows = json_arr(
    match root.get("rows") {
      Some(v) => v
      None => return Err("Missing rows")
    },
    "precedence.rows",
  )
  let declared_count = json_int(root, "row_count", "precedence")
  if rows.length() != declared_count {
    return Err("row_count mismatch")
  }
  // Recompute canonical SHA-256 self-pin
  let canon = StringBuilder(capacity=8192)
  for i = 0; i < dispatch.length(); i = i + 1 {
    let e = json_obj(dispatch[i], "dispatch")
    canon.write_string("NATIVE:")
    canon.write_string(json_int(e, "code", "dispatch").to_string())
    canon.write_string("|")
    canon.write_string(json_str(e, "name", "dispatch"))
    canon.write_string("|")
    canon.write_string(json_str(e, "classification", "dispatch"))
    canon.write_string("|")
    canon.write_string(json_int(e, "max_fallbacks", "dispatch").to_string())
    canon.write_string("\n")
  }
  for i = 0; i < rows.length(); i = i + 1 {
    let r = json_obj(rows[i], "row")
    let id = json_str(r, "id", "row")
    let api = json_str(r, "api", "row")
    let curve = json_str(r, "curve", "row")
    let profile = json_str(r, "profile", "row")
    let stage = json_str(r, "stage", "row")
    let before_key = json_bool(r, "decided_before_key_use", "row")
    let req_key = json_bool(r, "requires_key_check_first", "row")
    let max_dec = json_int(r, "max_decompressions", "row")
    let max_nat = json_int(r, "max_native_verify_calls", "row")
    let max_port = json_int(r, "max_portable_reverify_calls", "row")
    let fix = json_obj(r.get("fixture").unwrap(), "row.fixture")
    let exp = json_obj(r.get("expected").unwrap(), "row.expected")
    let pk_hex = json_str(fix, "pubkey_hex", "fixture")
    let dig_hex = json_str(fix, "digest_hex", "fixture")
    let sig_hex = json_str(fix, "sig_hex", "fixture")
    let prof_id = json_str(fix, "profile_id", "fixture")
    let exp_outcome = json_str(exp, "outcome", "expected")
    let exp_code = json_int(exp, "protocol_code", "expected")
    let exp_reason = json_str(exp, "reason_code", "expected")
    let exp_c_abi_prof = json_str(exp, "c_abi_profile", "expected")
    let exp_c_abi = json_int(exp, "c_abi_outcome", "expected")
    canon.write_string(id)
    canon.write_string("|")
    canon.write_string(api)
    canon.write_string("|")
    canon.write_string(curve)
    canon.write_string("|")
    canon.write_string(profile)
    canon.write_string("|")
    canon.write_string(stage)
    canon.write_string("|")
    canon.write_string(if before_key { "1" } else { "0" })
    canon.write_string("|")
    canon.write_string(if req_key { "1" } else { "0" })
    canon.write_string("|")
    canon.write_string(max_dec.to_string())
    canon.write_string("|")
    canon.write_string(max_nat.to_string())
    canon.write_string("|")
    canon.write_string(max_port.to_string())
    canon.write_string("|")
    canon.write_string(pk_hex)
    canon.write_string("|")
    canon.write_string(dig_hex)
    canon.write_string("|")
    canon.write_string(sig_hex)
    canon.write_string("|")
    canon.write_string(exp_outcome)
    canon.write_string("|")
    canon.write_string(exp_code.to_string())
    canon.write_string("|")
    canon.write_string(exp_reason)
    canon.write_string("|")
    canon.write_string(exp_c_abi.to_string())
    canon.write_string("\n")

    let (act_outcome, act_code, act_reason, act_c_abi) = if id ==
      flip_key_sig_order_on_id {
      // Negative control: simulate an implementation that checks DER signature before pubkey
      ("MalformedInputError", 1002, "MalformedDerSignature", 2)
    } else {
      eval_precedence_matrix_row(
        api, profile, prof_id, pk_hex, dig_hex, sig_hex, exp_c_abi_prof,
      )
    }
    if act_outcome != exp_outcome ||
      act_code != exp_code ||
      act_reason != exp_reason ||
      act_c_abi != exp_c_abi {
      return Err(
        "Precedence mismatch on row " +
        id +
        ": expected=(" +
        exp_outcome +
        "," +
        exp_code.to_string() +
        "," +
        exp_reason +
        ",c_abi=" +
        exp_c_abi.to_string() +
        ") actual=(" +
        act_outcome +
        "," +
        act_code.to_string() +
        "," +
        act_reason +
        ",c_abi=" +
        act_c_abi.to_string() +
        ")",
      )
    }
  }
  let live_sha = @codec.sha256_hex(ascii_bytes_wp(canon.to_string()))
  if live_sha != pinned_sha {
    return Err(
      "Matrix SHA-256 self-pin mismatch: expected=" +
      pinned_sha +
      " actual=" +
      live_sha,
    )
  }
  Ok(rows.length())
}

///|
test "V032-H-009: verification-precedence-v032.json SHA-256 pin, all 65 compound-invalid rows, and negative-control flip gate" {
  let raw = read_receipt_file("verification-precedence-v032.json")
  match check_precedence_gate_against_matrix(raw, "") {
    Ok(n) => assert_eq(n, 65)
    Err(e) => abort(e)
  }
  // Negative control 1: flipping key-vs-DER precedence on a compound-invalid fixture MUST fail the gate
  match
    check_precedence_gate_against_matrix(
      raw, "btc_der_offcurve_pk_and_bad_der",
    ) {
    Err(msg) => assert_true(msg.contains("btc_der_offcurve_pk_and_bad_der"))
    Ok(_) => abort("Negative control failed: flipped key/DER precedence was not rejected")
  }
  // Negative control 2: flipping a key+r>=n compound-invalid row on P-256 MUST fail the gate
  match
    check_precedence_gate_against_matrix(
      raw, "p256_der_offcurve_pk_and_r_ge_n",
    ) {
    Err(msg) => assert_true(msg.contains("p256_der_offcurve_pk_and_r_ge_n"))
    Ok(_) => abort("Negative control failed: flipped P-256 key/range precedence was not rejected")
  }
  // Negative control 3: mutating the pinned SHA-256 digest MUST fail the gate
  let tampered = raw.replace(
    old="\"matrix_payload_sha256\": \"",
    new="\"matrix_payload_sha256\": \"0",
  )
  match check_precedence_gate_against_matrix(tampered, "") {
    Err(msg) => assert_true(msg.contains("SHA-256 self-pin mismatch"))
    Ok(_) => abort("Negative control failed: tampered matrix digest was accepted")
  }
}

///|
fn read_repo_file_bytes(rel_path : String) -> Bytes {
  let prefixes = ["../../", "../../../", ""]
  for prefix in prefixes {
    let path = prefix + rel_path
    let content : Bytes? = try {
      Some(@fs.read_file_to_bytes(path))
    } catch {
      _ => None
    }
    match content {
      Some(b) => return b
      None => ()
    }
  }
  abort("Could not locate repo file: " + rel_path)
}

///|
fn json_double(m : Map[String, Json], key : String, ctx : String) -> Double {
  match m.get(key) {
    Some(Number(n, ..)) => n
    _ => abort("Expected JSON number field '" + key + "' at " + ctx)
  }
}

///|
fn check_fast_reject_benchmark_gate(raw_json : String) -> Result[Int, String] {
  let root = json_obj(
    @json.parse(raw_json) catch {
      _ => return Err("Failed to parse wycheproof-fast-reject-v032.json")
    },
    "fast_reject",
  )
  let gate = json_obj(
    match root.get("comparative_claim_gate") {
      Some(v) => v
      None => return Err("Missing comparative_claim_gate")
    },
    "comparative_claim_gate",
  )
  if !json_bool(gate, "comparative_claim_allowed", "gate") ||
    !json_bool(gate, "all_transcripts_identical", "gate") ||
    !json_bool(gate, "all_corpora_matched", "gate") ||
    !json_bool(gate, "native_abi_codes_preserved_0_to_3", "gate") ||
    json_bool(gate, "sfj_infinity_code_allocated", "gate") {
    return Err("comparative_claim_gate blocked comparative claim")
  }
  // Verify pinned precedence matrix file SHA-256 matches live disk artifact
  let prec_rec = json_obj(
    match root.get("precedence_matrix_receipt") {
      Some(v) => v
      None => return Err("Missing precedence_matrix_receipt")
    },
    "precedence_matrix_receipt",
  )
  let prec_path = json_str(prec_rec, "path", "prec_rec")
  let prec_expected_sha = json_str(prec_rec, "file_sha256", "prec_rec")
  let prec_live_sha = @codec.sha256_hex(read_repo_file_bytes(prec_path))
  if prec_live_sha != prec_expected_sha {
    return Err("Precedence receipt file SHA-256 mismatch")
  }
  // Verify native_runner matched self-check checksum
  let nr = json_obj(
    match root.get("native_runner_matched") {
      Some(v) => v
      None => return Err("Missing native_runner_matched")
    },
    "native_runner_matched",
  )
  if json_int(nr, "self_check_checksum_baseline", "nr") !=
    json_int(nr, "self_check_checksum_candidate", "nr") {
    return Err("native_runner self_check_checksum mismatch")
  }
  // Verify every slice has matching transcripts, live corpus SHA-256, medians/tails, and stage call counts
  let slices = json_arr(
    match root.get("slices") {
      Some(v) => v
      None => return Err("Missing slices")
    },
    "slices",
  )
  let mut saw_valid = false
  let mut saw_invalid = false
  let mut saw_full = false
  let corpus_cache : Map[String, String] = Map([])
  for i = 0; i < slices.length(); i = i + 1 {
    let s = json_obj(slices[i], "slice")
    let sid = json_str(s, "slice_id", "slice")
    let kind = json_str(s, "slice_kind", "slice")
    if kind == "valid_only" {
      saw_valid = true
    } else if kind == "invalid_only" {
      saw_invalid = true
    } else if kind == "full_corpus" {
      saw_full = true
    } else {
      return Err("Unknown slice_kind on " + sid)
    }
    let batches = json_int(s, "batches", "slice")
    if batches < 25 {
      return Err("Insufficient sample count on " + sid)
    }
    if !json_bool(s, "per_vector_results_identical", "slice") {
      return Err("per_vector_results_identical is false on " + sid)
    }
    let tx_b = json_str(s, "transcript_sha256_baseline", "slice")
    let tx_c = json_str(s, "transcript_sha256_candidate", "slice")
    if tx_b.length() != 64 || tx_b != tx_c {
      return Err("Transcript mismatch on slice " + sid)
    }
    let cfile = json_str(s, "corpus_file", "slice")
    let csha_rec = json_str(s, "corpus_sha256", "slice")
    let csha_live = match corpus_cache.get(cfile) {
      Some(h) => h
      None => {
        let h = @codec.sha256_hex(read_repo_file_bytes(cfile))
        corpus_cache.set(cfile, h)
        h
      }
    }
    if csha_rec != csha_live {
      return Err("Corpus SHA-256 mismatch on slice " + sid)
    }
    let base_o = json_obj(s.get("baseline").unwrap(), "slice.baseline")
    let cand_o = json_obj(s.get("candidate").unwrap(), "slice.candidate")
    if json_double(base_o, "median_ms", "base") <= 0.0 ||
      json_double(base_o, "p95_ms", "base") <= 0.0 ||
      json_double(cand_o, "median_ms", "cand") <= 0.0 ||
      json_double(cand_o, "p95_ms", "cand") <= 0.0 {
      return Err("Invalid timing distribution on " + sid)
    }
    let base_st = json_obj(base_o.get("stage_call_counts").unwrap(), "base.stages")
    let cand_st = json_obj(cand_o.get("stage_call_counts").unwrap(), "cand.stages")
    let _ = json_int(base_st, "decompress_calls", "base.stages")
    let _ = json_int(base_st, "native_verify_ffi_calls", "base.stages")
    let _ = json_int(base_st, "portable_reverify_calls", "base.stages")
    let _ = json_int(cand_st, "decompress_calls", "cand.stages")
    let _ = json_int(cand_st, "native_verify_ffi_calls", "cand.stages")
    let cand_port = json_int(cand_st, "portable_reverify_calls", "cand.stages")
    if cand_port != 0 {
      return Err("Candidate portable_reverify_calls != 0 on " + sid)
    }
  }
  if !(saw_valid && saw_invalid && saw_full) {
    return Err("Missing required valid_only / invalid_only / full_corpus slice coverage")
  }
  Ok(slices.length())
}

///|
test "V032-H-013: wycheproof-fast-reject-v032.json matched slices, live corpus pins, and negative controls" {
  let raw = read_receipt_file("wycheproof-fast-reject-v032.json")
  match check_fast_reject_benchmark_gate(raw) {
    Ok(n) => assert_eq(n, 16)
    Err(e) => abort(e)
  }
  // Negative control 1: candidate per-vector result mismatch MUST block comparative claim
  let bad_tx = raw.replace(
    old="\"transcript_sha256_candidate\": \"a2003fd2",
    new="\"transcript_sha256_candidate\": \"00000000",
  )
  match check_fast_reject_benchmark_gate(bad_tx) {
    Err(msg) => assert_true(msg.contains("Transcript mismatch"))
    Ok(_) => abort("Negative control failed: transcript mismatch did not block comparative claim")
  }
  // Negative control 2: mismatched corpus digest MUST block comparative claim
  let bad_corpus = raw.replace(
    old="\"corpus_sha256\": \"d3729ce8",
    new="\"corpus_sha256\": \"ffffffff",
  )
  match check_fast_reject_benchmark_gate(bad_corpus) {
    Err(msg) => assert_true(msg.contains("Corpus SHA-256 mismatch"))
    Ok(_) => abort("Negative control failed: mismatched corpus did not block comparative claim")
  }
  // Negative control 3: mismatched native_runner checksum MUST block comparative claim
  let bad_ck = raw.replace(
    old="\"self_check_checksum_candidate\": 1305428567",
    new="\"self_check_checksum_candidate\": 1305428568",
  )
  match check_fast_reject_benchmark_gate(bad_ck) {
    Err(msg) => assert_true(msg.contains("self_check_checksum mismatch"))
    Ok(_) => abort("Negative control failed: checksum mismatch did not block comparative claim")
  }
}
