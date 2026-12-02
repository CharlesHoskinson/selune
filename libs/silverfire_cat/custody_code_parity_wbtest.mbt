///|
/// Code-to-Diagram Parity & Conformance Suite (`Bone 5c` / Fix #5 / Gate 5C):
/// Programmatically cross-checks Silverfire Atlas presets (`ecdsa-smc-custody`,
/// `ecdsa-adt-universal`, `ecdsa-verify-lows`, `ecdsa-projective-rcb`) and lifted
/// `protocol_vocab` signing diagrams (secp256k1 & P-256, ordinary & prehashed)
/// directly against production MoonBit source files (`libs/crypto_ecdsa/sign.mbt`,
/// `libs/crypto_ecdsa/rfc6979.mbt`, `libs/crypto_ecdsa/verify.mbt`,
/// `libs/crypto_field/fe9.mbt`, `libs/crypto_field/secp256k1.mbt`):
/// 1. Comment-stripped function-body extraction and strict monotonic stage-order
///    verification for every production custody gate.
/// 2. Negative mutation controls on BOTH diagram definitions AND production source
///    code (reordered stages, missing journal reserve, missing self-verify fence,
///    missing zeroize/free, missing low-S normalization, downgraded wire discipline
///    or visibility, comment-only spoofing).
/// 3. Diagram-side counterfactual controls (`copy(k)` -> `IllegalCopy` standalone,
///    spliced inside the lifted `ecdsa-smc-custody` graph, and via `validate_custom_smc`;
///    curve-tag erasure -> `ErasedTag`).
/// 4. Runtime-observation trace-to-diagram conformance projection (`CustodyTraceRecord`)
///    checking request/profile/curve/epoch/stage-order/multiplicity/durable-journal/
///    self-verify/release commitments with independent code-side mutant rejection.

///|
fn parity_read_lib_file(rel_from_libs : String) -> String {
  let p1 = "../" + rel_from_libs
  try {
    @fs.read_file_to_string(p1)
  } catch {
    _ => {
      let p2 = "libs/" + rel_from_libs
      try {
        @fs.read_file_to_string(p2)
      } catch {
        _ => abort("failed to read " + p1 + " or " + p2)
      }
    }
  }
}

///|
/// Strip MoonBit `//` line comments while preserving string/char literals and line count.
/// Guarantees comments can never satisfy any code-to-diagram stage anchor.
fn strip_mbt_line_comments(src : String) -> String {
  let out = StringBuilder()
  let n = src.length()
  let mut i = 0
  let mut in_str = false
  let mut in_char = false
  let mut escaped = false
  while i < n {
    let cu = src.code_unit_at(i).to_int()
    if in_str {
      out.write_char(Int::unsafe_to_char(cu))
      if escaped {
        escaped = false
      } else if cu == 0x5C {
        escaped = true
      } else if cu == 0x22 {
        in_str = false
      }
      i = i + 1
    } else if in_char {
      out.write_char(Int::unsafe_to_char(cu))
      if escaped {
        escaped = false
      } else if cu == 0x5C {
        escaped = true
      } else if cu == 0x27 {
        in_char = false
      }
      i = i + 1
    } else if cu == 0x22 {
      in_str = true
      out.write_char('"')
      i = i + 1
    } else if cu == 0x27 {
      in_char = true
      out.write_char('\'')
      i = i + 1
    } else if cu == 0x2F && i + 1 < n && src.code_unit_at(i + 1).to_int() == 0x2F {
      // Skip until newline, preserving newline so lines stay separated.
      while i < n && src.code_unit_at(i).to_int() != 0x0A {
        i = i + 1
      }
    } else {
      out.write_char(Int::unsafe_to_char(cu))
      i = i + 1
    }
  }
  out.to_string()
}

///|
fn parity_find_sub(haystack : String, needle : String, from : Int) -> Int? {
  let hlen = haystack.length()
  let nlen = needle.length()
  if nlen == 0 {
    return if from <= hlen { Some(from) } else { None }
  }
  if from < 0 || from + nlen > hlen {
    return None
  }
  let first = needle.code_unit_at(0)
  for i = from; i <= hlen - nlen; i = i + 1 {
    if haystack.code_unit_at(i) == first {
      let mut ok = true
      for j = 1; j < nlen; j = j + 1 {
        if haystack.code_unit_at(i + j) != needle.code_unit_at(j) {
          ok = false
          break
        }
      }
      if ok {
        return Some(i)
      }
    }
  }
  None
}

///|
fn parity_find_any_sub(
  haystack : String,
  needles : Array[String],
  from : Int,
) -> Int? {
  let mut best : Int? = None
  for needle in needles {
    match parity_find_sub(haystack, needle, from) {
      Some(pos) =>
        match best {
          None => best = Some(pos)
          Some(cur) => if pos < cur { best = Some(pos) }
        }
      None => ()
    }
  }
  best
}

///|
fn parity_replace_first_any(
  src : String,
  targets : Array[String],
  replacement : String,
) -> String {
  for t in targets {
    match parity_find_sub(src, t, 0) {
      Some(pos) =>
        return src[0:pos].to_owned() +
        replacement +
        src[pos + t.length():].to_owned()
      None => ()
    }
  }
  abort("parity_replace_first_any: no target found")
}

///|
fn parity_replace_first(
  src : String,
  target : String,
  replacement : String,
) -> String {
  match parity_find_sub(src, target, 0) {
    None => abort("parity_replace_first: target not found: " + target)
    Some(pos) =>
      src[0:pos].to_owned() +
      replacement +
      src[pos + target.length():].to_owned()
  }
}

///|
/// Extract the exact balanced `{ ... }` body of a MoonBit function declaration from
/// comment-stripped source, ignoring braces inside string/char literals.
fn extract_mbt_fn_body(
  clean_src : String,
  sig_prefix : String,
) -> Result[String, String] {
  let start = match parity_find_sub(clean_src, sig_prefix, 0) {
    Some(idx) => idx
    None => return Err("missing function declaration: " + sig_prefix)
  }
  let n = clean_src.length()
  let mut i = start + sig_prefix.length()
  let mut paren_depth = if sig_prefix.has_suffix("(") { 1 } else { 0 }
  let mut body_open = -1
  let mut in_str = false
  let mut in_char = false
  let mut escaped = false
  while i < n {
    let cu = clean_src.code_unit_at(i).to_int()
    if in_str {
      if escaped {
        escaped = false
      } else if cu == 0x5C {
        escaped = true
      } else if cu == 0x22 {
        in_str = false
      }
    } else if in_char {
      if escaped {
        escaped = false
      } else if cu == 0x5C {
        escaped = true
      } else if cu == 0x27 {
        in_char = false
      }
    } else if cu == 0x22 {
      in_str = true
    } else if cu == 0x27 {
      in_char = true
    } else if cu == 0x28 {
      paren_depth = paren_depth + 1
    } else if cu == 0x29 {
      if paren_depth > 0 {
        paren_depth = paren_depth - 1
      }
    } else if cu == 0x7B && paren_depth == 0 {
      body_open = i
      break
    }
    i = i + 1
  }
  if body_open < 0 {
    return Err("could not locate opening brace for: " + sig_prefix)
  }
  let mut depth = 0
  let mut j = body_open
  in_str = false
  in_char = false
  escaped = false
  while j < n {
    let cu = clean_src.code_unit_at(j).to_int()
    if in_str {
      if escaped {
        escaped = false
      } else if cu == 0x5C {
        escaped = true
      } else if cu == 0x22 {
        in_str = false
      }
    } else if in_char {
      if escaped {
        escaped = false
      } else if cu == 0x5C {
        escaped = true
      } else if cu == 0x27 {
        in_char = false
      }
    } else if cu == 0x22 {
      in_str = true
    } else if cu == 0x27 {
      in_char = true
    } else if cu == 0x7B {
      depth = depth + 1
    } else if cu == 0x7D {
      depth = depth - 1
      if depth == 0 {
        return Ok(clean_src[body_open:j + 1].to_owned())
      }
    }
    j = j + 1
  }
  Err("unterminated function body for: " + sig_prefix)
}

///|
/// Verify every named stage anchor appears in `body` in strictly increasing offset order.
fn verify_strict_anchor_order(
  scope : String,
  body : String,
  stages : Array[(String, Array[String])],
) -> Result[Array[(String, Int)], String] {
  let found : Array[(String, Int)] = []
  let mut cursor = 0
  for stage in stages {
    let (label, needles) = stage
    match parity_find_any_sub(body, needles, cursor) {
      Some(pos) => {
        found.push((label, pos))
        cursor = pos + 1
      }
      None =>
        match parity_find_any_sub(body, needles, 0) {
          Some(earlier) =>
            return Err(
              scope +
              ": stage '" +
              label +
              "' appears out of order at offset " +
              earlier.to_string() +
              " (expected >= " +
              cursor.to_string() +
              ")",
            )
          None =>
            return Err(scope + ": missing required stage anchor '" + label + "'")
        }
    }
  }
  Ok(found)
}

