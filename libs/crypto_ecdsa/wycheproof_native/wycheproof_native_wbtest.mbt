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
/// Real Silverfire C11 ABI FFI bindings (`ffi/c/src/silverfire_client.c` via
/// `sf_c_abi_bridge.c`) used by the `V032-H-009` / `R1-16` precedence gate.
/// Zero outcome inference: every C ABI row is verified against live
/// `sf_ecdsa_verify` (and `sf_ecdsa_verify_cip49` on 33/32/64 CIP-49 rows)
/// over real SFMT v1 AF_UNIX socketpairs to a freshly built `selune_mcw.exe`.
extern "c" fn ffi_wp_sf_c_abi_version() -> Int = "wp_sf_c_abi_version"

///|
extern "c" fn ffi_wp_sf_c_abi_layout_ok() -> Int = "wp_sf_c_abi_layout_ok"

///|
#borrow(out_buf)
extern "c" fn ffi_wp_sf_c_abi_resolve_or_build_worker(
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "wp_sf_c_abi_resolve_or_build_worker"

///|
#borrow(out_buf)
extern "c" fn ffi_wp_sf_get_artifact_store_dir(
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "wp_sf_get_artifact_store_dir"

///|
#borrow(worker_path)
extern "c" fn ffi_wp_sf_c_abi_open(
  worker_path : Bytes,
  worker_path_len : Int,
) -> Int = "wp_sf_c_abi_open"

///|
extern "c" fn ffi_wp_sf_c_abi_close() -> Int = "wp_sf_c_abi_close"

///|
#borrow(pk, dig, sig)
extern "c" fn ffi_wp_sf_c_abi_verify(
  profile_id : Int,
  pk : Bytes,
  pk_len : Int,
  dig : Bytes,
  dig_len : Int,
  sig : Bytes,
  sig_len : Int,
) -> Int = "wp_sf_c_abi_verify"

///|
let wp_c_abi_worker_path_cache : Ref[Bytes] = { val: b"" }

///|
fn wp_c_abi_open_live_context() -> Result[Unit, String] {
  let abi_ver = ffi_wp_sf_c_abi_version()
  if abi_ver != 0x00010000 {
    return Err(
      "Unexpected Silverfire C ABI version: " + abi_ver.to_string(),
    )
  }
  if ffi_wp_sf_c_abi_layout_ok() != 1 {
    return Err("Silverfire C ABI layout check failed")
  }
  if wp_c_abi_worker_path_cache.val.length() == 0 {
    let buf : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
    let n = ffi_wp_sf_c_abi_resolve_or_build_worker(buf, 4096)
    if n <= 0 {
      return Err(
        "Failed to resolve or build selune_mcw worker binary (rc=" +
        n.to_string() +
        ")",
      )
    }
    let out = FixedArray::make(n, b'\x00')
    for i = 0; i < n; i = i + 1 {
      out[i] = buf[i]
    }
    wp_c_abi_worker_path_cache.val = Bytes::from_array(out)
  }
  let p = wp_c_abi_worker_path_cache.val
  let st = ffi_wp_sf_c_abi_open(p, p.length())
  if st != 0 {
    return Err("sf_context_open failed with sf_status_t=" + st.to_string())
  }
  Ok(())
}

///|
fn wp_c_abi_profile_code(profile_name : String) -> Result[Int, String] {
  match profile_name {
    "none" => Ok(0)
    "SF_PROFILE_SECP256K1_CIP49" => Ok(1)
    "SF_PROFILE_SECP256K1_BITCOIN_DER" => Ok(2)
    "SF_PROFILE_P256_DER" => Ok(3)
    _ => Err("Unknown c_abi_profile: " + profile_name)
  }
}

///|
fn wp_write_canon_field(sb : StringBuilder, s : String) -> Unit {
  sb.write_string(s.length().to_string())
  sb.write_string(":")
  sb.write_string(s)
  sb.write_string("|")
}

///|
fn wp_write_canon_str_list(
  sb : StringBuilder,
  arr : Array[Json],
  ctx : String,
) -> Result[Unit, String] {
  sb.write_string("[")
  sb.write_string(arr.length().to_string())
  sb.write_string(":")
  for i = 0; i < arr.length(); i = i + 1 {
    match arr[i] {
      String(s) => wp_write_canon_field(sb, s)
      _ => return Err("Expected string array element at " + ctx)
    }
  }
  sb.write_string("]|")
  Ok(())
}

///|
fn wp_write_canon_int_list(
  sb : StringBuilder,
  arr : Array[Json],
  ctx : String,
) -> Result[Unit, String] {
  sb.write_string("[")
  sb.write_string(arr.length().to_string())
  sb.write_string(":")
  for i = 0; i < arr.length(); i = i + 1 {
    match arr[i] {
      Number(n, ..) => wp_write_canon_field(sb, n.to_int().to_string())
      _ => return Err("Expected int array element at " + ctx)
    }
  }
  sb.write_string("]|")
  Ok(())
}

///|
fn wp_compute_precedence_canonical_sha256(
  root : Map[String, Json],
) -> Result[String, String] {
  let schema_ver = json_str(root, "schema_version", "precedence")
  let req_id = json_str(root, "requirement_id", "precedence")
  let base_head = json_str(root, "baseline_git_head", "precedence")
  let pub_pol = json_str(root, "public_precedence_policy", "precedence")
  let executed_targets = json_arr(
    match root.get("executed_targets") {
      Some(v) => v
      None => return Err("Missing executed_targets")
    },
    "precedence.executed_targets",
  )
  let c_abi_coverage = json_str(root, "c_abi_coverage", "precedence")
  let declared_count = json_int(root, "row_count", "precedence")
  let abi_pol = json_obj(
    match root.get("internal_native_abi_policy") {
      Some(v) => v
      None => return Err("Missing internal_native_abi_policy")
    },
    "precedence.internal_native_abi_policy",
  )
  let preserved_codes = json_arr(
    match abi_pol.get("preserved_codes") {
      Some(v) => v
      None => return Err("Missing preserved_codes")
    },
    "abi_pol.preserved_codes",
  )
  let c_abi_table = json_obj(
    match root.get("c_abi_outcome_table") {
      Some(v) => v
      None => return Err("Missing c_abi_outcome_table")
    },
    "precedence.c_abi_outcome_table",
  )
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
  if rows.length() != declared_count {
    return Err("row_count mismatch")
  }
  let canon = StringBuilder(capacity=32768)
  canon.write_string("HEADER:")
  wp_write_canon_field(canon, schema_ver)
  wp_write_canon_field(canon, req_id)
  wp_write_canon_field(canon, base_head)
  wp_write_canon_field(canon, pub_pol)
  match
    wp_write_canon_str_list(canon, executed_targets, "precedence.executed_targets") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  wp_write_canon_field(canon, c_abi_coverage)
  wp_write_canon_field(canon, declared_count.to_string())
  canon.write_string("\n")

  canon.write_string("POLICY:")
  match wp_write_canon_int_list(canon, preserved_codes, "preserved_codes") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  wp_write_canon_field(
    canon,
    json_int(abi_pol, "backend_unavailable_code", "abi_pol").to_string(),
  )
  wp_write_canon_field(
    canon,
    if json_bool(abi_pol, "sfj_infinity_allocated", "abi_pol") {
      "1"
    } else {
      "0"
    },
  )
  canon.write_string("\n")

  canon.write_string("C_ABI_TABLE:")
  wp_write_canon_field(canon, json_str(c_abi_table, "0", "c_abi_table"))
  wp_write_canon_field(canon, json_str(c_abi_table, "1", "c_abi_table"))
  wp_write_canon_field(canon, json_str(c_abi_table, "2", "c_abi_table"))
  canon.write_string("\n")

  for i = 0; i < dispatch.length(); i = i + 1 {
    let e = json_obj(dispatch[i], "dispatch")
    canon.write_string("NATIVE:")
    wp_write_canon_field(canon, json_int(e, "code", "dispatch").to_string())
    wp_write_canon_field(canon, json_str(e, "name", "dispatch"))
    wp_write_canon_field(canon, json_str(e, "classification", "dispatch"))
    wp_write_canon_field(
      canon,
      json_int(e, "max_fallbacks", "dispatch").to_string(),
    )
    wp_write_canon_field(canon, json_str(e, "action", "dispatch"))
    canon.write_string("\n")
  }

  for i = 0; i < rows.length(); i = i + 1 {
    let r = json_obj(rows[i], "row")
    let targets = json_arr(
      match r.get("targets") {
        Some(v) => v
        None => return Err("Missing targets on row")
      },
      "row.targets",
    )
    let violated = json_arr(
      match r.get("violated_checks") {
        Some(v) => v
        None => return Err("Missing violated_checks on row")
      },
      "row.violated_checks",
    )
    let stages = json_obj(
      match r.get("expected_stages") {
        Some(v) => v
        None => return Err("Missing expected_stages on row")
      },
      "row.expected_stages",
    )
    let fix = json_obj(r.get("fixture").unwrap(), "row.fixture")
    let exp = json_obj(r.get("expected").unwrap(), "row.expected")

    canon.write_string("ROW:")
    wp_write_canon_field(canon, json_str(r, "id", "row"))
    wp_write_canon_field(canon, json_str(r, "api", "row"))
    match wp_write_canon_str_list(canon, targets, "row.targets") {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    wp_write_canon_field(canon, json_str(r, "curve", "row"))
    wp_write_canon_field(canon, json_str(r, "profile", "row"))
    wp_write_canon_field(canon, json_str(r, "stage", "row"))
    match wp_write_canon_str_list(canon, violated, "row.violated_checks") {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    wp_write_canon_field(
      canon,
      if json_bool(r, "decided_before_key_use", "row") { "1" } else { "0" },
    )
    wp_write_canon_field(
      canon,
      if json_bool(r, "requires_key_check_first", "row") { "1" } else { "0" },
    )
    wp_write_canon_field(
      canon,
      json_int(r, "max_decompressions", "row").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(r, "max_native_verify_calls", "row").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(r, "max_portable_reverify_calls", "row").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(stages, "decompress_calls", "stages").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(stages, "native_verify_calls", "stages").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(stages, "native_valid_calls", "stages").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(stages, "native_reject_calls", "stages").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(stages, "portable_fallback_calls", "stages").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(stages, "portable_reverify_calls", "stages").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(stages, "infinity_disambig_calls", "stages").to_string(),
    )
    wp_write_canon_field(canon, json_str(fix, "profile_id", "fixture"))
    wp_write_canon_field(canon, json_str(fix, "pubkey_hex", "fixture"))
    wp_write_canon_field(canon, json_str(fix, "digest_hex", "fixture"))
    wp_write_canon_field(canon, json_str(fix, "sig_hex", "fixture"))
    wp_write_canon_field(canon, json_str(exp, "outcome", "expected"))
    wp_write_canon_field(
      canon,
      json_int(exp, "protocol_code", "expected").to_string(),
    )
    wp_write_canon_field(canon, json_str(exp, "reason_code", "expected"))
    wp_write_canon_field(canon, json_str(exp, "c_abi_profile", "expected"))
    wp_write_canon_field(
      canon,
      json_int(exp, "c_abi_outcome", "expected").to_string(),
    )
    wp_write_canon_field(canon, json_str(exp, "c_abi_outcome_name", "expected"))
    canon.write_string("\n")
  }
  Ok(@codec.sha256_hex(ascii_bytes_wp(canon.to_string())))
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
) -> (String, Int, String, Int, @ecdsa.VerifyStageSnapshot) {
  if api == "verify_profile_hex_json" {
    @ecdsa.verify_stage_counters_reset()
    let jstr = @ecdsa.verify_profile_hex_json(
      profile_id, pubkey_hex, digest_hex, sig_hex,
    )
    let snap = @ecdsa.verify_stage_counters_snapshot()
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
      snap,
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
  // Execute the REAL exported Silverfire C11 ABI (`sf_ecdsa_verify` and
  // `sf_ecdsa_verify_cip49`) whenever this row declares a C ABI profile.
  let c_abi = match wp_c_abi_profile_code(c_abi_profile) {
    Ok(0) => -1
    Ok(prof_code) =>
      ffi_wp_sf_c_abi_verify(
        prof_code,
        pk,
        pk.length(),
        dig,
        dig.length(),
        sig,
        sig.length(),
      )
    Err(e) => abort(e)
  }
  if api == "verify_schnorr_secp256k1" {
    @ecdsa.verify_stage_counters_reset()
    let out = @ecdsa.verify_schnorr_secp256k1(pk, dig, sig)
    let snap = @ecdsa.verify_stage_counters_snapshot()
    match out {
      Valid => return ("Valid", 0, "Valid", c_abi, snap)
      InvalidSignature(r) =>
        return ("InvalidSignature", 4003, r.reason_code(), c_abi, snap)
      MalformedInputError(d) =>
        return ("MalformedInputError", d.code().code(), d.reason_code(), c_abi, snap)
    }
  }
  if api == "verify_schnorr_secp256k1_bip340" {
    @ecdsa.verify_stage_counters_reset()
    let out = @ecdsa.verify_schnorr_secp256k1_bip340(pk, dig, sig)
    let snap = @ecdsa.verify_stage_counters_snapshot()
    match out {
      Valid => return ("Valid", 0, "Valid", c_abi, snap)
      InvalidSignature(r) => return ("InvalidSignature", 4003, r, c_abi, snap)
      MalformedInputError(c, r) =>
        return ("MalformedInputError", c.code(), r, c_abi, snap)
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
    @ecdsa.verify_stage_counters_reset()
    let out = @ecdsa.verify_core_secp256k1(q, d32, r, s, pol)
    let snap = @ecdsa.verify_stage_counters_snapshot()
    match out {
      Valid => return ("Valid", 0, "Valid", c_abi, snap)
      Invalid(reason) =>
        return ("InvalidSignature", 4003, reason.reason_code(), c_abi, snap)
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
    @ecdsa.verify_stage_counters_reset()
    let out = @ecdsa.verify_core_p256(q, d32, r, s, pol)
    let snap = @ecdsa.verify_stage_counters_snapshot()
    match out {
      Valid => return ("Valid", 0, "Valid", c_abi, snap)
      Invalid(reason) =>
        return ("InvalidSignature", 4003, reason.reason_code(), c_abi, snap)
    }
  }
  if api == "verify_secp256k1_cip49" {
    @ecdsa.verify_stage_counters_reset()
    let out = @ecdsa.verify_secp256k1_cip49(pk, dig, sig)
    let snap = @ecdsa.verify_stage_counters_snapshot()
    match out {
      Valid => return ("Valid", 0, "Valid", c_abi, snap)
      InvalidSignature(r) => return ("InvalidSignature", 4003, r, c_abi, snap)
      MalformedInputError(c, r) =>
        return ("MalformedInputError", c.code(), r, c_abi, snap)
    }
  }
  @ecdsa.verify_stage_counters_reset()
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
  let snap = @ecdsa.verify_stage_counters_snapshot()
  (wp_outcome_label(res.outcome()), res.code().code(), res.reason_code(), c_abi, snap)
}

///|
/// Independent code-side pin of the complete v2 canonical SHA-256 of
/// `receipts/verification-precedence-v032.json` so co-mutating the receipt
/// payload and its JSON `matrix_payload_sha256` field simultaneously is caught.
let k_pinned_precedence_matrix_sha256 : String = "256143745abf6575ed85fa1136e0af01132fbcba86ecd6c8e977c9ce2dc7d97f"

///|
let k_expected_precedence_executed_targets : Array[String] = [
  "native", "wasm-gc", "wasm", "js",
]

///|
fn wp_check_executed_targets_exact(
  arr : Array[Json],
  ctx : String,
) -> Result[Array[String], String] {
  if arr.length() != k_expected_precedence_executed_targets.length() {
    return Err("executed_targets cardinality mismatch at " + ctx)
  }
  let out : Array[String] = []
  for i = 0; i < arr.length(); i = i + 1 {
    match arr[i] {
      String(t) => {
        if t != k_expected_precedence_executed_targets[i] {
          return Err("Unexpected or untested target '" + t + "' in " + ctx)
        }
        out.push(t)
      }
      _ => return Err("Expected string in executed_targets at " + ctx)
    }
  }
  Ok(out)
}

///|
fn check_precedence_digest_only(
  raw_json : String,
  expected_independent_sha : String,
) -> Result[String, String] {
  let root = json_obj(
    @json.parse(raw_json) catch {
      _ => return Err("Failed to parse verification-precedence-v032.json")
    },
    "precedence",
  )
  let pinned_sha = json_str(root, "matrix_payload_sha256", "precedence")
  let live_sha = match wp_compute_precedence_canonical_sha256(root) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  if live_sha != pinned_sha {
    return Err(
      "Matrix SHA-256 self-pin mismatch: expected=" +
      pinned_sha +
      " actual=" +
      live_sha,
    )
  }
  if expected_independent_sha != "" && live_sha != expected_independent_sha {
    return Err(
      "Matrix independent SHA-256 pin mismatch: pinned_const=" +
      expected_independent_sha +
      " actual=" +
      live_sha,
    )
  }
  Ok(live_sha)
}

///|
fn check_precedence_gate_against_matrix(
  raw_json : String,
  flip_key_sig_order_on_id : String,
  inject_c_abi_mismatch_on_id : String,
  inject_extra_decomp_on_id : String,
  inject_extra_fallback_on_id : String,
  expected_independent_sha : String,
) -> Result[(Int, Int), String] {
  let root = json_obj(
    @json.parse(raw_json) catch {
      _ => return Err("Failed to parse verification-precedence-v032.json")
    },
    "precedence",
  )
  let pinned_sha = json_str(root, "matrix_payload_sha256", "precedence")
  let live_sha = match wp_compute_precedence_canonical_sha256(root) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  if live_sha != pinned_sha {
    return Err(
      "Matrix SHA-256 self-pin mismatch: expected=" +
      pinned_sha +
      " actual=" +
      live_sha,
    )
  }
  if expected_independent_sha != "" && live_sha != expected_independent_sha {
    return Err(
      "Matrix independent SHA-256 pin mismatch: pinned_const=" +
      expected_independent_sha +
      " actual=" +
      live_sha,
    )
  }
  let rows = json_arr(
    match root.get("rows") {
      Some(v) => v
      None => return Err("Missing rows")
    },
    "precedence.rows",
  )
  let c_abi_cov = json_str(root, "c_abi_coverage", "precedence")
  if c_abi_cov != "native_only" {
    return Err("Expected c_abi_coverage == native_only, got: " + c_abi_cov)
  }
  let exec_targets_json = json_arr(
    match root.get("executed_targets") {
      Some(v) => v
      None => return Err("Missing executed_targets")
    },
    "precedence.executed_targets",
  )
  let exec_targets = match
    wp_check_executed_targets_exact(
      exec_targets_json,
      "precedence.executed_targets",
    ) {
    Ok(ts) => ts
    Err(e) => return Err(e)
  }
  let exec_target_set : Map[String, Bool] = Map([])
  for t in exec_targets {
    exec_target_set.set(t, true)
  }
  let declared_count = json_int(root, "row_count", "precedence")
  if rows.length() != declared_count {
    return Err("row_count mismatch")
  }
  match wp_c_abi_open_live_context() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let seen_ids : Map[String, Bool] = Map([])
  let mut c_abi_live_calls = 0
  let mut gate_err : String? = None
  for i = 0; i < rows.length() && gate_err is None; i = i + 1 {
    let r = json_obj(rows[i], "row")
    let id = json_str(r, "id", "row")
    if seen_ids.contains(id) {
      gate_err = Some("Duplicate precedence row id: " + id)
      continue
    }
    seen_ids.set(id, true)
    let row_targets = json_arr(
      match r.get("targets") {
        Some(v) => v
        None => {
          gate_err = Some("Missing targets on row: " + id)
          continue
        }
      },
      "row.targets",
    )
    if row_targets.length() == 0 {
      gate_err = Some("Empty targets on row: " + id)
      continue
    }
    let seen_rt : Map[String, Bool] = Map([])
    let mut bad_target : String? = None
    for j = 0; j < row_targets.length(); j = j + 1 {
      match row_targets[j] {
        String(t) =>
          if !exec_target_set.contains(t) {
            bad_target = Some("Untested target '" + t + "' on row " + id)
            break
          } else if seen_rt.contains(t) {
            bad_target = Some("Duplicate target '" + t + "' on row " + id)
            break
          } else {
            seen_rt.set(t, true)
          }
        _ => {
          bad_target = Some("Non-string target on row " + id)
          break
        }
      }
    }
    match bad_target {
      Some(err_msg) => {
        gate_err = Some(err_msg)
        continue
      }
      None => ()
    }
    let api = json_str(r, "api", "row")
    let profile = json_str(r, "profile", "row")
    let before_key = json_bool(r, "decided_before_key_use", "row")
    let max_dec = json_int(r, "max_decompressions", "row")
    let max_nat = json_int(r, "max_native_verify_calls", "row")
    let max_port = json_int(r, "max_portable_reverify_calls", "row")
    let exp_st = json_obj(r.get("expected_stages").unwrap(), "row.expected_stages")
    let exp_dec = json_int(exp_st, "decompress_calls", "stages")
    let exp_nat = json_int(exp_st, "native_verify_calls", "stages")
    let exp_nval = json_int(exp_st, "native_valid_calls", "stages")
    let exp_nrej = json_int(exp_st, "native_reject_calls", "stages")
    let exp_pfb = json_int(exp_st, "portable_fallback_calls", "stages")
    let exp_prv = json_int(exp_st, "portable_reverify_calls", "stages")
    let exp_inf = json_int(exp_st, "infinity_disambig_calls", "stages")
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

    let (act_outcome, act_code, act_reason, raw_c_abi, raw_snap) = if id ==
      flip_key_sig_order_on_id {
      (
        "MalformedInputError",
        1002,
        "MalformedDerSignature",
        2,
        @ecdsa.VerifyStageSnapshot::{
          decompress_calls: exp_dec,
          native_verify_calls: exp_nat,
          native_valid_calls: exp_nval,
          native_reject_calls: exp_nrej,
          portable_fallback_calls: exp_pfb,
          portable_reverify_calls: exp_prv,
          infinity_disambig_calls: exp_inf,
        },
      )
    } else {
      eval_precedence_matrix_row(
        api, profile, prof_id, pk_hex, dig_hex, sig_hex, exp_c_abi_prof,
      )
    }
    if exp_c_abi_prof != "none" {
      c_abi_live_calls = c_abi_live_calls + 1
    }
    let act_c_abi = if id == inject_c_abi_mismatch_on_id {
      (raw_c_abi + 1) % 3
    } else {
      raw_c_abi
    }
    let act_dec = raw_snap.decompress_calls +
      (if id == inject_extra_decomp_on_id { 1 } else { 0 })
    let act_pfb = raw_snap.portable_fallback_calls +
      (if id == inject_extra_fallback_on_id { 1 } else { 0 })
    let act_prv = raw_snap.portable_reverify_calls +
      (if id == inject_extra_fallback_on_id { 1 } else { 0 })

    if act_outcome != exp_outcome ||
      act_code != exp_code ||
      act_reason != exp_reason ||
      act_c_abi != exp_c_abi {
      gate_err = Some(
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
      continue
    }
    if act_dec != exp_dec ||
      act_dec > max_dec ||
      raw_snap.native_verify_calls != exp_nat ||
      raw_snap.native_verify_calls > max_nat ||
      raw_snap.native_valid_calls != exp_nval ||
      raw_snap.native_reject_calls != exp_nrej ||
      raw_snap.native_valid_calls + raw_snap.native_reject_calls !=
      raw_snap.native_verify_calls ||
      act_pfb != exp_pfb ||
      act_prv != exp_prv ||
      act_prv > max_port ||
      raw_snap.infinity_disambig_calls != exp_inf ||
      (before_key &&
        (act_dec != 0 ||
          raw_snap.native_verify_calls != 0 ||
          act_pfb != 0 ||
          act_prv != 0)) {
      gate_err = Some(
        "Live stage counter mismatch on row " +
        id +
        ": expected=(dec=" +
        exp_dec.to_string() +
        ",nat=" +
        exp_nat.to_string() +
        ",nval=" +
        exp_nval.to_string() +
        ",nrej=" +
        exp_nrej.to_string() +
        ",pfb=" +
        exp_pfb.to_string() +
        ",prv=" +
        exp_prv.to_string() +
        ",inf=" +
        exp_inf.to_string() +
        ") actual=(dec=" +
        act_dec.to_string() +
        ",nat=" +
        raw_snap.native_verify_calls.to_string() +
        ",nval=" +
        raw_snap.native_valid_calls.to_string() +
        ",nrej=" +
        raw_snap.native_reject_calls.to_string() +
        ",pfb=" +
        act_pfb.to_string() +
        ",prv=" +
        act_prv.to_string() +
        ",inf=" +
        raw_snap.infinity_disambig_calls.to_string() +
        ")",
      )
      continue
    }
  }
  let close_st = ffi_wp_sf_c_abi_close()
  if close_st != 0 {
    return Err("sf_context_close failed with sf_status_t=" + close_st.to_string())
  }
  match gate_err {
    Some(e) => Err(e)
    None => Ok((rows.length(), c_abi_live_calls))
  }
}

///|
test "V032-H-009: verification-precedence-v032.json real C11 ABI, live per-case stage counters, complete digest, and negative controls" {
  let raw = read_receipt_file("verification-precedence-v032.json")
  match
    check_precedence_gate_against_matrix(
      raw, "", "", "", "", k_pinned_precedence_matrix_sha256,
    ) {
    Ok((n, c_abi_n)) => {
      assert_eq(n, 65)
      assert_eq(c_abi_n, 41)
    }
    Err(e) => abort(e)
  }
  // Negative control 1: flipping key-vs-DER precedence on a compound-invalid fixture MUST fail
  match
    check_precedence_gate_against_matrix(
      raw, "btc_der_offcurve_pk_and_bad_der", "", "", "", k_pinned_precedence_matrix_sha256,
    ) {
    Err(msg) => assert_true(msg.contains("btc_der_offcurve_pk_and_bad_der"))
    Ok(_) => abort("Negative control failed: flipped key/DER precedence was not rejected")
  }
  // Negative control 2: flipping a key+r>=n compound-invalid row on P-256 MUST fail
  match
    check_precedence_gate_against_matrix(
      raw, "p256_der_offcurve_pk_and_r_ge_n", "", "", "", k_pinned_precedence_matrix_sha256,
    ) {
    Err(msg) => assert_true(msg.contains("p256_der_offcurve_pk_and_r_ge_n"))
    Ok(_) => abort("Negative control failed: flipped P-256 key/range precedence was not rejected")
  }
  // Negative control 3: real C ABI divergence on a row MUST fail
  match
    check_precedence_gate_against_matrix(
      raw, "", "btc_der_zero_r_and_high_s", "", "", k_pinned_precedence_matrix_sha256,
    ) {
    Err(msg) => assert_true(msg.contains("btc_der_zero_r_and_high_s"))
    Ok(_) => abort("Negative control failed: C ABI divergence was not rejected")
  }
  // Negative control 4: live stage-counter violation (extra decompression on pre-key row) MUST fail
  match
    check_precedence_gate_against_matrix(
      raw, "", "", "cip49_x_ge_p_and_bad_dig_sig", "", k_pinned_precedence_matrix_sha256,
    ) {
    Err(msg) => assert_true(msg.contains("Live stage counter mismatch"))
    Ok(_) => abort("Negative control failed: extra pre-key decompression was not rejected")
  }
  // Negative control 5: live stage-counter violation (portable fallback on valid native row) MUST fail
  match
    check_precedence_gate_against_matrix(
      raw, "", "", "", "btc_der_valid", k_pinned_precedence_matrix_sha256,
    ) {
    Err(msg) => assert_true(msg.contains("Live stage counter mismatch"))
    Ok(_) => abort("Negative control failed: portable fallback on native row was not rejected")
  }
  // Negative control 6: co-mutating the JSON matrix_payload_sha256 against independent code pin MUST fail
  match check_precedence_digest_only(raw, "0000000000000000000000000000000000000000000000000000000000000000") {
    Err(msg) => assert_true(msg.contains("independent SHA-256 pin mismatch"))
    Ok(_) => abort("Negative control failed: independent SHA-256 pin mismatch accepted")
  }
  // Negative control 7: mutating ANY executable or policy field MUST fail the canonical SHA-256 digest gate!
  let mutations : Array[(String, String, String)] = [
    ("matrix_payload_sha256", "\"matrix_payload_sha256\": \"", "\"matrix_payload_sha256\": \"f"),
    ("schema_version", "\"schema_version\": \"selune.verification-precedence.v1\"", "\"schema_version\": \"selune.verification-precedence.v9\""),
    ("public_precedence_policy", "\"preserve_v031_typed_and_c_abi_unchanged\"", "\"preserve_v031_typed_and_c_abi_changed\""),
    ("executed_targets", "\"executed_targets\": [\n    \"native\"", "\"executed_targets\": [\n    \"untested\""),
    ("c_abi_coverage", "\"c_abi_coverage\": \"native_only\"", "\"c_abi_coverage\": \"all_targets\""),
    ("internal_native_abi_policy", "\"sfj_infinity_allocated\": false", "\"sfj_infinity_allocated\": true"),
    ("c_abi_outcome_table", "\"0\": \"SF_VERIFY_VALID\"", "\"0\": \"SF_VERIFY_MUTATED\""),
    ("native_abi_dispatch.max_fallbacks", "\"max_fallbacks\": 0", "\"max_fallbacks\": 2"),
    ("native_abi_dispatch.classification", "\"classification\": \"terminal\"", "\"classification\": \"ambiguous\""),
    ("row.id", "\"id\": \"hex_bad_pk_beats_profile_dig_sig\"", "\"id\": \"hex_bad_pk_mutated\""),
    ("row.api", "\"api\": \"verify_profile_hex_json\"", "\"api\": \"verify_profile\""),
    ("row.targets", "\"js\"\n      ]", "\"js-mutated\"\n      ]"),
    ("row.curve", "\"curve\": \"P-256\"", "\"curve\": \"P-384\""),
    ("row.profile", "\"profile\": \"Secp256k1Cip49\"", "\"profile\": \"Secp256k1Der\""),
    ("row.stage", "\"stage\": \"hex_decode_pubkey\"", "\"stage\": \"hex_decode_digest\""),
    ("row.violated_checks", "\"invalid_pubkey_hex\"", "\"invalid_pubkey_mutated\""),
    ("row.decided_before_key_use", "\"decided_before_key_use\": true", "\"decided_before_key_use\": false"),
    ("row.requires_key_check_first", "\"requires_key_check_first\": true", "\"requires_key_check_first\": false"),
    ("row.max_decompressions", "\"max_decompressions\": 1", "\"max_decompressions\": 2"),
    ("row.max_native_verify_calls", "\"max_native_verify_calls\": 1", "\"max_native_verify_calls\": 2"),
    ("row.max_portable_reverify_calls", "\"max_portable_reverify_calls\": 0", "\"max_portable_reverify_calls\": 1"),
    ("row.expected_stages.decompress_calls", "\"decompress_calls\": 1", "\"decompress_calls\": 2"),
    ("row.expected_stages.native_verify_calls", "\"native_verify_calls\": 1", "\"native_verify_calls\": 2"),
    ("row.expected_stages.native_valid_calls", "\"native_valid_calls\": 1", "\"native_valid_calls\": 2"),
    ("row.expected_stages.native_reject_calls", "\"native_reject_calls\": 1", "\"native_reject_calls\": 2"),
    ("row.expected_stages.portable_fallback_calls", "\"portable_fallback_calls\": 0", "\"portable_fallback_calls\": 1"),
    ("row.expected_stages.portable_reverify_calls", "\"portable_reverify_calls\": 0", "\"portable_reverify_calls\": 1"),
    ("row.expected_stages.infinity_disambig_calls", "\"infinity_disambig_calls\": 1", "\"infinity_disambig_calls\": 0"),
    ("fixture.profile_id", "\"profile_id\": \"NoSuchProfile\"", "\"profile_id\": \"Secp256k1Der\""),
    ("fixture.pubkey_hex", "\"pubkey_hex\": \"zz\"", "\"pubkey_hex\": \"yy\""),
    ("fixture.digest_hex", "\"digest_hex\": \"zz\"", "\"digest_hex\": \"yy\""),
    ("fixture.sig_hex", "\"sig_hex\": \"zz\"", "\"sig_hex\": \"yy\""),
    ("expected.outcome", "\"outcome\": \"MalformedInputError\"", "\"outcome\": \"InvalidSignature\""),
    ("expected.protocol_code", "\"protocol_code\": 1001", "\"protocol_code\": 4003"),
    ("expected.reason_code", "\"reason_code\": \"MalformedPubkeyHex\"", "\"reason_code\": \"MalformedDigestHex\""),
    ("expected.c_abi_profile", "\"c_abi_profile\": \"SF_PROFILE_SECP256K1_CIP49\"", "\"c_abi_profile\": \"SF_PROFILE_P256_DER\""),
    ("expected.c_abi_outcome", "\"c_abi_outcome\": 2", "\"c_abi_outcome\": 1"),
    ("expected.c_abi_outcome_name", "\"c_abi_outcome_name\": \"SF_VERIFY_MALFORMED_INPUT\"", "\"c_abi_outcome_name\": \"SF_VERIFY_INVALID_SIGNATURE\""),
  ]
  for m in mutations {
    let (label, needle, repl) = m
    assert_true(raw.contains(needle))
    let mutated = raw.replace(old=needle, new=repl)
    assert_true(mutated != raw)
    match check_precedence_digest_only(mutated, k_pinned_precedence_matrix_sha256) {
      Err(msg) =>
        assert_true(
          msg.contains("SHA-256 self-pin mismatch") ||
          msg.contains("independent SHA-256 pin mismatch"),
        )
      Ok(_) => abort("Mutation control FAILED to trip digest gate for field: " + label)
    }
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
fn wp_is_lower_hex_of_len(s : String, expected_len : Int) -> Bool {
  if s.length() != expected_len {
    return false
  }
  for i = 0; i < s.length(); i = i + 1 {
    let c = s.code_unit_at(i).to_int()
    let is_digit = c >= 48 && c <= 57
    let is_hex = c >= 97 && c <= 102
    if !(is_digit || is_hex) {
      return false
    }
  }
  true
}

///|
priv struct WpSliceVec {
  tc_id : Int
  pub_comp : Bytes
  digest : Bytes
  sig : Bytes
  expected_valid : Bool
}

///|
priv struct WpSliceLiveResult {
  vectors : Int
  valid : Int
  invalid_signature : Int
  malformed_input : Int
  transcript_sha256 : String
  stages : @ecdsa.VerifyStageSnapshot
}

///|
fn wp_load_corpus_vectors(
  corpus_file : String,
  curve : String,
  cache : Map[String, Array[WpSliceVec]],
) -> Array[WpSliceVec] {
  let cache_key = curve + "|" + corpus_file
  match cache.get(cache_key) {
    Some(v) => return v
    None => ()
  }
  let raw_bytes = read_repo_file_bytes(corpus_file)
  let raw = @codec.utf8_decode_strict(raw_bytes) catch {
    _ => abort("Invalid UTF-8 in Wycheproof corpus: " + corpus_file)
  }
  let root = json_obj(
    @json.parse(raw) catch {
      _ => abort("Failed to parse Wycheproof corpus JSON: " + corpus_file)
    },
    corpus_file,
  )
  let groups = json_arr(
    match root.get("testGroups") {
      Some(v) => v
      None => abort("Missing testGroups in " + corpus_file)
    },
    corpus_file + ".testGroups",
  )
  let out : Array[WpSliceVec] = []
  for g_idx = 0; g_idx < groups.length(); g_idx = g_idx + 1 {
    let grp = json_obj(groups[g_idx], corpus_file + ".group")
    let pub_obj = json_obj(
      match grp.get("publicKey") {
        Some(v) => v
        None => abort("Missing publicKey in " + corpus_file)
      },
      corpus_file + ".publicKey",
    )
    let uncomp_bytes = @codec.hex_to_bytes(
      json_str(pub_obj, "uncompressed", corpus_file),
    ) catch {
      _ => abort("Bad uncompressed pubkey hex in " + corpus_file)
    }
    let pub_comp = if curve == "secp256k1" {
      match @curve.AffinePointSecp256k1::from_sec1_bytes(uncomp_bytes) {
        Ok(pt) => pt.to_sec1_compressed()
        Err(_) => abort("Bad secp256k1 pubkey in " + corpus_file)
      }
    } else if curve == "p256" {
      match @curve.AffinePointP256::from_sec1_bytes(uncomp_bytes) {
        Ok(pt) => pt.to_sec1_compressed()
        Err(_) => abort("Bad p256 pubkey in " + corpus_file)
      }
    } else {
      abort("Unknown curve in slice: " + curve)
    }
    let tests = json_arr(
      match grp.get("tests") {
        Some(v) => v
        None => abort("Missing tests in " + corpus_file)
      },
      corpus_file + ".tests",
    )
    for t_idx = 0; t_idx < tests.length(); t_idx = t_idx + 1 {
      let tc = json_obj(tests[t_idx], corpus_file + ".tc")
      let tc_id = json_int(tc, "tcId", corpus_file)
      let msg_bytes = @codec.hex_to_bytes(json_str(tc, "msg", corpus_file)) catch {
        _ => abort("Bad msg hex in " + corpus_file)
      }
      let digest = @codec.sha256_digest(msg_bytes).to_bytes()
      let sig = @codec.hex_to_bytes(json_str(tc, "sig", corpus_file)) catch {
        _ => abort("Bad sig hex in " + corpus_file)
      }
      let res_str = json_str(tc, "result", corpus_file)
      out.push({
        tc_id,
        pub_comp,
        digest,
        sig,
        expected_valid: res_str == "valid",
      })
    }
  }
  cache.set(cache_key, out)
  out
}

///|
fn wp_filter_slice_vectors(
  all_vecs : Array[WpSliceVec],
  slice_kind : String,
) -> Array[WpSliceVec] {
  if slice_kind == "full_corpus" {
    return all_vecs
  }
  let out : Array[WpSliceVec] = []
  for v in all_vecs {
    if slice_kind == "valid_only" && v.expected_valid {
      out.push(v)
    } else if slice_kind == "invalid_only" && !v.expected_valid {
      out.push(v)
    }
  }
  out
}

///|
fn wp_run_slice_live(
  profile : String,
  vecs : Array[WpSliceVec],
) -> WpSliceLiveResult {
  let tx = StringBuilder(capacity=16384)
  let mut valid = 0
  let mut invalid_signature = 0
  let mut malformed_input = 0
  @ecdsa.verify_stage_counters_reset()
  for v in vecs {
    let r = @ecdsa.verify_profile(profile, v.pub_comp, v.digest, v.sig)
    let o_label = wp_outcome_label(r.outcome())
    match r.outcome() {
      Valid => valid = valid + 1
      InvalidSignature => invalid_signature = invalid_signature + 1
      MalformedInputError => malformed_input = malformed_input + 1
    }
    tx.write_string(v.tc_id.to_string())
    tx.write_string(":")
    tx.write_string(o_label)
    tx.write_string(":")
    tx.write_string(r.code().code().to_string())
    tx.write_string(":")
    tx.write_string(r.reason_code())
    tx.write_string("\n")
  }
  let stages = @ecdsa.verify_stage_counters_snapshot()
  let transcript_sha256 = @codec.sha256_hex(ascii_bytes_wp(tx.to_string()))
  {
    vectors: vecs.length(),
    valid,
    invalid_signature,
    malformed_input,
    transcript_sha256,
    stages,
  }
}

///|
let k_fast_reject_required_sources : Array[String] = [
  "examples/oracles/ecdsa/bench/mbt/bench_core.mbt",
  "examples/oracles/ecdsa/bench/mbt/native_runner/main.mbt",
  "ffi/c/include/silverfire.h",
  "ffi/c/src/silverfire_client.c",
  "libs/crypto_codec/ecdsa_sig.mbt",
  "libs/crypto_curve/fast_p256.mbt",
  "libs/crypto_curve/fast_p256_native.mbt",
  "libs/crypto_curve/fast_secp256k1.mbt",
  "libs/crypto_curve/fast_secp256k1_native.mbt",
  "libs/crypto_curve/sfj_pub_stub.c",
  "libs/crypto_ecdsa/verify.mbt",
  "libs/crypto_ecdsa/verify_native.mbt",
  "libs/crypto_ecdsa/verify_portable.mbt",
]

///|
let k_fast_reject_required_corpora : Array[String] = [
  "examples/oracles/ecdsa/wycheproof/ecdsa_secp256k1_sha256_bitcoin_test.json",
  "examples/oracles/ecdsa/wycheproof/ecdsa_secp256k1_sha256_p1363_test.json",
  "examples/oracles/ecdsa/wycheproof/ecdsa_secp256k1_sha256_test.json",
  "examples/oracles/ecdsa/wycheproof/ecdsa_secp256r1_sha256_p1363_test.json",
  "examples/oracles/ecdsa/wycheproof/ecdsa_secp256r1_sha256_test.json",
]

///|
let k_fast_reject_required_matrix : Array[(String, String, String, String, String)] = [
  (
    "secp256k1_bitcoin_valid",
    "Secp256k1BitcoinDer",
    "secp256k1",
    "valid_only",
    "examples/oracles/ecdsa/wycheproof/ecdsa_secp256k1_sha256_bitcoin_test.json",
  ),
  (
    "secp256k1_bitcoin_invalid",
    "Secp256k1BitcoinDer",
    "secp256k1",
    "invalid_only",
    "examples/oracles/ecdsa/wycheproof/ecdsa_secp256k1_sha256_bitcoin_test.json",
  ),
  (
    "secp256k1_bitcoin_full",
    "Secp256k1BitcoinDer",
    "secp256k1",
    "full_corpus",
    "examples/oracles/ecdsa/wycheproof/ecdsa_secp256k1_sha256_bitcoin_test.json",
  ),
  (
    "p256_der_valid",
    "P256Der",
    "p256",
    "valid_only",
    "examples/oracles/ecdsa/wycheproof/ecdsa_secp256r1_sha256_test.json",
  ),
  (
    "p256_der_invalid",
    "P256Der",
    "p256",
    "invalid_only",
    "examples/oracles/ecdsa/wycheproof/ecdsa_secp256r1_sha256_test.json",
  ),
  (
    "p256_der_full",
    "P256Der",
    "p256",
    "full_corpus",
    "examples/oracles/ecdsa/wycheproof/ecdsa_secp256r1_sha256_test.json",
  ),
  (
    "secp256k1_der_valid",
    "Secp256k1Der",
    "secp256k1",
    "valid_only",
    "examples/oracles/ecdsa/wycheproof/ecdsa_secp256k1_sha256_test.json",
  ),
  (
    "secp256k1_der_invalid",
    "Secp256k1Der",
    "secp256k1",
    "invalid_only",
    "examples/oracles/ecdsa/wycheproof/ecdsa_secp256k1_sha256_test.json",
  ),
  (
    "secp256k1_der_full",
    "Secp256k1Der",
    "secp256k1",
    "full_corpus",
    "examples/oracles/ecdsa/wycheproof/ecdsa_secp256k1_sha256_test.json",
  ),
  (
    "secp256k1_p1363_valid",
    "Secp256k1P1363",
    "secp256k1",
    "valid_only",
    "examples/oracles/ecdsa/wycheproof/ecdsa_secp256k1_sha256_p1363_test.json",
  ),
  (
    "secp256k1_p1363_invalid",
    "Secp256k1P1363",
    "secp256k1",
    "invalid_only",
    "examples/oracles/ecdsa/wycheproof/ecdsa_secp256k1_sha256_p1363_test.json",
  ),
  (
    "secp256k1_p1363_full",
    "Secp256k1P1363",
    "secp256k1",
    "full_corpus",
    "examples/oracles/ecdsa/wycheproof/ecdsa_secp256k1_sha256_p1363_test.json",
  ),
  (
    "p256_p1363_valid",
    "P256P1363",
    "p256",
    "valid_only",
    "examples/oracles/ecdsa/wycheproof/ecdsa_secp256r1_sha256_p1363_test.json",
  ),
  (
    "p256_p1363_invalid",
    "P256P1363",
    "p256",
    "invalid_only",
    "examples/oracles/ecdsa/wycheproof/ecdsa_secp256r1_sha256_p1363_test.json",
  ),
  (
    "p256_p1363_full",
    "P256P1363",
    "p256",
    "full_corpus",
    "examples/oracles/ecdsa/wycheproof/ecdsa_secp256r1_sha256_p1363_test.json",
  ),
  (
    "secp256k1_cip49_full",
    "Secp256k1Cip49",
    "secp256k1",
    "full_corpus",
    "examples/oracles/ecdsa/wycheproof/ecdsa_secp256k1_sha256_p1363_test.json",
  ),
]

///|
/// Independent code-side pin of the canonical `receipt_payload_sha256` of
/// `receipts/wycheproof-fast-reject-v032.json` (`R1-26`).
let k_pinned_fast_reject_payload_sha256 : String = "74945281e5c4d85a8e470135110094112b6d30e80b80b12e54cbb0e68b434640"

///|
fn wp_compute_fast_reject_payload_sha256(
  root : Map[String, Json],
) -> Result[String, String] {
  let canon = StringBuilder(capacity=32768)
  canon.write_string("FR_HEADER:")
  wp_write_canon_field(canon, json_str(root, "schema_version", "fr"))
  wp_write_canon_field(canon, json_str(root, "evidence_level", "fr"))
  wp_write_canon_field(canon, json_str(root, "baseline_commit", "fr"))
  wp_write_canon_field(canon, json_str(root, "baseline_tag", "fr"))
  wp_write_canon_field(canon, json_str(root, "candidate_branch", "fr"))
  canon.write_string("\n")

  let prov = json_obj(
    match root.get("candidate_provenance") {
      Some(v) => v
      None => return Err("Missing candidate_provenance")
    },
    "candidate_provenance",
  )
  let cand_src = json_obj(
    match prov.get("candidate_source_sha256") {
      Some(v) => v
      None => return Err("Missing candidate_source_sha256")
    },
    "candidate_source_sha256",
  )
  let comp = json_obj(
    match prov.get("compiler_identity") {
      Some(v) => v
      None => return Err("Missing compiler_identity")
    },
    "compiler_identity",
  )
  let bin = json_obj(
    match prov.get("candidate_binary_identity") {
      Some(v) => v
      None => return Err("Missing candidate_binary_identity")
    },
    "candidate_binary_identity",
  )
  canon.write_string("PROV:")
  wp_write_canon_field(canon, json_str(prov, "candidate_branch", "prov"))
  wp_write_canon_field(canon, json_str(prov, "candidate_base_commit", "prov"))
  wp_write_canon_field(
    canon,
    json_str(prov, "candidate_source_tree_sha256", "prov"),
  )
  for p in k_fast_reject_required_sources {
    wp_write_canon_field(canon, p)
    wp_write_canon_field(canon, json_str(cand_src, p, "candidate_source_sha256"))
  }
  wp_write_canon_field(canon, json_str(comp, "moon_version", "comp"))
  wp_write_canon_field(canon, json_str(comp, "moonc_version", "comp"))
  wp_write_canon_field(canon, json_str(comp, "moon_binary_sha256", "comp"))
  wp_write_canon_field(canon, json_str(comp, "clang_version", "comp"))
  wp_write_canon_field(canon, json_str(comp, "clang_binary_sha256", "comp"))
  wp_write_canon_field(canon, json_str(bin, "native_runner_relpath", "bin"))
  wp_write_canon_field(canon, json_str(bin, "native_runner_sha256", "bin"))
  wp_write_canon_field(
    canon,
    json_int(bin, "native_runner_bytes", "bin").to_string(),
  )
  wp_write_canon_field(canon, json_str(bin, "selune_mcw_relpath", "bin"))
  wp_write_canon_field(canon, json_str(bin, "selune_mcw_sha256", "bin"))
  wp_write_canon_field(
    canon,
    json_int(bin, "selune_mcw_bytes", "bin").to_string(),
  )
  wp_write_canon_field(canon, json_str(bin, "build_mode", "bin"))
  wp_write_canon_field(canon, json_str(bin, "cc_flags", "bin"))
  wp_write_canon_field(canon, json_str(bin, "stub_cc_flags", "bin"))
  canon.write_string("\n")

  let prec = json_obj(
    match root.get("precedence_matrix_receipt") {
      Some(v) => v
      None => return Err("Missing precedence_matrix_receipt")
    },
    "precedence_matrix_receipt",
  )
  let prec_targets = json_arr(
    match prec.get("executed_targets") {
      Some(v) => v
      None => return Err("Missing precedence_matrix_receipt.executed_targets")
    },
    "prec.executed_targets",
  )
  canon.write_string("PREC:")
  wp_write_canon_field(canon, json_str(prec, "path", "prec"))
  wp_write_canon_field(canon, json_str(prec, "file_sha256", "prec"))
  wp_write_canon_field(canon, json_str(prec, "matrix_payload_sha256", "prec"))
  match wp_write_canon_str_list(canon, prec_targets, "prec.executed_targets") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  wp_write_canon_field(canon, json_str(prec, "c_abi_coverage", "prec"))
  wp_write_canon_field(canon, json_int(prec, "row_count", "prec").to_string())
  wp_write_canon_field(
    canon,
    json_int(prec, "c_abi_rows_verified_live", "prec").to_string(),
  )
  wp_write_canon_field(
    canon,
    if json_bool(prec, "all_precedence_probes_identical", "prec") {
      "1"
    } else {
      "0"
    },
  )
  canon.write_string("\n")

  let pinned_corpora = json_obj(
    match root.get("pinned_corpora") {
      Some(v) => v
      None => return Err("Missing pinned_corpora")
    },
    "pinned_corpora",
  )
  for cp in k_fast_reject_required_corpora {
    let co = json_obj(
      match pinned_corpora.get(cp) {
        Some(v) => v
        None => return Err("Missing pinned corpus: " + cp)
      },
      cp,
    )
    canon.write_string("CORPUS:")
    wp_write_canon_field(canon, cp)
    wp_write_canon_field(canon, json_str(co, "sha256", cp))
    wp_write_canon_field(canon, json_int(co, "bytes", cp).to_string())
    canon.write_string("\n")
  }

  let nr = json_obj(
    match root.get("native_runner_matched") {
      Some(v) => v
      None => return Err("Missing native_runner_matched")
    },
    "native_runner_matched",
  )
  canon.write_string("NR:")
  wp_write_canon_field(canon, json_str(nr, "runner", "nr"))
  wp_write_canon_field(
    canon,
    json_int(nr, "self_check_checksum_baseline", "nr").to_string(),
  )
  wp_write_canon_field(
    canon,
    json_int(nr, "self_check_checksum_candidate", "nr").to_string(),
  )
  let nr_corpora = json_obj(
    match nr.get("corpora") {
      Some(v) => v
      None => return Err("Missing native_runner_matched.corpora")
    },
    "nr.corpora",
  )
  let nr_keys : Array[String] = [
    "wycheproof_k1_valid",
    "wycheproof_k1_all",
    "wycheproof_p256_valid",
    "wycheproof_p256_all",
  ]
  for nk in nr_keys {
    let c = json_obj(
      match nr_corpora.get(nk) {
        Some(v) => v
        None => return Err("Missing native_runner corpus: " + nk)
      },
      nk,
    )
    wp_write_canon_field(canon, nk)
    wp_write_canon_field(canon, json_int(c, "vectors", nk).to_string())
    wp_write_canon_field(
      canon,
      json_int(c, "strict_matched_baseline", nk).to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(c, "strict_matched_candidate", nk).to_string(),
    )
    wp_write_canon_field(canon, json_int(c, "batches", nk).to_string())
    wp_write_canon_field(
      canon,
      json_double(c, "baseline_median_ms", nk).to_string(),
    )
    wp_write_canon_field(
      canon,
      json_double(c, "baseline_p95_ms", nk).to_string(),
    )
    wp_write_canon_field(
      canon,
      json_double(c, "candidate_median_ms", nk).to_string(),
    )
    wp_write_canon_field(
      canon,
      json_double(c, "candidate_p95_ms", nk).to_string(),
    )
    wp_write_canon_field(
      canon,
      json_double(c, "speedup_ratio", nk).to_string(),
    )
  }
  canon.write_string("\n")

  let slices = json_arr(
    match root.get("slices") {
      Some(v) => v
      None => return Err("Missing slices")
    },
    "slices",
  )
  for i = 0; i < slices.length(); i = i + 1 {
    let s = json_obj(slices[i], "slice")
    let base_o = json_obj(s.get("baseline").unwrap(), "slice.baseline")
    let cand_o = json_obj(s.get("candidate").unwrap(), "slice.candidate")
    let base_st = json_obj(base_o.get("stage_call_counts").unwrap(), "base.st")
    let cand_st = json_obj(cand_o.get("stage_call_counts").unwrap(), "cand.st")
    let delta_o = json_obj(s.get("delta").unwrap(), "slice.delta")
    canon.write_string("SLICE:")
    wp_write_canon_field(canon, json_str(s, "slice_id", "slice"))
    wp_write_canon_field(canon, json_str(s, "profile", "slice"))
    wp_write_canon_field(canon, json_str(s, "curve", "slice"))
    wp_write_canon_field(canon, json_str(s, "slice_kind", "slice"))
    wp_write_canon_field(canon, json_str(s, "corpus_file", "slice"))
    wp_write_canon_field(canon, json_str(s, "corpus_sha256", "slice"))
    wp_write_canon_field(canon, json_int(s, "vectors", "slice").to_string())
    wp_write_canon_field(canon, json_int(s, "valid", "slice").to_string())
    wp_write_canon_field(
      canon,
      json_int(s, "invalid_signature", "slice").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(s, "malformed_input", "slice").to_string(),
    )
    wp_write_canon_field(canon, json_int(s, "batches", "slice").to_string())
    wp_write_canon_field(
      canon,
      json_int(s, "warmup_batches", "slice").to_string(),
    )
    wp_write_canon_field(
      canon,
      if json_bool(s, "per_vector_results_identical", "slice") {
        "1"
      } else {
        "0"
      },
    )
    wp_write_canon_field(
      canon,
      json_str(s, "transcript_sha256_baseline", "slice"),
    )
    wp_write_canon_field(
      canon,
      json_str(s, "transcript_sha256_candidate", "slice"),
    )
    wp_write_canon_field(
      canon,
      json_double(base_o, "median_ms", "base").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_double(base_o, "p95_ms", "base").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(base_st, "decompress_calls", "base.st").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(base_st, "native_verify_ffi_calls", "base.st").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(base_st, "portable_reverify_calls", "base.st").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(base_st, "infinity_disambig_calls", "base.st").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_double(cand_o, "median_ms", "cand").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_double(cand_o, "p95_ms", "cand").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(cand_st, "decompress_calls", "cand.st").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(cand_st, "native_verify_ffi_calls", "cand.st").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(cand_st, "native_valid_calls", "cand.st").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(cand_st, "native_reject_calls", "cand.st").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(cand_st, "portable_fallback_calls", "cand.st").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(cand_st, "portable_reverify_calls", "cand.st").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_int(cand_st, "infinity_disambig_calls", "cand.st").to_string(),
    )
    wp_write_canon_field(
      canon,
      json_double(delta_o, "speedup_ratio", "delta").to_string(),
    )
    canon.write_string("\n")
  }

  let gate = json_obj(
    match root.get("comparative_claim_gate") {
      Some(v) => v
      None => return Err("Missing comparative_claim_gate")
    },
    "gate",
  )
  canon.write_string("GATE:")
  wp_write_canon_field(
    canon,
    if json_bool(gate, "all_transcripts_identical", "gate") { "1" } else { "0" },
  )
  wp_write_canon_field(
    canon,
    if json_bool(gate, "all_corpora_matched", "gate") { "1" } else { "0" },
  )
  wp_write_canon_field(
    canon,
    if json_bool(gate, "all_precedence_probes_identical", "gate") {
      "1"
    } else {
      "0"
    },
  )
  wp_write_canon_field(
    canon,
    if json_bool(gate, "native_abi_codes_preserved_0_to_3", "gate") {
      "1"
    } else {
      "0"
    },
  )
  wp_write_canon_field(
    canon,
    if json_bool(gate, "sfj_infinity_code_allocated", "gate") {
      "1"
    } else {
      "0"
    },
  )
  wp_write_canon_field(
    canon,
    if json_bool(gate, "comparative_claim_allowed", "gate") { "1" } else { "0" },
  )
  canon.write_string("\n")
  Ok(@codec.sha256_hex(ascii_bytes_wp(canon.to_string())))
}

///|
fn wp_find_substr(haystack : String, needle : String, from : Int) -> Int {
  let hlen = haystack.length()
  let nlen = needle.length()
  if nlen == 0 {
    return from
  }
  if from < 0 || from + nlen > hlen {
    return -1
  }
  for i = from; i <= hlen - nlen; i = i + 1 {
    let mut matched = true
    for j = 0; j < nlen; j = j + 1 {
      if haystack.code_unit_at(i + j) != needle.code_unit_at(j) {
        matched = false
        break
      }
    }
    if matched {
      return i
    }
  }
  -1
}

///|
fn wp_slice_string(s : String, start : Int, end_excl : Int) -> String {
  let sb = StringBuilder(capacity=end_excl - start)
  for i = start; i < end_excl; i = i + 1 {
    sb.write_char(s.code_unit_at(i).to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
fn wp_trim_ascii_ws(s : String) -> String {
  let mut lo = 0
  let mut hi = s.length()
  while lo < hi {
    let c = s.code_unit_at(lo).to_int()
    if c == 32 || c == 9 || c == 10 || c == 13 {
      lo = lo + 1
    } else {
      break
    }
  }
  while hi > lo {
    let c = s.code_unit_at(hi - 1).to_int()
    if c == 32 || c == 9 || c == 10 || c == 13 {
      hi = hi - 1
    } else {
      break
    }
  }
  wp_slice_string(s, lo, hi)
}

///|
fn wp_resolve_artifact_store_dir() -> Result[String?, String] {
  let buf = FixedArray::make(4096, b'\x00')
  let n = ffi_wp_sf_get_artifact_store_dir(buf, 4096)
  if n < 0 {
    return Err("SELUNE_ARTIFACT_STORE is not a valid readable directory")
  }
  if n == 0 {
    return Ok(None)
  }
  let raw = Bytes::from_array(buf)
  let s = @codec.utf8_decode_strict(slice_bytes_wp(raw, 0, n)) catch {
    _ => return Err("Invalid UTF-8 in SELUNE_ARTIFACT_STORE")
  }
  Ok(Some(s))
}

///|
/// If running inside a git worktree (where `<repo_prefix>.git` is a pointer file
/// `gitdir: <main_checkout>/.git/worktrees/<name>`), return `<main_checkout>/`
/// so release artifacts built in the main repository checkout resolve cleanly
/// without any hardcoded user or filesystem path.
fn wp_resolve_worktree_main_checkout(repo_prefix : String) -> String? {
  let dot_git : String? = try {
    Some(@fs.read_file_to_string(repo_prefix + ".git"))
  } catch {
    _ => None
  }
  match dot_git {
    None => None
    Some(raw) => {
      let trimmed = wp_trim_ascii_ws(raw)
      let pfx = "gitdir:"
      if wp_find_substr(trimmed, pfx, 0) != 0 {
        return None
      }
      let gd = wp_trim_ascii_ws(
        wp_slice_string(trimmed, pfx.length(), trimmed.length()),
      )
      let marker = "/.git/worktrees/"
      let idx = wp_find_substr(gd, marker, 0)
      if idx <= 0 {
        return None
      }
      Some(wp_slice_string(gd, 0, idx) + "/")
    }
  }
}

///|
fn wp_resolve_evaluated_binary_bytes(
  rel_path : String,
) -> Result[(String, Bytes), String] {
  if rel_path.length() == 0 ||
    rel_path.code_unit_at(0).to_int() == 47 ||
    wp_find_substr(rel_path, "..", 0) >= 0 ||
    wp_find_substr(rel_path, "\\", 0) >= 0 {
    return Err("Invalid evaluated binary relpath: " + rel_path)
  }
  match wp_resolve_artifact_store_dir() {
    Err(e) => return Err(e)
    Ok(Some(store_dir)) => {
      let base = if store_dir.code_unit_at(store_dir.length() - 1).to_int() == 47 {
        store_dir
      } else {
        store_dir + "/"
      }
      let full_path = base + rel_path
      let content : Bytes? = try {
        Some(@fs.read_file_to_bytes(full_path))
      } catch {
        _ => None
      }
      return match content {
        Some(b) => Ok((full_path, b))
        None =>
          Err(
            "Evaluated candidate binary missing in SELUNE_ARTIFACT_STORE: " +
            rel_path,
          )
      }
    }
    Ok(None) => ()
  }
  let candidate_roots : Array[String] = []
  let prefixes = ["../../", "../../../", ""]
  for prefix in prefixes {
    let probe : Bytes? = try {
      Some(@fs.read_file_to_bytes(prefix + "receipts/wycheproof-fast-reject-v032.json"))
    } catch {
      _ => None
    }
    match probe {
      Some(_) => {
        candidate_roots.push(prefix)
        match wp_resolve_worktree_main_checkout(prefix) {
          Some(main_root) => candidate_roots.push(main_root)
          None => ()
        }
        break
      }
      None => ()
    }
  }
  for root_dir in candidate_roots {
    let full_path = root_dir + rel_path
    let content : Bytes? = try {
      Some(@fs.read_file_to_bytes(full_path))
    } catch {
      _ => None
    }
    match content {
      Some(b) => return Ok((full_path, b))
      None => ()
    }
  }
  Err("Evaluated candidate binary missing on disk: " + rel_path)
}

///|
/// Resolve an evaluated binary from disk (artifact store / checkout / worktree
/// common root) and verify BOTH its exact byte size and actual SHA-256 digest
/// against `receipts/wycheproof-fast-reject-v032.json` (`R1-26`).
fn wp_verify_evaluated_binary_pin(
  label : String,
  rel_path : String,
  expected_sha256 : String,
  expected_bytes : Int,
) -> Result[String, String] {
  if !wp_is_lower_hex_of_len(expected_sha256, 64) || expected_bytes <= 0 {
    return Err("Invalid candidate_binary_identity metadata for " + label)
  }
  let (resolved_path, actual_bytes) = match
    wp_resolve_evaluated_binary_bytes(rel_path) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if actual_bytes.length() != expected_bytes {
    return Err(
      "Evaluated binary byte-size mismatch for " +
      label +
      ": receipt=" +
      expected_bytes.to_string() +
      " actual=" +
      actual_bytes.length().to_string(),
    )
  }
  let actual_sha = @codec.sha256_hex(actual_bytes)
  if actual_sha != expected_sha256 {
    return Err(
      "Evaluated binary SHA-256 mismatch for " +
      label +
      ": receipt=" +
      expected_sha256 +
      " actual=" +
      actual_sha,
    )
  }
  Ok(resolved_path)
}

///|
/// Throughput receipt & evaluated-binary admission gate (`R1-26`, `V032-H-013`).
/// Admits the recorded comparative throughput claim strictly by verifying:
/// 1. `comparative_claim_gate` booleans,
/// 2. all 13 live candidate source SHA-256s + `candidate_source_tree_sha256`,
/// 3. compiler metadata and ACTUAL on-disk SHA-256 + exact byte sizes of BOTH
///    evaluated release binaries (`native_runner.exe` and `selune_mcw.exe`),
/// 4. linked `receipts/verification-precedence-v032.json` file + canonical digest
///    + executed target scope + `c_abi_coverage == "native_only"`,
/// 5. `native_runner_matched` self-check checksum equality and unique 16-slice matrix,
/// 6. canonical `receipt_payload_sha256` and independent code-side pin.
///
/// Kept strictly separate from `replay_fast_reject_verification_equivalence` so
/// test-binary functional replay is never conflated with recorded binary throughput.
fn admit_fast_reject_throughput_receipt(
  raw_json : String,
  verify_payload_pin : Bool,
  expected_independent_sha : String,
) -> Result[Int, String] {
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
    !json_bool(gate, "all_precedence_probes_identical", "gate") ||
    !json_bool(gate, "native_abi_codes_preserved_0_to_3", "gate") ||
    json_bool(gate, "sfj_infinity_code_allocated", "gate") {
    return Err("comparative_claim_gate blocked comparative claim")
  }

  // 1. Verify immutable candidate provenance: live source SHA-256s, tree digest,
  //    compiler identity, and ACTUAL on-disk evaluated binary hashes & exact sizes.
  let prov = json_obj(
    match root.get("candidate_provenance") {
      Some(v) => v
      None => return Err("Missing candidate_provenance")
    },
    "candidate_provenance",
  )
  if json_str(prov, "candidate_branch", "prov") !=
    json_str(root, "candidate_branch", "fast_reject") {
    return Err("candidate_branch mismatch between root and candidate_provenance")
  }
  if !wp_is_lower_hex_of_len(
      json_str(prov, "candidate_base_commit", "prov"),
      40,
    ) {
    return Err("Invalid candidate_base_commit SHA")
  }
  let cand_src = json_obj(
    match prov.get("candidate_source_sha256") {
      Some(v) => v
      None => return Err("Missing candidate_source_sha256")
    },
    "candidate_source_sha256",
  )
  if cand_src.length() != k_fast_reject_required_sources.length() {
    return Err("candidate_source_sha256 cardinality mismatch")
  }
  let tree_manifest = StringBuilder(capacity=2048)
  for p in k_fast_reject_required_sources {
    let rec_sha = match cand_src.get(p) {
      Some(String(s)) => s
      _ => return Err("Missing required candidate source pin: " + p)
    }
    let live_sha = @codec.sha256_hex(read_repo_file_bytes(p))
    if rec_sha != live_sha {
      return Err("Candidate source SHA-256 mismatch on " + p)
    }
    tree_manifest.write_string(p)
    tree_manifest.write_string(":")
    tree_manifest.write_string(live_sha)
    tree_manifest.write_string("\n")
  }
  let live_tree_sha = @codec.sha256_hex(ascii_bytes_wp(tree_manifest.to_string()))
  let rec_tree_sha = json_str(prov, "candidate_source_tree_sha256", "prov")
  if live_tree_sha != rec_tree_sha {
    return Err(
      "Candidate source tree SHA-256 mismatch: expected=" +
      rec_tree_sha +
      " actual=" +
      live_tree_sha,
    )
  }
  let comp = json_obj(
    match prov.get("compiler_identity") {
      Some(v) => v
      None => return Err("Missing compiler_identity")
    },
    "compiler_identity",
  )
  if json_str(comp, "moon_version", "comp").length() == 0 ||
    json_str(comp, "moonc_version", "comp").length() == 0 ||
    json_str(comp, "clang_version", "comp").length() == 0 ||
    !wp_is_lower_hex_of_len(json_str(comp, "moon_binary_sha256", "comp"), 64) ||
    !wp_is_lower_hex_of_len(json_str(comp, "clang_binary_sha256", "comp"), 64) {
    return Err("Invalid or incomplete compiler_identity pin")
  }
  let bin = json_obj(
    match prov.get("candidate_binary_identity") {
      Some(v) => v
      None => return Err("Missing candidate_binary_identity")
    },
    "candidate_binary_identity",
  )
  match
    wp_verify_evaluated_binary_pin(
      "native_runner",
      json_str(bin, "native_runner_relpath", "bin"),
      json_str(bin, "native_runner_sha256", "bin"),
      json_int(bin, "native_runner_bytes", "bin"),
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match
    wp_verify_evaluated_binary_pin(
      "selune_mcw",
      json_str(bin, "selune_mcw_relpath", "bin"),
      json_str(bin, "selune_mcw_sha256", "bin"),
      json_int(bin, "selune_mcw_bytes", "bin"),
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  // 2. Verify pinned precedence matrix file SHA-256, canonical payload SHA-256,
  //    executed target scope, and native_only C ABI coverage label.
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
  if json_str(prec_rec, "matrix_payload_sha256", "prec_rec") !=
    k_pinned_precedence_matrix_sha256 {
    return Err("Precedence receipt matrix_payload_sha256 mismatch")
  }
  if json_str(prec_rec, "c_abi_coverage", "prec_rec") != "native_only" {
    return Err("Precedence receipt c_abi_coverage must be native_only")
  }
  let prec_targets = json_arr(
    match prec_rec.get("executed_targets") {
      Some(v) => v
      None => return Err("Missing precedence_matrix_receipt.executed_targets")
    },
    "prec_rec.executed_targets",
  )
  match
    wp_check_executed_targets_exact(prec_targets, "prec_rec.executed_targets") {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if json_int(prec_rec, "row_count", "prec_rec") != 65 ||
    json_int(prec_rec, "c_abi_rows_verified_live", "prec_rec") != 41 {
    return Err("Precedence receipt row/C-ABI count mismatch")
  }

  // 3. Verify native_runner matched self-check checksum & 4 corpora
  let nr = json_obj(
    match root.get("native_runner_matched") {
      Some(v) => v
      None => return Err("Missing native_runner_matched")
    },
    "native_runner_matched",
  )
  if json_int(nr, "self_check_checksum_baseline", "nr") !=
    json_int(nr, "self_check_checksum_candidate", "nr") ||
    !json_bool(nr, "self_check_checksum_identical", "nr") {
    return Err("native_runner self_check_checksum mismatch")
  }

  // 4. Verify exact unique 16-entry profile-by-slice matrix, live corpus pins,
  //    timing distributions, and static candidate stage-counter invariants.
  let slices = json_arr(
    match root.get("slices") {
      Some(v) => v
      None => return Err("Missing slices")
    },
    "slices",
  )
  let required_by_id : Map[String, (String, String, String, String)] = Map([])
  for req in k_fast_reject_required_matrix {
    let (sid, prof, crv, kind, cfile) = req
    required_by_id.set(sid, (prof, crv, kind, cfile))
  }
  let seen_ids : Map[String, Bool] = Map([])
  let seen_prof_kind : Map[String, Bool] = Map([])
  let corpus_sha_cache : Map[String, String] = Map([])

  for i = 0; i < slices.length(); i = i + 1 {
    let s = json_obj(slices[i], "slice")
    let sid = json_str(s, "slice_id", "slice")
    let profile = json_str(s, "profile", "slice")
    let curve = json_str(s, "curve", "slice")
    let kind = json_str(s, "slice_kind", "slice")
    let cfile = json_str(s, "corpus_file", "slice")

    if seen_ids.contains(sid) {
      return Err("Duplicate slice_id in matrix: " + sid)
    }
    seen_ids.set(sid, true)
    let pk_key = profile + ":" + kind
    if seen_prof_kind.contains(pk_key) {
      return Err("Duplicate (profile, slice_kind) pair in matrix: " + pk_key)
    }
    seen_prof_kind.set(pk_key, true)

    match required_by_id.get(sid) {
      None => return Err("Unexpected slice_id not in required matrix: " + sid)
      Some((req_prof, req_curve, req_kind, req_cfile)) =>
        if profile != req_prof ||
          curve != req_curve ||
          kind != req_kind ||
          cfile != req_cfile {
          return Err("Matrix metadata mismatch on slice " + sid)
        }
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
    if !wp_is_lower_hex_of_len(tx_b, 64) || tx_b != tx_c {
      return Err("Transcript mismatch on slice " + sid)
    }
    let csha_rec = json_str(s, "corpus_sha256", "slice")
    let csha_live = match corpus_sha_cache.get(cfile) {
      Some(h) => h
      None => {
        let h = @codec.sha256_hex(read_repo_file_bytes(cfile))
        corpus_sha_cache.set(cfile, h)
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
    let cand_nat = json_int(cand_st, "native_verify_ffi_calls", "cand.stages")
    let cand_nval = json_int(cand_st, "native_valid_calls", "cand.stages")
    let cand_nrej = json_int(cand_st, "native_reject_calls", "cand.stages")
    let cand_pfb = json_int(cand_st, "portable_fallback_calls", "cand.stages")
    let cand_port = json_int(cand_st, "portable_reverify_calls", "cand.stages")
    let _ = json_int(cand_st, "infinity_disambig_calls", "cand.stages")
    if cand_pfb != 0 || cand_port != 0 {
      return Err("Candidate portable fallback/reverify != 0 on " + sid)
    }
    if cand_nval + cand_nrej != cand_nat {
      return Err("Candidate native_valid + native_reject != native_verify_ffi on " + sid)
    }
  }
  if seen_ids.length() != k_fast_reject_required_matrix.length() ||
    slices.length() != k_fast_reject_required_matrix.length() {
    return Err("Missing required profile-by-slice matrix entry")
  }

  // 5. Recompute & verify canonical receipt_payload_sha256 + independent code pin
  if verify_payload_pin {
    let pinned_payload_sha = json_str(root, "receipt_payload_sha256", "fast_reject")
    let live_payload_sha = match wp_compute_fast_reject_payload_sha256(root) {
      Ok(h) => h
      Err(e) => return Err(e)
    }
    if live_payload_sha != pinned_payload_sha {
      return Err(
        "Fast-reject receipt_payload_sha256 mismatch: expected=" +
        pinned_payload_sha +
        " actual=" +
        live_payload_sha,
      )
    }
    if expected_independent_sha != "" &&
      live_payload_sha != expected_independent_sha {
      return Err(
        "Fast-reject independent payload SHA-256 pin mismatch: pinned_const=" +
        expected_independent_sha +
        " actual=" +
        live_payload_sha,
      )
    }
  }
  Ok(slices.length())
}

///|
/// Independent live library verification-equivalence replay (`R1-26`).
/// Executes all 16 pinned Wycheproof slices directly through the compiled
/// `libs/crypto_ecdsa` test build to confirm per-vector verdict counts,
/// transcript SHA-256 digests, and exact 7-counter `VerifyStageSnapshot` parity.
/// Strictly separated from `admit_fast_reject_throughput_receipt` (which binds
/// throughput claims solely to the verified on-disk `native_runner.exe` and
/// `selune_mcw.exe` executables).
fn replay_fast_reject_verification_equivalence(
  raw_json : String,
) -> Result[Int, String] {
  let root = json_obj(
    @json.parse(raw_json) catch {
      _ => return Err("Failed to parse wycheproof-fast-reject-v032.json")
    },
    "fast_reject_replay",
  )
  let slices = json_arr(
    match root.get("slices") {
      Some(v) => v
      None => return Err("Missing slices")
    },
    "slices",
  )
  let corpus_vec_cache : Map[String, Array[WpSliceVec]] = Map([])
  for i = 0; i < slices.length(); i = i + 1 {
    let s = json_obj(slices[i], "slice")
    let sid = json_str(s, "slice_id", "slice")
    let profile = json_str(s, "profile", "slice")
    let curve = json_str(s, "curve", "slice")
    let kind = json_str(s, "slice_kind", "slice")
    let cfile = json_str(s, "corpus_file", "slice")
    let tx_c = json_str(s, "transcript_sha256_candidate", "slice")
    let cand_o = json_obj(s.get("candidate").unwrap(), "slice.candidate")
    let cand_st = json_obj(cand_o.get("stage_call_counts").unwrap(), "cand.stages")
    let cand_dec = json_int(cand_st, "decompress_calls", "cand.stages")
    let cand_nat = json_int(cand_st, "native_verify_ffi_calls", "cand.stages")
    let cand_nval = json_int(cand_st, "native_valid_calls", "cand.stages")
    let cand_nrej = json_int(cand_st, "native_reject_calls", "cand.stages")
    let cand_inf = json_int(cand_st, "infinity_disambig_calls", "cand.stages")

    let all_vecs = wp_load_corpus_vectors(cfile, curve, corpus_vec_cache)
    let slice_vecs = wp_filter_slice_vectors(all_vecs, kind)
    let live = wp_run_slice_live(profile, slice_vecs)
    if live.vectors != json_int(s, "vectors", "slice") ||
      live.valid != json_int(s, "valid", "slice") ||
      live.invalid_signature != json_int(s, "invalid_signature", "slice") ||
      live.malformed_input != json_int(s, "malformed_input", "slice") {
      return Err("Live verdict count mismatch on slice " + sid)
    }
    if live.transcript_sha256 != tx_c {
      return Err(
        "Live candidate transcript mismatch on slice " +
        sid +
        ": receipt=" +
        tx_c +
        " live=" +
        live.transcript_sha256,
      )
    }
    if live.stages.decompress_calls != cand_dec ||
      live.stages.native_verify_calls != cand_nat ||
      live.stages.native_valid_calls != cand_nval ||
      live.stages.native_reject_calls != cand_nrej ||
      live.stages.native_valid_calls + live.stages.native_reject_calls !=
      live.stages.native_verify_calls ||
      live.stages.portable_fallback_calls != 0 ||
      live.stages.portable_reverify_calls != 0 ||
      live.stages.infinity_disambig_calls != cand_inf {
      return Err("Live artifact-bound stage counter mismatch on slice " + sid)
    }
  }
  if slices.length() != k_fast_reject_required_matrix.length() {
    return Err("Missing required profile-by-slice matrix entry in replay")
  }
  Ok(slices.length())
}

///|
test "V032-H-013a (R1-26): wycheproof-fast-reject-v032.json throughput receipt & on-disk binary hash/size admission + negative controls" {
  let raw = read_receipt_file("wycheproof-fast-reject-v032.json")
  match
    admit_fast_reject_throughput_receipt(
      raw, true, k_pinned_fast_reject_payload_sha256,
    ) {
    Ok(n) => assert_eq(n, 16)
    Err(e) => abort(e)
  }
  // Negative control 1: candidate per-vector transcript mismatch MUST block comparative claim
  let bad_tx = raw.replace(
    old="\"transcript_sha256_candidate\": \"a2003fd2",
    new="\"transcript_sha256_candidate\": \"00000000",
  )
  match admit_fast_reject_throughput_receipt(bad_tx, false, "") {
    Err(msg) => assert_true(msg.contains("Transcript mismatch"))
    Ok(_) => abort("Negative control failed: transcript mismatch did not block comparative claim")
  }
  // Negative control 2: mismatched corpus digest MUST block comparative claim
  let bad_corpus = raw.replace(
    old="\"corpus_sha256\": \"d3729ce8",
    new="\"corpus_sha256\": \"ffffffff",
  )
  match admit_fast_reject_throughput_receipt(bad_corpus, false, "") {
    Err(msg) => assert_true(msg.contains("Corpus SHA-256 mismatch"))
    Ok(_) => abort("Negative control failed: mismatched corpus did not block comparative claim")
  }
  // Negative control 3: mismatched native_runner checksum MUST block comparative claim
  let bad_ck = raw.replace(
    old="\"self_check_checksum_candidate\": 1305428567",
    new="\"self_check_checksum_candidate\": 1305428568",
  )
  match admit_fast_reject_throughput_receipt(bad_ck, false, "") {
    Err(msg) => assert_true(msg.contains("self_check_checksum mismatch"))
    Ok(_) => abort("Negative control failed: checksum mismatch did not block comparative claim")
  }
  // Negative control 4: drifted candidate source SHA-256 MUST fail
  let bad_src = raw.replace(
    old="\"libs/crypto_ecdsa/verify.mbt\": \"",
    new="\"libs/crypto_ecdsa/verify.mbt\": \"0",
  )
  match admit_fast_reject_throughput_receipt(bad_src, false, "") {
    Err(msg) => assert_true(msg.contains("Candidate source SHA-256 mismatch"))
    Ok(_) => abort("Negative control failed: drifted candidate source hash accepted")
  }
  // Negative control 5: drifted candidate_source_tree_sha256 MUST fail
  let bad_tree = raw.replace(
    old="\"candidate_source_tree_sha256\": \"",
    new="\"candidate_source_tree_sha256\": \"f",
  )
  match admit_fast_reject_throughput_receipt(bad_tree, false, "") {
    Err(msg) => assert_true(msg.contains("Candidate source tree SHA-256 mismatch"))
    Ok(_) => abort("Negative control failed: drifted candidate source tree digest accepted")
  }
  // Negative control 6: duplicate slice_id MUST fail unique matrix check
  let dup_slice = raw.replace(
    old="\"slice_id\": \"secp256k1_bitcoin_invalid\"",
    new="\"slice_id\": \"secp256k1_bitcoin_valid\"",
  )
  match admit_fast_reject_throughput_receipt(dup_slice, false, "") {
    Err(msg) => assert_true(msg.contains("Duplicate slice_id"))
    Ok(_) => abort("Negative control failed: duplicate slice_id accepted")
  }
  // Negative control 7: swapped (profile, slice_kind) MUST fail unique matrix check
  let bad_pair = raw.replace(
    old="\"slice_kind\": \"invalid_only\"",
    new="\"slice_kind\": \"valid_only\"",
  )
  match admit_fast_reject_throughput_receipt(bad_pair, false, "") {
    Err(msg) => assert_true(msg.contains("Duplicate (profile, slice_kind)"))
    Ok(_) => abort("Negative control failed: duplicate (profile, slice_kind) accepted")
  }
  // Negative control 8: non-zero candidate portable_fallback_calls MUST fail
  let bad_pfb = raw.replace(
    old="\"portable_fallback_calls\": 0",
    new="\"portable_fallback_calls\": 1",
  )
  match admit_fast_reject_throughput_receipt(bad_pfb, false, "") {
    Err(msg) => assert_true(msg.contains("portable fallback/reverify != 0"))
    Ok(_) => abort("Negative control failed: non-zero portable_fallback_calls accepted")
  }
  // Negative control 9: missing required slice in matrix MUST fail exact 16-entry cardinality check
  let bad_missing = raw.replace(
    old="\"slice_id\": \"secp256k1_cip49_full\"",
    new="\"slice_id\": \"secp256k1_bogus_slice\"",
  )
  match admit_fast_reject_throughput_receipt(bad_missing, false, "") {
    Err(msg) => assert_true(msg.contains("Unexpected slice_id not in required matrix"))
    Ok(_) => abort("Negative control failed: unexpected/missing matrix slice accepted")
  }
  // Negative control 10 (R1-26): forged native_runner SHA-256 (valid 64-hex shape!) MUST fail on-disk binary hash check EVEN without payload pin check
  let bad_nr_sha = raw.replace(
    old="\"native_runner_sha256\": \"e5afe9cb",
    new="\"native_runner_sha256\": \"00000000",
  )
  assert_true(bad_nr_sha != raw)
  match admit_fast_reject_throughput_receipt(bad_nr_sha, false, "") {
    Err(msg) => assert_true(msg.contains("Evaluated binary SHA-256 mismatch for native_runner"))
    Ok(_) => abort("Negative control failed: forged native_runner SHA-256 accepted")
  }
  // Negative control 11 (R1-26): forged native_runner byte size MUST fail on-disk binary size check EVEN without payload pin check
  let bad_nr_bytes = raw.replace(
    old="\"native_runner_bytes\": 2261040",
    new="\"native_runner_bytes\": 2261041",
  )
  assert_true(bad_nr_bytes != raw)
  match admit_fast_reject_throughput_receipt(bad_nr_bytes, false, "") {
    Err(msg) => assert_true(msg.contains("Evaluated binary byte-size mismatch for native_runner"))
    Ok(_) => abort("Negative control failed: forged native_runner byte size accepted")
  }
  // Negative control 12 (R1-26): forged selune_mcw SHA-256 (valid 64-hex shape!) MUST fail on-disk binary hash check EVEN without payload pin check
  let bad_mcw_sha = raw.replace(
    old="\"selune_mcw_sha256\": \"af7e5a97",
    new="\"selune_mcw_sha256\": \"11111111",
  )
  assert_true(bad_mcw_sha != raw)
  match admit_fast_reject_throughput_receipt(bad_mcw_sha, false, "") {
    Err(msg) => assert_true(msg.contains("Evaluated binary SHA-256 mismatch for selune_mcw"))
    Ok(_) => abort("Negative control failed: forged selune_mcw SHA-256 accepted")
  }
  // Negative control 13 (R1-26): forged selune_mcw byte size MUST fail on-disk binary size check EVEN without payload pin check
  let bad_mcw_bytes = raw.replace(
    old="\"selune_mcw_bytes\": 1313536",
    new="\"selune_mcw_bytes\": 1313535",
  )
  assert_true(bad_mcw_bytes != raw)
  match admit_fast_reject_throughput_receipt(bad_mcw_bytes, false, "") {
    Err(msg) => assert_true(msg.contains("Evaluated binary byte-size mismatch for selune_mcw"))
    Ok(_) => abort("Negative control failed: forged selune_mcw byte size accepted")
  }
  // Negative control 14 (R1-26): missing evaluated binary on disk MUST fail closed
  let bad_mcw_missing = raw.replace(
    old="selune_mcw.exe\"",
    new="selune_mcw_missing.exe\"",
  )
  assert_true(bad_mcw_missing != raw)
  match admit_fast_reject_throughput_receipt(bad_mcw_missing, false, "") {
    Err(msg) => assert_true(msg.contains("missing on disk"))
    Ok(_) => abort("Negative control failed: missing evaluated binary accepted")
  }
  // Negative control 15 (R1-26): path-traversal binary relpath MUST fail closed
  let bad_traversal = raw.replace(
    old="\"native_runner_relpath\": \"examples/",
    new="\"native_runner_relpath\": \"../examples/",
  )
  assert_true(bad_traversal != raw)
  match admit_fast_reject_throughput_receipt(bad_traversal, false, "") {
    Err(msg) => assert_true(msg.contains("Invalid evaluated binary relpath"))
    Ok(_) => abort("Negative control failed: traversal binary relpath accepted")
  }
  // Negative control 15b (R1-16): precedence_matrix_receipt c_abi_coverage != native_only MUST fail
  let bad_cabi_cov = raw.replace(
    old="\"c_abi_coverage\": \"native_only\"",
    new="\"c_abi_coverage\": \"all_targets\"",
  )
  assert_true(bad_cabi_cov != raw)
  match admit_fast_reject_throughput_receipt(bad_cabi_cov, false, "") {
    Err(msg) => assert_true(msg.contains("c_abi_coverage must be native_only"))
    Ok(_) => abort("Negative control failed: non-native_only c_abi_coverage accepted")
  }
  // Negative control 16: mutated receipt_payload_sha256 MUST fail payload self-pin gate
  let bad_pin = raw.replace(
    old="\"receipt_payload_sha256\": \"",
    new="\"receipt_payload_sha256\": \"0",
  )
  match
    admit_fast_reject_throughput_receipt(
      bad_pin, true, k_pinned_fast_reject_payload_sha256,
    ) {
    Err(msg) => assert_true(msg.contains("receipt_payload_sha256 mismatch"))
    Ok(_) => abort("Negative control failed: mutated receipt_payload_sha256 accepted")
  }
  // Negative control 17: independent code pin rejects co-mutated JSON
  match
    admit_fast_reject_throughput_receipt(
      raw,
      true,
      "0000000000000000000000000000000000000000000000000000000000000000",
    ) {
    Err(msg) => assert_true(msg.contains("independent payload SHA-256 pin mismatch"))
    Ok(_) => abort("Negative control failed: independent payload pin mismatch accepted")
  }
}

///|
test "V032-H-013b (R1-26): independent live library verification-equivalence replay (separated from throughput claim) + negative controls" {
  let raw = read_receipt_file("wycheproof-fast-reject-v032.json")
  match replay_fast_reject_verification_equivalence(raw) {
    Ok(n) => assert_eq(n, 16)
    Err(e) => abort(e)
  }
  // Negative control 1: forged candidate native_valid_calls MUST fail live library replay
  let bad_stage = raw.replace(
    old="\"native_valid_calls\": 162",
    new="\"native_valid_calls\": 161",
  )
  assert_true(bad_stage != raw)
  match replay_fast_reject_verification_equivalence(bad_stage) {
    Err(msg) => assert_true(msg.contains("Live artifact-bound stage counter mismatch"))
    Ok(_) => abort("Negative control failed: forged native_valid_calls accepted by live replay")
  }
  // Negative control 2: forged candidate decompress_calls MUST fail live library replay
  let bad_decomp = raw.replace(
    old="\"decompress_calls\": 162,\n          \"native_verify_ffi_calls\": 162,\n          \"native_valid_calls\": 162",
    new="\"decompress_calls\": 161,\n          \"native_verify_ffi_calls\": 162,\n          \"native_valid_calls\": 162",
  )
  assert_true(bad_decomp != raw)
  match replay_fast_reject_verification_equivalence(bad_decomp) {
    Err(msg) => assert_true(msg.contains("Live artifact-bound stage counter mismatch"))
    Ok(_) => abort("Negative control failed: forged decompress_calls passed live replay")
  }
  // Negative control 3: forged candidate transcript MUST fail live library replay
  let bad_tx = raw.replace(
    old="\"transcript_sha256_candidate\": \"a2003fd2",
    new="\"transcript_sha256_candidate\": \"00000000",
  )
  assert_true(bad_tx != raw)
  match replay_fast_reject_verification_equivalence(bad_tx) {
    Err(msg) => assert_true(msg.contains("Live candidate transcript mismatch"))
    Ok(_) => abort("Negative control failed: forged transcript passed live replay")
  }
}
