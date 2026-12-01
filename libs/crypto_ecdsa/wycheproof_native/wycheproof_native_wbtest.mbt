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