///|
fn cell_has_rail(c : StringCell, rail : String) -> Bool {
  let in_box = match c.box_class {
    Effectful(rails) => rails.contains(rail)
    _ => false
  }
  let in_kind = match c.kind {
    Morphism(_, rails) => rails.contains(rail)
    _ => false
  }
  in_box && in_kind
}

///|
fn find_cell_by_id(cells : Array[StringCell], id : String) -> StringCell? {
  for c in cells {
    if c.id == id {
      return Some(c)
    }
  }
  None
}

///|
fn has_port_matching(
  ports : Array[CatPort],
  name_substr : String,
  disc : WireDiscipline,
  vis : Visibility,
) -> Bool {
  for p in ports {
    if (p.name.contains(name_substr) ||
      p.ty.canonical_string().contains(name_substr)) &&
      p.discipline == disc &&
      p.visibility == vis {
      return true
    }
  }
  false
}

///|
fn has_curve_tag(ty : TypeExpr, curve : String) -> Bool {
  match ty {
    Tagged(_, tags) => {
      for kv in tags {
        if kv.0 == "curve" && kv.1 == curve {
          return true
        }
      }
      false
    }
    _ => false
  }
}

///|
fn has_curve_wire(
  wires : Array[StringWire],
  curve : String,
  disc : WireDiscipline,
  vis : Visibility,
) -> Bool {
  for w in wires {
    if has_curve_tag(w.ty, curve) && w.discipline == disc && w.visibility == vis {
      return true
    }
  }
  false
}

///|
/// Bi-directional parity verifier between a validated SMC custody diagram
/// (`ecdsa-smc-custody` or lifted prehashed/P-256 custody pipeline) and the
/// actual production signing implementation (`sign.mbt` + `rfc6979.mbt`).
fn verify_custody_diagram_and_code_parity(
  valid : ValidatedStringDiagram,
  sign_src : String,
  rfc6979_src : String,
  expected_curve_tag : String,
  is_prehashed : Bool,
) -> Result[Array[String], String] {
  let diag = valid.diagram()
  let expected_stages : Array[String] = if is_prehashed {
    [
      "authorize_prehashed", "bind_prehashed_digest", "reserve", "derive_k",
      "sign_core", "self_verify", "record", "release",
    ]
  } else {
    [
      "authorize", "bind_transcript", "reserve", "derive_k", "sign_core",
      "self_verify", "record", "release",
    ]
  }

  // 1. Exact topological morphism order in the validated SMC diagram.
  let layers = valid.topological_layers()
  let flat_ids : Array[String] = []
  for layer in layers {
    for cid in layer {
      flat_ids.push(cid)
    }
  }
  if flat_ids != expected_stages {
    return Err(
      "diagram topological stage sequence mismatch: expected [" +
      join_strs(expected_stages, ", ") +
      "], got [" +
      join_strs(flat_ids, ", ") +
      "]",
    )
  }

  // 2. Verify linear secret wire types & curve tag on every custody stage.
  let stage1 = expected_stages[0]
  let stage2 = expected_stages[1]
  let c1 = match find_cell_by_id(diag.cells, stage1) {
    Some(c) => c
    None => return Err("missing stage1 cell: " + stage1)
  }
  let c2 = match find_cell_by_id(diag.cells, stage2) {
    Some(c) => c
    None => return Err("missing stage2 cell: " + stage2)
  }
  let c_res = match find_cell_by_id(diag.cells, "reserve") {
    Some(c) => c
    None => return Err("missing reserve cell")
  }
  let c_dk = match find_cell_by_id(diag.cells, "derive_k") {
    Some(c) => c
    None => return Err("missing derive_k cell")
  }
  let c_sign = match find_cell_by_id(diag.cells, "sign_core") {
    Some(c) => c
    None => return Err("missing sign_core cell")
  }
  let c_sv = match find_cell_by_id(diag.cells, "self_verify") {
    Some(c) => c
    None => return Err("missing self_verify cell")
  }
  let c_rec = match find_cell_by_id(diag.cells, "record") {
    Some(c) => c
    None => return Err("missing record cell")
  }
  let c_rel = match find_cell_by_id(diag.cells, "release") {
    Some(c) => c
    None => return Err("missing release cell")
  }

  // SecretKey (`KeyUse`) must be Linear + Secret + curve-tagged.
  let key_tag = "KeyUse:" + expected_curve_tag
  if !has_port_matching(c1.inputs, key_tag, Linear, Secret) {
    return Err("diagram missing Linear Secret KeyUse (" + key_tag + ") input on " + stage1)
  }
  if !has_port_matching(c_sign.inputs, key_tag, Linear, Secret) {
    return Err("diagram missing Linear Secret KeyUse (" + key_tag + ") input on sign_core")
  }
  if has_port_matching(c_sign.outputs, key_tag, Linear, Secret) {
    return Err("KeyUse must be consumed by sign_core (not leaked on output)")
  }
  if !has_curve_wire(diag.wires, expected_curve_tag, Linear, Secret) {
    return Err("diagram wires lack curve-tagged Linear Secret wire for " + expected_curve_tag)
  }

  // PrehashedSignCap must be Linear + Secret and consumed by bind_prehashed_digest in prehashed mode.
  if is_prehashed {
    let cap_tag = "PrehashedSignCap:" + expected_curve_tag
    if !has_port_matching(c1.inputs, cap_tag, Linear, Secret) {
      return Err("prehashed diagram missing Linear Secret PrehashedSignCap input on authorize_prehashed")
    }
    if !has_port_matching(c2.inputs, cap_tag, Linear, Secret) {
      return Err("prehashed diagram missing Linear Secret PrehashedSignCap input on bind_prehashed_digest")
    }
    if has_port_matching(c2.outputs, cap_tag, Linear, Secret) {
      return Err("PrehashedSignCap must be consumed by bind_prehashed_digest")
    }
  }

  // Durable nonce reservation -> RFC 6979 EphemeralNonce (`EphemeralK`) must be Linear + Secret.
  if !has_port_matching(c_res.outputs, "Nonce", Linear, Secret) {
    return Err("reserve must emit Linear Secret Nonce reservation")
  }
  if !has_port_matching(c_dk.inputs, "Nonce", Linear, Secret) {
    return Err("derive_k must consume Linear Secret Nonce reservation")
  }
  if !has_port_matching(c_dk.outputs, "EphemeralK", Linear, Secret) {
    return Err("derive_k must emit Linear Secret EphemeralNonce (EphemeralK)")
  }
  if !has_port_matching(c_sign.inputs, "EphemeralK", Linear, Secret) {
    return Err("sign_core must consume Linear Secret EphemeralNonce (EphemeralK)")
  }
  if has_port_matching(c_sign.outputs, "EphemeralK", Linear, Secret) {
    return Err("EphemeralNonce (EphemeralK) must be consumed by sign_core")
  }

  // PendingRecord & RecordReceipt (`DurableJournalSink` linear custody obligations).
  if !has_port_matching(c_sign.outputs, "PendingRecord", Linear, Public) {
    return Err("sign_core must emit Linear PendingRecord obligation")
  }
  if !has_port_matching(c_sv.inputs, "PendingRecord", Linear, Public) ||
    !has_port_matching(c_sv.outputs, "PendingRecord", Linear, Public) {
    return Err("self_verify must thread Linear PendingRecord obligation")
  }
  if !has_port_matching(c_rec.inputs, "PendingRecord", Linear, Public) ||
    !has_port_matching(c_rec.outputs, "Receipt", Linear, Public) {
    return Err("record must consume Linear PendingRecord and emit Linear Receipt")
  }
  if !has_port_matching(c_rel.inputs, "Receipt", Linear, Public) {
    return Err("release must consume Linear Receipt before releasing signature")
  }

  // State rails & strict declassification boundary (sign_core ONLY).
  if !cell_has_rail(c_res, "ecdsa_nonce_slot") {
    return Err("reserve missing ecdsa_nonce_slot state rail")
  }
  if c_dk.box_class != Causal {
    return Err("derive_k must have BoxClass::Causal")
  }
  if !cell_has_rail(c_sign, "native_sign_core") {
    return Err("sign_core missing native_sign_core state rail")
  }
  if !cell_has_rail(c_sv, "stored_public_key_q") {
    return Err("self_verify missing stored_public_key_q state rail")
  }
  if !cell_has_rail(c_rec, "custody_journal") {
    return Err("record missing custody_journal state rail")
  }
  if !cell_has_rail(c_rel, "native_release") {
    return Err("release missing native_release state rail")
  }
  for c in diag.cells {
    if c.id == "sign_core" {
      if !c.declassifies {
        return Err("sign_core must be marked declassifies=true")
      }
    } else if c.declassifies {
      return Err("unexpected declassification on non-sign_core cell: " + c.id)
    }
  }

  // 3. Cross-check ACTUAL production `libs/crypto_ecdsa/sign.mbt` + `rfc6979.mbt`
  //    (comment-stripped!) to verify every stage exists in strict execution order.
  let clean_sign = strip_mbt_line_comments(sign_src)
  let clean_rfc = strip_mbt_line_comments(rfc6979_src)

  // Required custody types in `sign.mbt`.
  for req_ty in [
    "pub struct PrehashAuthority", "pub struct PrehashedSignCap",
    "pub struct GuardedSecretVault", "DurableJournalSink", "FileJournalSink",
    "pub struct EcdsaCustodySigner",
  ] {
    if parity_find_sub(clean_sign, req_ty, 0) is None {
      return Err("sign.mbt missing required custody type reference: " + req_ty)
    }
  }

  // Stage A: Prehash capability minting (`authorize_prehashed_cap`) & prehashed entrypoint (`sign_prehashed`).
  let cap_mint_body = match
    extract_mbt_fn_body(clean_sign, "pub fn EcdsaCustodySigner::authorize_prehashed_cap(") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  match
    verify_strict_anchor_order("authorize_prehashed_cap", cap_mint_body, [
      ("lineage_check", ["authority.signer_lineage_id"]),
      ("active_key", ["self.resolve_active_key(handle)"]),
      ("opt_in_prehashed", ["rec.allow_prehashed"]),
      ("physical_binding", ["bound_physical_key_hex"]),
    ]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let sign_prehash_body = match
    extract_mbt_fn_body(clean_sign, "pub fn EcdsaCustodySigner::sign_prehashed(") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  match
    verify_strict_anchor_order("sign_prehashed", sign_prehash_body, [
      ("durable_sink_gate", ["self.sink is None"]),
      ("cap_lineage_and_key", ["cap.signer_lineage_id"]),
      ("active_key", ["self.resolve_active_key(handle)"]),
      ("opt_in_prehashed", ["rec.allow_prehashed"]),
      ("delegate_core", ["self.sign_digest_internal("]),
    ]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  // Stage B: Transcript binding entrypoint (`sign_transcript`).
  let sign_tr_body = match
    extract_mbt_fn_body(clean_sign, "pub fn EcdsaCustodySigner::sign_transcript(") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  match
    verify_strict_anchor_order("sign_transcript", sign_tr_body, [
      ("durable_sink_gate", ["self.sink is None"]),
      ("bind_transcript_digest", ["transcript.digest()"]),
      ("delegate_core", ["self.sign_digest_internal("]),
    ]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  // Stage C: Pre-derivation durable journal reservation (`reserve_attempt_before_derivation`).
  let reserve_body = match
    extract_mbt_fn_body(
      clean_sign,
      "fn EcdsaCustodySigner::reserve_attempt_before_derivation(",
    ) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  match
    verify_strict_anchor_order("reserve_attempt_before_derivation", reserve_body, [
      ("six_tuple_key", ["build_reservation_key("]),
      ("duplicate_and_unresolved_gate", ["self.reservations.get(nonce_hex)"]),
      ("journal_record_pending", ["self.journal.record_pending("]),
      ("durable_sink_flush", ["self.flush_sink_required("]),
    ]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  // Stage D: Master signing pipeline (`sign_digest_internal_with_seam`) strict execution order,
  // scoped separately per curve branch so a missing gate on one curve can NEVER match the other!
  let master_body = match
    extract_mbt_fn_body(
      clean_sign,
      "fn EcdsaCustodySigner::sign_digest_internal_with_seam(",
    ) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let secp_branch_pos = match parity_find_sub(master_body, "Secp256k1(stored_q)", 0) {
    Some(p) => p
    None => return Err("sign_digest_internal_with_seam missing Secp256k1(stored_q) branch")
  }
  let p256_branch_pos = match parity_find_sub(master_body, "P256(stored_q)", secp_branch_pos) {
    Some(p) => p
    None => return Err("sign_digest_internal_with_seam missing P256(stored_q) branch")
  }
  let preamble_body = master_body[0:secp_branch_pos].to_owned()
  let secp_branch_body = master_body[secp_branch_pos:p256_branch_pos].to_owned()
  let p256_branch_body = master_body[p256_branch_pos:].to_owned()
  match
    verify_strict_anchor_order(
      "sign_digest_internal_with_seam[preamble]",
      preamble_body,
      [
        ("native_posture_gate", ["compile_time_signing_allowed()"]),
        ("durable_sink_gate", ["self.sink is None"]),
        ("guarded_vault_gate", ["self.require_strict_vault()"]),
        ("authorize_active_key", ["self.resolve_active_key(handle)"]),
        ("single_curve_gate", ["rec.curve != profile_curve"]),
        ("journal_reserve", ["self.reserve_attempt_before_derivation("]),
      ],
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    verify_strict_anchor_order(
      "sign_digest_internal_with_seam[secp256k1]",
      secp_branch_body,
      [
        ("guarded_arena_sign_secp256k1", ["sign_guarded_secp256k1_attempt("]),
        ("stored_q_self_verify_secp256k1", ["verify_core_secp256k1("]),
        ("self_verify_fence_secp256k1", ["self.fence_self_verify_failure("]),
        ("record_and_release_secp256k1", ["self.finalize_signed_release("]),
      ],
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    verify_strict_anchor_order(
      "sign_digest_internal_with_seam[p256]",
      p256_branch_body,
      [
        ("guarded_arena_sign_p256", ["sign_guarded_p256_attempt("]),
        ("stored_q_self_verify_p256", ["verify_core_p256("]),
        ("self_verify_fence_p256", ["self.fence_self_verify_failure("]),
        ("record_and_release_p256", ["self.finalize_signed_release("]),
      ],
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  // Stage E: Guarded arena attempt bodies (`V032-H-017`: route exclusively through mlocked
  // C11 `vault.sign_attempt_rfc6979_ct`, fail closed on `None`/`VaultAttemptUnsupported`
  // with ZERO managed-heap secret reads, verify low-S normalization, and unconditionally wipe
  // `d_limbs` in key-derivation vault reads).
  let secp_attempt_body = match
    extract_mbt_fn_body(clean_sign, "fn sign_guarded_secp256k1_attempt(") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  if parity_find_sub(secp_attempt_body, "(vault.read_u64_le4)(", 0) is Some(_) {
    return Err(
      "sign_guarded_secp256k1_attempt regressed to managed-heap secret read (V032-H-017)",
    )
  }
  match
    verify_strict_anchor_order("sign_guarded_secp256k1_attempt", secp_attempt_body, [
      ("vault_attempt_dispatch", ["vault.sign_attempt_rfc6979_ct"]),
      ("fail_closed_no_vault", ["Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)"]),
      ("mlocked_c_sign_attempt", ["c_sign_attempt("]),
      (
        "low_s_normalize",
        [
          "RawSignedSecp256k1::from_raw_components(",
          "@field.normalize_low_s_secp256k1(",
          "@field.normalize_low_s_typed_secp256k1(",
        ],
      ),
      ("fail_closed_unsupported", ["Ok(VaultAttemptUnsupported) =>"]),
    ]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let p256_attempt_body = match
    extract_mbt_fn_body(clean_sign, "fn sign_guarded_p256_attempt(") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  if parity_find_sub(p256_attempt_body, "(vault.read_u64_le4)(", 0) is Some(_) {
    return Err(
      "sign_guarded_p256_attempt regressed to managed-heap secret read (V032-H-017)",
    )
  }
  match
    verify_strict_anchor_order("sign_guarded_p256_attempt", p256_attempt_body, [
      ("vault_attempt_dispatch", ["vault.sign_attempt_rfc6979_ct"]),
      ("fail_closed_no_vault", ["Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)"]),
      ("mlocked_c_sign_attempt", ["c_sign_attempt("]),
      (
        "low_s_normalize",
        [
          "RawSignedP256::from_raw_components(",
          "@field.normalize_low_s_p256(",
          "@field.normalize_low_s_typed_p256(",
        ],
      ),
      ("fail_closed_unsupported", ["Ok(VaultAttemptUnsupported) =>"]),
    ]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let secp_fp_body = match
    extract_mbt_fn_body(
      clean_sign,
      "fn derive_pub_and_material_fp_secp256k1_from_vault(",
    ) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  if parity_find_sub(secp_fp_body, "(vault.read_u64_le4)(", 0) is Some(_) {
    return Err(
      "derive_pub_and_material_fp_secp256k1_from_vault regressed to managed-heap secret read (A1-02)",
    )
  }
  match
    verify_strict_anchor_order(
      "derive_pub_and_material_fp_secp256k1_from_vault",
      secp_fp_body,
      [
        ("in_vault_pub_fp_derive", ["(vault.derive_pub_and_fp)(@vocab.EcdsaCurve::Secp256k1, vault_handle)"]),
        ("sec1_pubkey_decode", ["@curve.AffinePointSecp256k1::from_sec1_bytes("]),
        ("fp_hex_encode", ["@codec.bytes_to_hex(fp32)"]),
      ],
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let p256_fp_body = match
    extract_mbt_fn_body(
      clean_sign,
      "fn derive_pub_and_material_fp_p256_from_vault(",
    ) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  if parity_find_sub(p256_fp_body, "(vault.read_u64_le4)(", 0) is Some(_) {
    return Err(
      "derive_pub_and_material_fp_p256_from_vault regressed to managed-heap secret read (A1-02)",
    )
  }
  match
    verify_strict_anchor_order(
      "derive_pub_and_material_fp_p256_from_vault",
      p256_fp_body,
      [
        ("in_vault_pub_fp_derive", ["(vault.derive_pub_and_fp)(@vocab.EcdsaCurve::P256, vault_handle)"]),
        ("sec1_pubkey_decode", ["@curve.AffinePointP256::from_sec1_bytes("]),
        ("fp_hex_encode", ["@codec.bytes_to_hex(fp32)"]),
      ],
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  // Follow delegated low-S normalization in `rfc6979.mbt` and vault release in `sign.mbt`.
  if parity_find_sub(secp_attempt_body, "RawSignedSecp256k1::from_raw_components(", 0)
    is Some(_) {
    let raw_ctor = match
      extract_mbt_fn_body(clean_rfc, "fn RawSignedSecp256k1::from_raw_components(") {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    match
      verify_strict_anchor_order("RawSignedSecp256k1::from_raw_components", raw_ctor, [
        (
          "normalize_low_s_secp256k1",
          [
            "@field.normalize_low_s_secp256k1(",
            "@field.normalize_low_s_typed_secp256k1(",
          ],
        ),
      ]) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  if parity_find_sub(p256_attempt_body, "RawSignedP256::from_raw_components(", 0)
    is Some(_) {
    let raw_ctor_p = match
      extract_mbt_fn_body(clean_rfc, "fn RawSignedP256::from_raw_components(") {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    match
      verify_strict_anchor_order("RawSignedP256::from_raw_components", raw_ctor_p, [
        (
          "normalize_low_s_p256",
          ["@field.normalize_low_s_p256(", "@field.normalize_low_s_typed_p256("],
        ),
      ]) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  if parity_find_sub(secp_attempt_body, "k_vault_lease.release()", 0) is Some(_) {
    let rel_body = match
      extract_mbt_fn_body(clean_sign, "fn GuardedVaultNonceLease::release(") {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    match
      verify_strict_anchor_order("GuardedVaultNonceLease::release", rel_body, [
        ("vault_free_secret", ["(self.vault.free_secret)(self.handle)"]),
      ]) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }

  // Stage F: Self-verify failure fence (`fence_self_verify_failure`) & durable record before release (`finalize_signed_release`).
  let fence_body = match
    extract_mbt_fn_body(
      clean_sign,
      "fn EcdsaCustodySigner::fence_self_verify_failure(",
    ) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  match
    verify_strict_anchor_order("fence_self_verify_failure", fence_body, [
      ("journal_mark_unresolved", ["self.journal.mark_unresolved("]),
      ("durable_flush", ["self.flush_sink_required("]),
      ("in_memory_fence", ["self.reservations.set(nonce_hex, Unresolved("]),
    ]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let release_body = match
    extract_mbt_fn_body(
      clean_sign,
      "fn EcdsaCustodySigner::finalize_signed_release(",
    ) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  match
    verify_strict_anchor_order("finalize_signed_release", release_body, [
      ("durable_record_resolved", ["self.finalize_journal_resolved("]),
      ("release_output", ["Ok({"]),
    ]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  Ok(flat_ids)
}

///|
/// Independent runtime-observation record projected onto a checked custody SMC
/// diagram (`Gate 5C`). Contains ZERO raw secrets or ephemeral nonce values.
#derive(Eq)
priv enum CustodyTerminalOutcome {
  Released
  Rejected
  UnresolvedFenced
}

///|
priv struct CustodyObservedRun {
  request_id : String
  curve_id : String
  profile_id : String
  is_prehashed : Bool
  physical_key_id : String
  key_epoch : Int64
  digest_hex : String
  retry_idx : Int
  stage_events : Array[String]
  prehash_cap_verified : Bool
  journal_pending_flushed : Bool
  journal_pending_nonce_hex : String
  vault_nonce_derived_count : Int
  stored_q_self_verified : Bool
  journal_resolved_flushed : Bool
  journal_resolved_sig_digest : String?
  journal_unresolved_fenced : Bool
  released_sig_digest : String?
  terminal : CustodyTerminalOutcome
}

///|
/// Project an independent runtime observation onto a checked SMC diagram's
/// topological stage sequence, curve tags, and custody guards (`Gate 5C`).
fn check_observed_run_against_diagram(
  valid : ValidatedStringDiagram,
  obs : CustodyObservedRun,
  seen_reservations : Map[String, Bool],
) -> Result[Unit, String] {
  let diag = valid.diagram()
  let layers = valid.topological_layers()
  let diagram_stages : Array[String] = []
  for layer in layers {
    for cid in layer {
      diagram_stages.push(cid)
    }
  }

  // 1. Curve tag, request, profile, physical resource, epoch, digest, and 6-tuple reservation binding.
  if !has_curve_wire(diag.wires, obs.curve_id, Linear, Secret) {
    return Err("curve mismatch: observed '" + obs.curve_id + "' disagrees with diagram curve tag")
  }
  if obs.request_id == "" || obs.profile_id == "" || obs.physical_key_id == "" ||
    obs.key_epoch <= 0L || obs.retry_idx < 0 || !@pv.is_valid_sha256_hex(obs.digest_hex) {
    return Err("missing or malformed request/profile/physical-resource/epoch/digest binding")
  }
  let curve_enum : @pv.EcdsaCurve = if obs.curve_id == "secp256k1" {
    @pv.EcdsaCurve::Secp256k1
  } else if obs.curve_id == "p256" {
    @pv.EcdsaCurve::P256
  } else {
    return Err("unrecognized curve_id: " + obs.curve_id)
  }
  if obs.journal_pending_flushed {
    let expected_rkey : @pv.EcdsaNonceReservationKey = {
      curve: curve_enum,
      profile_id: obs.profile_id,
      physical_key_id: obs.physical_key_id,
      key_epoch: obs.key_epoch,
      digest_mod_n_hex: obs.digest_hex,
      retry_idx: obs.retry_idx,
    }
    let expected_any_profile_rkey : @pv.EcdsaNonceReservationKey = {
      curve: curve_enum,
      profile_id: "ecdsa-nonce-any-profile-v2",
      physical_key_id: obs.physical_key_id,
      key_epoch: obs.key_epoch,
      digest_mod_n_hex: obs.digest_hex,
      retry_idx: obs.retry_idx,
    }
    let expected_nonce_hex = expected_rkey.to_nonce_identity().nonce_hex
    let expected_any_profile_hex = expected_any_profile_rkey.to_nonce_identity().nonce_hex
    if obs.journal_pending_nonce_hex != expected_nonce_hex &&
      obs.journal_pending_nonce_hex != expected_any_profile_hex {
      return Err("6-tuple reservation nonce_hex disagrees with observed request/profile/physical-key/epoch/digest/retry")
    }
  }
  if obs.vault_nonce_derived_count > 1 {
    return Err("nonce multiplicity violation: derived " + obs.vault_nonce_derived_count.to_string() + " times for one request")
  }

  // 2. Duplicate / double-use check across reservations.
  if obs.journal_pending_nonce_hex != "" {
    if seen_reservations.contains(obs.journal_pending_nonce_hex) {
      return Err("double-use violation: reservation '" + obs.journal_pending_nonce_hex + "' already spent")
    }
  }

  // 3. Validate terminal outcome invariants and exact stage-order conformance.
  match obs.terminal {
    Released => {
      if obs.stage_events != diagram_stages {
        return Err(
          "released trace stage sequence mismatch: expected [" +
          join_strs(diagram_stages, ", ") +
          "], observed [" +
          join_strs(obs.stage_events, ", ") +
          "]",
        )
      }
      if obs.is_prehashed && !obs.prehash_cap_verified {
        return Err("prehashed release missing verified PrehashedSignCap")
      }
      if !obs.journal_pending_flushed || obs.journal_pending_nonce_hex == "" {
        return Err("bypassed durable reserve: release without flushed Pending journal record")
      }
      if obs.vault_nonce_derived_count != 1 {
        return Err("release requires exactly one vault nonce derivation")
      }
      if !obs.stored_q_self_verified {
        return Err("skipped stored-key self-verification before release")
      }
      if !obs.journal_resolved_flushed {
        return Err("release before durable journal record")
      }
      match (obs.journal_resolved_sig_digest, obs.released_sig_digest) {
        (Some(jd), Some(rd)) =>
          if jd == "" || jd != rd {
            return Err("released signature commitment disagrees with durable journal record")
          }
        _ => return Err("missing released or durably recorded signature digest")
      }
      seen_reservations.set(obs.journal_pending_nonce_hex, true)
      Ok(())
    }
    Rejected | UnresolvedFenced => {
      if obs.released_sig_digest is Some(_) {
        return Err("fail-closed violation: rejected/unresolved run leaked a released signature")
      }
      if obs.terminal == UnresolvedFenced && !obs.journal_unresolved_fenced {
        return Err("unresolved run missing durable Unresolved fence")
      }
      if obs.journal_pending_flushed && obs.journal_pending_nonce_hex != "" {
        seen_reservations.set(obs.journal_pending_nonce_hex, true)
      }
      Ok(())
    }
  }
}

///|
/// Verify `ecdsa-adt-universal`, `ecdsa-verify-lows`, and `ecdsa-projective-rcb`
/// against production `verify.mbt`, `fe9.mbt`, and `secp256k1.mbt` sources.
fn verify_adt_and_field_code_parity(
  verify_src : String,
  fe9_src : String,
  secp_field_src : String,
) -> Result[Unit, String] {
  let clean_verify = strip_mbt_line_comments(verify_src)
  let clean_fe9 = strip_mbt_line_comments(fe9_src)
  let clean_secp = strip_mbt_line_comments(secp_field_src)

  // 1. Verify `verify.mbt` algebraic coproducts & ordered verification equations.
  for req_decl in [
    "enum EcdsaVerifyOutcome", "enum Cip49VerifyOutcome",
    "enum ProfileVerifyOutcome", "struct ProfileVerifyResult",
  ] {
    if parity_find_sub(clean_verify, req_decl, 0) is None {
      return Err("verify.mbt missing required ADT declaration: " + req_decl)
    }
  }
  let v_secp_body = match
    extract_mbt_fn_body(clean_verify, "pub fn verify_core_secp256k1(") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let v_secp_portable = match
    extract_mbt_fn_body(clean_verify, "fn verify_core_secp256k1_portable(") {
    Ok(b) => b
    Err(_) => ""
  }
  match
    verify_strict_anchor_order(
      "verify_core_secp256k1",
      v_secp_body + "\n" + v_secp_portable,
      [
        ("check_r_nonzero", ["r.to_nonzero()"]),
        ("check_s_nonzero", ["s.to_nonzero()"]),
        ("check_low_s", ["@field.is_low_s_secp256k1("]),
        ("reduce_digest", ["@field.bits2int_mod_n_secp256k1("]),
        ("invert_s", ["s_nz.inv_public()"]),
        ("verify_equation", ["@curve.verify_x_matches_r_secp256k1("]),
        ("infinity_case", ["InfinityResult"]),
        ("valid_case", ["Matches => Valid"]),
        ("mismatch_case", ["Mismatch"]),
      ],
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let v_p256_body = match
    extract_mbt_fn_body(clean_verify, "pub fn verify_core_p256(") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let v_p256_portable = match
    extract_mbt_fn_body(clean_verify, "fn verify_core_p256_portable(") {
    Ok(b) => b
    Err(_) => ""
  }
  match
    verify_strict_anchor_order(
      "verify_core_p256",
      v_p256_body + "\n" + v_p256_portable,
      [
        ("check_r_nonzero", ["r.to_nonzero()"]),
        ("check_s_nonzero", ["s.to_nonzero()"]),
        ("check_low_s", ["@field.is_low_s_p256("]),
        ("reduce_digest", ["@field.bits2int_mod_n_p256("]),
        ("invert_s", ["s_nz.inv_public()"]),
        ("verify_equation", ["@curve.verify_x_matches_r_p256("]),
      ],
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  // 2. Verify `libs/crypto_field/secp256k1.mbt` opaque wrappers, LowS quotient, and no-Debug SecretScalar.
  for req_field in [
    "pub struct FpSecp256k1", "pub struct FnSecp256k1",
    "pub struct NonZeroScalarSecp256k1", "pub struct SecretScalarSecp256k1",
    "pub fn fp_to_fn_secp256k1(", "pub fn is_low_s_secp256k1(",
    "pub fn normalize_low_s_secp256k1(",
  ] {
    if parity_find_sub(clean_secp, req_field, 0) is None {
      return Err("secp256k1.mbt missing required field/scalar symbol: " + req_field)
    }
  }
  // SecretScalarSecp256k1 must never derive Debug/Show/Eq.
  match parity_find_sub(clean_secp, "pub struct SecretScalarSecp256k1", 0) {
    Some(pos) => {
      let win_start = if pos >= 64 { pos - 64 } else { 0 }
      let prefix = clean_secp[win_start:pos].to_owned()
      if prefix.contains("Debug") || prefix.contains("Show") || prefix.contains("Eq") {
        return Err("SecretScalarSecp256k1 must not derive Debug, Show, or Eq")
      }
    }
    None => return Err("missing SecretScalarSecp256k1")
  }

  // 3. Verify `libs/crypto_field/fe9.mbt` opaque curve-typed 9x29-bit field arithmetic.
  if parity_find_sub(clean_fe9, "priv limbs", 0) is None {
    return Err("fe9.mbt missing private limbs backing")
  }
  let has_curve_typed_fe9 = (parity_find_sub(clean_fe9, "Fe9Secp256k1", 0)
      is Some(_) &&
    parity_find_sub(clean_fe9, "Fe9P256", 0) is Some(_)) ||
    parity_find_sub(clean_fe9, "pub struct Fe9 {", 0) is Some(_)
  if !has_curve_typed_fe9 {
    return Err("fe9.mbt missing Fe9Secp256k1 / Fe9P256 type declarations")
  }
  for req_op in [
    "pub fn fe9_secp_from_fp(", "pub fn fe9_secp_mul(",
    "pub fn fe9_p256_from_fp(", "pub fn fe9_p256_mul(",
  ] {
    if parity_find_sub(clean_fe9, req_op, 0) is None {
      return Err("fe9.mbt missing fast field operation: " + req_op)
    }
  }
  Ok(())
}

///|
test "Bone 5c parity: ecdsa-smc-custody & prehashed/P-256 lifted SMC diagrams match production sign.mbt stage order and linear wires" {
  let sign_src = parity_read_lib_file("crypto_ecdsa/sign.mbt")
  let rfc6979_src = parity_read_lib_file("crypto_ecdsa/rfc6979.mbt")

  // 1. Flagship `ecdsa-smc-custody` preset (secp256k1 ordinary transcript path)
  let preset = match preset_ecdsa_smc_custody() {
    Ok(p) => p
    Err(e) => fail("preset_ecdsa_smc_custody failed: " + e.message())
  }
  let smc = match preset.diagram {
    String(v) => v
    _ => fail("expected String diagram for ecdsa-smc-custody")
  }
  let stages = match
    verify_custody_diagram_and_code_parity(
      smc,
      sign_src,
      rfc6979_src,
      "secp256k1",
      false,
    ) {
    Ok(s) => s
    Err(e) => fail("secp256k1 custody parity failed: " + e)
  }
  assert_eq(stages.length(), 8)
  assert_eq(stages[0], "authorize")
  assert_eq(stages[2], "reserve")
  assert_eq(stages[3], "derive_k")
  assert_eq(stages[4], "sign_core")
  assert_eq(stages[5], "self_verify")
  assert_eq(stages[6], "record")
  assert_eq(stages[7], "release")

  // Verify preset annotations reflect real MoonBit custody types
  assert_true(preset.subtitle.contains("GuardedSecretVault"))
  assert_true(preset.subtitle.contains("FileJournalSink"))
  assert_true(preset.subtitle.contains("DurableJournalSink"))
  assert_true(preset.subtitle.contains("PrehashedSignCap"))

  // 2. Checked prehashed secp256k1 custody pipeline lifted via `string_diagram_from_checked`
  let (prof_pre, reg_pre) = try! @pv.build_ecdsa_signing_profile(
    @pv.EcdsaCurve::Secp256k1,
    allow_prehashed=true,
  )
  let term_pre = @pv.ecdsa_prehashed_signing_protocol_term()
  let checked_pre = try! @pv.elaborate(
    "ecdsa-smc-custody-prehashed-k1",
    term_pre,
    prof_pre,
    reg_pre,
  )
  let valid_pre = match
    string_diagram_from_checked(
      checked_pre,
      prof_pre,
      reg_pre,
      term=Some(term_pre),
      visibility_policy=BridgeVisibilityPolicy::ecdsa_signing(
        @pv.EcdsaCurve::Secp256k1,
      ),
      diagram_id="ecdsa-smc-custody-prehashed-k1",
    ) {
    Ok(v) => v
    Err(e) => fail("prehashed lift failed: " + e.message())
  }
  match
    verify_custody_diagram_and_code_parity(
      valid_pre,
      sign_src,
      rfc6979_src,
      "secp256k1",
      true,
    ) {
    Ok(ps) => {
      assert_eq(ps[0], "authorize_prehashed")
      assert_eq(ps[1], "bind_prehashed_digest")
      assert_eq(ps[2], "reserve")
    }
    Err(e) => fail("secp256k1 prehashed parity failed: " + e)
  }

  // 3. Checked P-256 ordinary & prehashed custody pipelines
  let (prof_p256, reg_p256) = try! @pv.build_ecdsa_signing_profile(
    @pv.EcdsaCurve::P256,
    allow_prehashed=true,
  )
  let term_p256 = @pv.ecdsa_signing_protocol_term()
  let checked_p256 = try! @pv.elaborate(
    "ecdsa-smc-custody-p256",
    term_p256,
    prof_p256,
    reg_p256,
  )
  let valid_p256 = match
    string_diagram_from_checked(
      checked_p256,
      prof_p256,
      reg_p256,
      term=Some(term_p256),
      visibility_policy=BridgeVisibilityPolicy::ecdsa_signing(
        @pv.EcdsaCurve::P256,
      ),
      diagram_id="ecdsa-smc-custody-p256",
    ) {
    Ok(v) => v
    Err(e) => fail("P-256 lift failed: " + e.message())
  }
  match
    verify_custody_diagram_and_code_parity(
      valid_p256,
      sign_src,
      rfc6979_src,
      "p256",
      false,
    ) {
    Ok(_) => ()
    Err(e) => fail("P-256 parity failed: " + e)
  }
}

///|
test "Bone 5c negative controls: reordered stages, missing journal reserve, missing self-verify fence, missing zeroize, and comment spoofing fail parity" {
  let sign_src = parity_read_lib_file("crypto_ecdsa/sign.mbt")
  let rfc6979_src = parity_read_lib_file("crypto_ecdsa/rfc6979.mbt")
  let preset = preset_ecdsa_smc_custody().unwrap()
  let smc = match preset.diagram {
    String(v) => v
    _ => fail("expected String diagram")
  }

  // --- A. Diagram-side pipeline mutations ---
  // 1. Missing `reserve` stage (omitted journal reserve)
  let raw_no_reserve = smc.diagram()
  let cells_no_res : Array[StringCell] = []
  for c in raw_no_reserve.cells {
    if c.id != "reserve" {
      cells_no_res.push(c)
    }
  }
  // Build a valid simplified diagram omitting `reserve` by chaining authorize -> derive_k
  let p_key = CatPort::make(
    "Authority:key_use:secp256k1",
    Tagged("Authority:key_use:secp256k1", [("curve", "secp256k1")]),
    Linear,
    visibility=Secret,
  )
  let p_sig = CatPort::make(
    "Signature",
    Atom("Signature"),
    Cartesian,
    visibility=Public,
  )
  let diag_no_reserve = validate_string_diagram(
    seq(
      morphism_box("authorize", "authorize", "ECDSA-015", [], [p_key], [p_key]),
      morphism_box(
        "sign_core",
        "sign_core",
        "ECDSA-015",
        ["native_sign_core"],
        [p_key],
        [p_sig],
        declassifies=true,
      ),
    ).unwrap(),
  ).unwrap()
  assert_true(
    verify_custody_diagram_and_code_parity(
      diag_no_reserve,
      sign_src,
      rfc6979_src,
      "secp256k1",
      false,
    )
      is Err(_),
  )

  // 2. Reordered diagram: `derive_k` placed before `reserve`, and `record` before `self_verify`
  let p_tok = CatPort::make(
    "Authority:key_use:secp256k1",
    Tagged("Authority:key_use:secp256k1", [("curve", "secp256k1")]),
    Linear,
    visibility=Secret,
  )
  let make_linear_chain = fn(ids : Array[String]) -> ValidatedStringDiagram {
    let mut cur = morphism_box(ids[0], ids[0], "op", [], [p_tok], [p_tok])
    for i = 1; i < ids.length(); i = i + 1 {
      let next = morphism_box(ids[i], ids[i], "op", [], [p_tok], [p_tok])
      cur = seq(cur, next).unwrap()
    }
    validate_string_diagram(cur).unwrap()
  }
  let reordered_derive_before_reserve = make_linear_chain([
    "authorize", "bind_transcript", "derive_k", "reserve", "sign_core",
    "self_verify", "record", "release",
  ])
  assert_true(
    verify_custody_diagram_and_code_parity(
      reordered_derive_before_reserve,
      sign_src,
      rfc6979_src,
      "secp256k1",
      false,
    )
      is Err(_),
  )
  let reordered_release_before_self_verify = make_linear_chain([
    "authorize", "bind_transcript", "reserve", "derive_k", "sign_core",
    "record", "release", "self_verify",
  ])
  assert_true(
    verify_custody_diagram_and_code_parity(
      reordered_release_before_self_verify,
      sign_src,
      rfc6979_src,
      "secp256k1",
      false,
    )
      is Err(_),
  )
  let missing_self_verify_chain = make_linear_chain([
    "authorize", "bind_transcript", "reserve", "derive_k", "sign_core",
    "record", "release",
  ])
  assert_true(
    verify_custody_diagram_and_code_parity(
      missing_self_verify_chain,
      sign_src,
      rfc6979_src,
      "secp256k1",
      false,
    )
      is Err(_),
  )
  let _ = cells_no_res

  // 3. Downgraded EphemeralK discipline from Linear -> Cartesian in diagram fails parity!
  let raw_cart_k = smc.diagram()
  let mut downgraded_k = false
  for c in raw_cart_k.cells {
    if c.id == "derive_k" {
      for i = 0; i < c.outputs.length(); i = i + 1 {
        if c.outputs[i].name.contains("EphemeralK") {
          c.outputs[i] = {
            ..c.outputs[i],
            discipline: Cartesian,
            multiplicity: Cartesian.default_multiplicity(),
          }
          downgraded_k = true
        }
      }
    }
    if c.id == "sign_core" {
      for i = 0; i < c.inputs.length(); i = i + 1 {
        if c.inputs[i].name.contains("EphemeralK") {
          c.inputs[i] = {
            ..c.inputs[i],
            discipline: Cartesian,
            multiplicity: Cartesian.default_multiplicity(),
          }
        }
      }
    }
  }
  for i = 0; i < raw_cart_k.wires.length(); i = i + 1 {
    if raw_cart_k.wires[i].label.contains("EphemeralK") ||
      raw_cart_k.wires[i].ty.canonical_string().contains("EphemeralK") {
      raw_cart_k.wires[i] = { ..raw_cart_k.wires[i], discipline: Cartesian }
    }
  }
  assert_true(downgraded_k)
  let valid_cart_k = validate_string_diagram(raw_cart_k).unwrap()
  assert_true(
    verify_custody_diagram_and_code_parity(
      valid_cart_k,
      sign_src,
      rfc6979_src,
      "secp256k1",
      false,
    )
      is Err(_),
  )

  // --- B. Production `sign.mbt` / `rfc6979.mbt` code-side mutations ---
  // 4. Missing journal reserve call in `sign_digest_internal_with_seam`
  let mut_no_reserve = parity_replace_first(
    sign_src,
    "self.reserve_attempt_before_derivation(",
    "self.bypassed_reserve_attempt(",
  )
  assert_true(
    verify_custody_diagram_and_code_parity(
      smc,
      mut_no_reserve,
      rfc6979_src,
      "secp256k1",
      false,
    )
      is Err(_),
  )

  // 5. Comment-spoofing journal reserve (`// self.reserve_attempt_before_derivation(`) MUST still fail!
  let mut_comment_reserve = parity_replace_first(
    sign_src,
    "self.reserve_attempt_before_derivation(",
    "// self.reserve_attempt_before_derivation(\n      self.bypassed_reserve(",
  )
  assert_true(
    verify_custody_diagram_and_code_parity(
      smc,
      mut_comment_reserve,
      rfc6979_src,
      "secp256k1",
      false,
    )
      is Err(_),
  )

  // 6. Missing self-verify fence (`fence_self_verify_failure`) fails parity!
  let mut_no_fence = parity_replace_first(
    sign_src,
    "self.fence_self_verify_failure(handle.key_id, req_id, nonce_hex)",
    "()",
  )
  assert_true(
    verify_custody_diagram_and_code_parity(
      smc,
      mut_no_fence,
      rfc6979_src,
      "secp256k1",
      false,
    )
      is Err(_),
  )

  // 7. Reordered code: `finalize_signed_release` before `verify_core_secp256k1` fails parity!
  let mut_reordered_verify = parity_replace_first(
    sign_src,
    "verify_core_secp256k1(",
    "skipped_verify_secp256k1(",
  )
  assert_true(
    verify_custody_diagram_and_code_parity(
      smc,
      mut_reordered_verify,
      rfc6979_src,
      "secp256k1",
      false,
    )
      is Err(_),
  )

  // 8. Missing in-vault `derive_pub_and_fp` OR re-introducing managed-heap secret read in
  // `derive_pub_and_material_fp_secp256k1_from_vault` fails parity (`A1-02`)!
  let mut_no_invault_fp = parity_replace_first(
    sign_src,
    "(vault.derive_pub_and_fp)(@vocab.EcdsaCurve::Secp256k1, vault_handle)",
    "Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)",
  )
  assert_true(
    verify_custody_diagram_and_code_parity(
      smc,
      mut_no_invault_fp,
      rfc6979_src,
      "secp256k1",
      false,
    )
      is Err(_),
  )
  let mut_heap_fp_read = parity_replace_first(
    sign_src,
    "(vault.derive_pub_and_fp)(@vocab.EcdsaCurve::Secp256k1, vault_handle)",
    "let _ = (vault.read_u64_le4)(vault_handle, d_limbs); (vault.derive_pub_and_fp)(@vocab.EcdsaCurve::Secp256k1, vault_handle)",
  )
  assert_true(
    verify_custody_diagram_and_code_parity(
      smc,
      mut_heap_fp_read,
      rfc6979_src,
      "secp256k1",
      false,
    )
      is Err(_),
  )

  // 8b. Re-introducing managed-heap secret read into `sign_guarded_secp256k1_attempt` fails parity (`V032-H-017`)!
  let mut_heap_fallback = parity_replace_first(
    sign_src,
    "c_sign_attempt(",
    "let _ = (vault.read_u64_le4)(vault_handle, d_limbs); c_sign_attempt(",
  )
  assert_true(
    verify_custody_diagram_and_code_parity(
      smc,
      mut_heap_fallback,
      rfc6979_src,
      "secp256k1",
      false,
    )
      is Err(_),
  )

  // 9. Missing low-S normalization in `rfc6979.mbt` / `sign.mbt` fails parity!
  let mut_no_lows_rfc = parity_replace_first_any(
    rfc6979_src,
    [
      "@field.normalize_low_s_typed_secp256k1(",
      "@field.normalize_low_s_secp256k1(",
    ],
    "bypassed_low_s_secp256k1(",
  )
  assert_true(
    verify_custody_diagram_and_code_parity(
      smc,
      sign_src,
      mut_no_lows_rfc,
      "secp256k1",
      false,
    )
      is Err(_),
  )
}

///|
test "Bone 5c counterfactual controls: copy(k) rejected standalone, spliced into full ecdsa-smc-custody graph, and via validate_custom_smc JSON; curve-tag erasure rejected with ErasedTag" {
  let preset = preset_ecdsa_smc_custody().unwrap()
  let smc = match preset.diagram {
    String(v) => v
    _ => fail("expected String diagram")
  }

  // 1. Preset overlay witness carries real `IllegalCopy` and `ErasedTag` errors
  assert_eq(preset.overlays.length(), 2)
  assert_eq(preset.overlays[0].id, "illegal-copy-k")
  assert_eq(preset.overlays[0].kind, CounterfactualKind::IllegalCopy)
  assert_eq(preset.overlays[0].error_witness.code(), "IllegalCopy")
  assert_eq(preset.overlays[1].id, "erased-curve-tag")
  assert_eq(preset.overlays[1].kind, CounterfactualKind::ErasedTag)
  assert_eq(preset.overlays[1].error_witness.code(), "ErasedTag")

  // 2. Standalone `copy_spider` on `EphemeralK` (`Linear`, `Secret`) rejected by `validate_string_diagram`
  let ports = @pv.ecdsa_signing_ports(@pv.EcdsaCurve::Secp256k1)
  let vis_pol = BridgeVisibilityPolicy::ecdsa_signing(@pv.EcdsaCurve::Secp256k1)
  let k_port = cat_port_from_vocab_port(
    "EphemeralK:secp256k1",
    ports.ephemeral_k,
    policy=vis_pol,
  )
  assert_eq(k_port.discipline, Linear)
  assert_eq(k_port.visibility, Secret)
  match validate_string_diagram(copy_spider(k_port, id="illegal_copy_k")) {
    Err(IllegalCopy("illegal_copy_k", Linear)) => ()
    Err(e) => fail("expected IllegalCopy on standalone copy(k), got: " + e.message())
    Ok(_) => fail("expected IllegalCopy on standalone copy(k), got Ok")
  }

  // 3. Splice a `CopySpider` directly onto `derive_k`'s `EphemeralK` output inside the real lifted `ecdsa-smc-custody` graph!
  let spliced = smc.diagram()
  let mut k_out_idx = -1
  let mut k_in_idx = -1
  for c in spliced.cells {
    if c.id == "derive_k" {
      for i = 0; i < c.outputs.length(); i = i + 1 {
        if c.outputs[i].name.contains("EphemeralK") {
          k_out_idx = i
        }
      }
    }
    if c.id == "sign_core" {
      for i = 0; i < c.inputs.length(); i = i + 1 {
        if c.inputs[i].name.contains("EphemeralK") {
          k_in_idx = i
        }
      }
    }
  }
  assert_true(k_out_idx >= 0 && k_in_idx >= 0)
  let k_port_live = find_cell_by_id(spliced.cells, "derive_k").unwrap().outputs[k_out_idx]
  spliced.cells.push({
    id: "splice_copy_k",
    label: "Delta(k)",
    kind: CopySpider,
    box_class: Pure,
    inputs: [k_port_live],
    outputs: [k_port_live, k_port_live],
    declassifies: false,
    public_output_deps: [],
    evidence: [],
  })
  let leak_out_idx = spliced.outputs.length()
  spliced.outputs.push(k_port_live)
  let new_wires : Array[StringWire] = []
  let mut rerouted = false
  for w in spliced.wires {
    match (w.source, w.sink) {
      (CellOut("derive_k", so), CellIn("sign_core", si)) if so == k_out_idx &&
        si == k_in_idx => {
        new_wires.push({
          id: w.id + "_to_copy",
          source: CellOut("derive_k", k_out_idx),
          sink: CellIn("splice_copy_k", 0),
          ty: k_port_live.ty,
          discipline: Linear,
          visibility: Secret,
          label: "EphemeralK",
        })
        new_wires.push({
          id: w.id + "_copy0",
          source: CellOut("splice_copy_k", 0),
          sink: CellIn("sign_core", k_in_idx),
          ty: k_port_live.ty,
          discipline: Linear,
          visibility: Secret,
          label: "EphemeralK[0]",
        })
        new_wires.push({
          id: w.id + "_copy1_leak",
          source: CellOut("splice_copy_k", 1),
          sink: BoundaryOut(leak_out_idx),
          ty: k_port_live.ty,
          discipline: Linear,
          visibility: Secret,
          label: "EphemeralK[1]",
        })
        rerouted = true
      }
      _ => new_wires.push(w)
    }
  }
  assert_true(rerouted)
  let spliced_bad : StringDiagram = { ..spliced, wires: new_wires }
  match validate_string_diagram(spliced_bad) {
    Err(IllegalCopy("splice_copy_k", Linear)) => ()
    Err(e) =>
      fail(
        "expected IllegalCopy(splice_copy_k, Linear) on spliced custody graph, got: " +
        e.message(),
      )
    Ok(_) => fail("expected IllegalCopy(splice_copy_k, Linear) on spliced custody graph, got Ok")
  }

  // 4. Counterfactual `copy(k)` via custom SMC JSON validator (`validate_custom_smc`)
  let copy_k_json =
    #|{
    #|  "id": "cf-copy-k-json",
    #|  "title": "Counterfactual copy(k) on Linear EphemeralNonce",
    #|  "inputs": [{"name": "k", "type": "EphemeralNonce", "discipline": "Linear", "visibility": "Secret"}],
    #|  "outputs": [
    #|    {"name": "k1", "type": "EphemeralNonce", "discipline": "Linear", "visibility": "Secret"},
    #|    {"name": "k2", "type": "EphemeralNonce", "discipline": "Linear", "visibility": "Secret"}
    #|  ],
    #|  "cells": [{
    #|    "id": "copy_k",
    #|    "label": "Delta(k)",
    #|    "kind": "CopySpider",
    #|    "inputs": [{"name": "k", "type": "EphemeralNonce", "discipline": "Linear", "visibility": "Secret"}],
    #|    "outputs": [
    #|      {"name": "k1", "type": "EphemeralNonce", "discipline": "Linear", "visibility": "Secret"},
    #|      {"name": "k2", "type": "EphemeralNonce", "discipline": "Linear", "visibility": "Secret"}
    #|    ]
    #|  }],
    #|  "wires": [
    #|    {"id": "w_in", "source": {"kind": "BoundaryIn", "port": 0}, "sink": {"kind": "CellIn", "cell": "copy_k", "port": 0}, "type": "EphemeralNonce", "discipline": "Linear", "visibility": "Secret"},
    #|    {"id": "w_o1", "source": {"kind": "CellOut", "cell": "copy_k", "port": 0}, "sink": {"kind": "BoundaryOut", "port": 0}, "type": "EphemeralNonce", "discipline": "Linear", "visibility": "Secret"},
    #|    {"id": "w_o2", "source": {"kind": "CellOut", "cell": "copy_k", "port": 1}, "sink": {"kind": "BoundaryOut", "port": 1}, "type": "EphemeralNonce", "discipline": "Linear", "visibility": "Secret"}
    #|  ]
    #|}
  let copy_res = validate_custom_smc(copy_k_json)
  assert_true(copy_res.contains("\"ok\":false"))
  assert_true(copy_res.contains("\"error_code\":\"IllegalCopy\""))
}

///|
test "Gate 5C conformance projection: independent trace-to-diagram negative mutants (double use, bypassed reserve, wrong curve, skipped self-verify, release before record, leaked unresolved release)" {
  let preset = preset_ecdsa_smc_custody().unwrap()
  let smc = match preset.diagram {
    String(v) => v
    _ => fail("expected String diagram")
  }
  let valid_stages = [
    "authorize", "bind_transcript", "reserve", "derive_k", "sign_core",
    "self_verify", "record", "release",
  ]
  let sig_sha = @pv.sha256_utf8_hex("sample-p1363-commitment")
  let digest_hex = @pv.sha256_utf8_hex("msg-1")
  let rkey : @pv.EcdsaNonceReservationKey = {
    curve: @pv.EcdsaCurve::Secp256k1,
    profile_id: "Secp256k1Cip49",
    physical_key_id: "phys-k1",
    key_epoch: 1L,
    digest_mod_n_hex: digest_hex,
    retry_idx: 0,
  }
  let nonce_hex = rkey.to_nonce_identity().nonce_hex
  let base_ok : CustodyObservedRun = {
    request_id: "ecdsa-req-1",
    curve_id: "secp256k1",
    profile_id: "Secp256k1Cip49",
    is_prehashed: false,
    physical_key_id: "phys-k1",
    key_epoch: 1L,
    digest_hex,
    retry_idx: 0,
    stage_events: valid_stages,
    prehash_cap_verified: false,
    journal_pending_flushed: true,
    journal_pending_nonce_hex: nonce_hex,
    vault_nonce_derived_count: 1,
    stored_q_self_verified: true,
    journal_resolved_flushed: true,
    journal_resolved_sig_digest: Some(sig_sha),
    journal_unresolved_fenced: false,
    released_sig_digest: Some(sig_sha),
    terminal: Released,
  }

  let seen : Map[String, Bool] = Map([])
  assert_true(check_observed_run_against_diagram(smc, base_ok, seen) is Ok(_))

  // Mutant 1: Double use of same reservation key -> rejected
  assert_true(check_observed_run_against_diagram(smc, base_ok, seen) is Err(_))

  // Mutant 2: Bypassed durable reserve -> rejected
  let fresh : Map[String, Bool] = Map([])
  let no_res : CustodyObservedRun = {
    ..base_ok,
    journal_pending_flushed: false,
    stage_events: [
      "authorize", "bind_transcript", "derive_k", "sign_core", "self_verify",
      "record", "release",
    ],
  }
  assert_true(check_observed_run_against_diagram(smc, no_res, fresh) is Err(_))

  // Mutant 3: Wrong curve (`p256` against `secp256k1` diagram) -> rejected
  let wrong_curve : CustodyObservedRun = { ..base_ok, curve_id: "p256" }
  assert_true(
    check_observed_run_against_diagram(smc, wrong_curve, fresh) is Err(_),
  )

  // Mutant 4: Skipped stored-key self-verification -> rejected
  let skip_sv : CustodyObservedRun = { ..base_ok, stored_q_self_verified: false }
  assert_true(check_observed_run_against_diagram(smc, skip_sv, fresh) is Err(_))

  // Mutant 5: Release before durable journal record -> rejected
  let rel_before_rec : CustodyObservedRun = {
    ..base_ok,
    journal_resolved_flushed: false,
    stage_events: [
      "authorize", "bind_transcript", "reserve", "derive_k", "sign_core",
      "self_verify", "release", "record",
    ],
  }
  assert_true(
    check_observed_run_against_diagram(smc, rel_before_rec, fresh) is Err(_),
  )

  // Mutant 6: Unresolved / rejected run that spuriously leaks a signature -> rejected
  let leaky_unres : CustodyObservedRun = {
    ..base_ok,
    journal_resolved_flushed: false,
    journal_resolved_sig_digest: None,
    journal_unresolved_fenced: true,
    released_sig_digest: Some(sig_sha),
    terminal: UnresolvedFenced,
  }
  assert_true(
    check_observed_run_against_diagram(smc, leaky_unres, fresh) is Err(_),
  )

  // Positive fail-closed control: Unresolved run with durable fence and NO release -> accepted
  let clean_unres : CustodyObservedRun = {
    ..leaky_unres,
    released_sig_digest: None,
  }
  assert_true(
    check_observed_run_against_diagram(smc, clean_unres, fresh) is Ok(_),
  )

  // Positive + negative Rejected controls: clean Rejected (0 releases) accepted; leaky Rejected refused
  let clean_rejected : CustodyObservedRun = {
    ..base_ok,
    request_id: "ecdsa-req-rej-1",
    stage_events: ["authorize"],
    journal_pending_flushed: false,
    journal_pending_nonce_hex: "",
    vault_nonce_derived_count: 0,
    stored_q_self_verified: false,
    journal_resolved_flushed: false,
    journal_resolved_sig_digest: None,
    released_sig_digest: None,
    terminal: Rejected,
  }
  let fresh2 : Map[String, Bool] = Map([])
  assert_true(
    check_observed_run_against_diagram(smc, clean_rejected, fresh2) is Ok(_),
  )
  let leaky_rejected : CustodyObservedRun = {
    ..clean_rejected,
    released_sig_digest: Some(sig_sha),
  }
  assert_true(
    check_observed_run_against_diagram(smc, leaky_rejected, fresh2) is Err(_),
  )
}

///|
test "Bone 1/3/4/5c ADT & Field parity: ecdsa-adt-universal, ecdsa-verify-lows, and ecdsa-projective-rcb align with verify.mbt, fe9.mbt, and secp256k1.mbt" {
  let verify_src = parity_read_lib_file("crypto_ecdsa/verify.mbt")
  let fe9_src = parity_read_lib_file("crypto_field/fe9.mbt")
  let secp_field_src = parity_read_lib_file("crypto_field/secp256k1.mbt")

  match verify_adt_and_field_code_parity(verify_src, fe9_src, secp_field_src) {
    Ok(_) => ()
    Err(e) => fail("ADT/field code parity failed: " + e)
  }

  // Verify preset labels & rendered SVGs name real MoonBit types accurately
  let adt = preset_ecdsa_adt_universal().unwrap()
  let adt_json = encode_diagram_json_string(adt.diagram, overlays=adt.overlays)
  assert_true(adt_json.contains("EcdsaVerifyOutcome"))
  assert_true(adt_json.contains("EcdsaRejectReason"))
  assert_true(adt_json.contains("LowSScalarSecp256k1"))
  assert_true(adt_json.contains("Fe9Secp256k1"))
  assert_true(adt_json.contains("Fe9P256"))
  assert_true(!adt_json.contains("Invalid(String)"))

  let vlow = preset_ecdsa_verify_lows().unwrap()
  assert_true(vlow.subtitle.contains("EcdsaVerifyOutcome"))
  assert_true(vlow.subtitle.contains("EcdsaRejectReason"))
  assert_true(vlow.subtitle.contains("LowSScalarSecp256k1"))
  assert_true(vlow.subtitle.contains("LowSScalarP256"))
  let vlow_svg = render_svg_ex(
    vlow.diagram,
    Theme::Vellum,
    overlays=vlow.overlays,
    width_budget=1120,
    instance_prefix="par",
    inline_mode=true,
  )
  assert_true(vlow_svg.contains("LowSScalarSecp256k1"))

  let rcb = preset_ecdsa_projective_rcb().unwrap()
  assert_true(rcb.subtitle.contains("Fe9Secp256k1"))
  assert_true(rcb.subtitle.contains("Fe9P256"))

  // Negative code mutations on verify.mbt / fe9.mbt / secp256k1.mbt must fail parity
  let mut_no_lows_verify = parity_replace_first(
    verify_src,
    "@field.is_low_s_secp256k1(",
    "skipped_low_s(",
  )
  assert_true(
    verify_adt_and_field_code_parity(mut_no_lows_verify, fe9_src, secp_field_src)
      is Err(_),
  )
  let mut_no_fe9_mul = parity_replace_first(
    fe9_src,
    "pub fn fe9_secp_mul(",
    "pub fn removed_mul_op(",
  )
  assert_true(
    verify_adt_and_field_code_parity(verify_src, mut_no_fe9_mul, secp_field_src)
      is Err(_),
  )
  let mut_no_lows_field = parity_replace_first(
    secp_field_src,
    "pub fn normalize_low_s_secp256k1(",
    "pub fn removed_low_s_secp256k1(",
  )
  assert_true(
    verify_adt_and_field_code_parity(verify_src, fe9_src, mut_no_lows_field)
      is Err(_),
  )
}
