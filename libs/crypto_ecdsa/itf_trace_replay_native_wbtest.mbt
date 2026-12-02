///|
/// Native-only `B3` live signer-to-diagram replay (`SignStep` trace sink ->
/// `@vocab.replay_ecdsa_sign_steps` / `@vocab.ecdsa_signing_trace_model`) AND
/// live Quint ITF trace replay (`spec/traces/ecdsa_custody_trace_{happy,crash_retry,revoke_rollback}.itf.json`)
/// driving a real `EcdsaCustodySigner` backed by `GuardedSecretVault::open_native_strict()`
/// and a real POSIX `FileJournalSink`.

///|
fn itf_seed_32(tag : Byte) -> Bytes {
  let out = FixedArray::make(32, tag)
  for i = 0; i < 32; i = i + 1 {
    out[i] = ((tag.to_int() + i * 17 + 5) & 0xFF).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn itf_material_bytes(mat : String) -> Bytes {
  match mat {
    "d1" =>
      must_hex(
        "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
      )
    "d2" =>
      must_hex(
        "5c4ad69f301b28e5d7c9a21f6034b578a9d2e3f405162738495a6b7c8d9e0f11",
      )
    _ => abort("unexpected Quint material id: " + mat)
  }
}

///|
fn itf_transcript_for(dig_id : String) -> @codec.Transcript {
  let t = @codec.Transcript::new({
    protocol_id: "selune.itf.replay.transcript.v1",
    version: 1,
    suite: @crypto_types.CryptoSuite::Sha256,
    role: "custody-signer",
    message_type: "selune.itf.replay.msg",
  })
  t.append_bytes("digest_id", ascii_bytes(dig_id))
  t
}

///|
fn itf_prehash_digest_for(dig_id : String) -> @crypto_types.Digest32 {
  @codec.sha256_digest(ascii_bytes("selune.itf.replay.prehash.v1:" + dig_id))
}

///|
fn itf_transcript_digest_for(dig_id : String) -> @crypto_types.Digest32 {
  try {
    itf_transcript_for(dig_id).digest()
  } catch {
    _ => abort("unexpected transcript digest failure")
  }
}

///|
fn itf_map_curve(c : String) -> @vocab.EcdsaCurve {
  match c {
    "secp256k1" => @vocab.EcdsaCurve::Secp256k1
    "p256" => @vocab.EcdsaCurve::P256
    _ => abort("unexpected Quint curve id: " + c)
  }
}

///|
fn itf_map_profile(curve : @vocab.EcdsaCurve, prof : String) -> String {
  match (curve, prof) {
    (@vocab.EcdsaCurve::Secp256k1, "cip49") => "Secp256k1Cip49"
    (@vocab.EcdsaCurve::Secp256k1, "strict_der") => "Secp256k1BitcoinDer"
    (@vocab.EcdsaCurve::P256, "cip49") => "P256FipsCustody"
    (@vocab.EcdsaCurve::P256, "strict_der") => "P256Der"
    _ => abort("unexpected Quint (curve, profile): " + prof)
  }
}

///|
fn itf_stored_pk_hex(pk : EcdsaStoredPublicKey) -> String {
  match pk {
    Secp256k1(q) => @codec.bytes_to_hex(q.to_sec1_compressed())
    P256(q) => @codec.bytes_to_hex(q.to_sec1_compressed())
  }
}

///|
fn itf_read_trace_text(filename : String) -> String {
  let p1 = "../../spec/traces/" + filename
  try {
    @fs.read_file_to_string(p1)
  } catch {
    _ => {
      let p2 = "spec/traces/" + filename
      try {
        @fs.read_file_to_string(p2)
      } catch {
        _ => abort("failed to read Quint ITF trace file: " + filename)
      }
    }
  }
}

///|
fn json_obj(j : Json) -> Map[String, Json] {
  match j {
    Object(m) => m
    _ => abort("expected JSON object in ITF trace")
  }
}

///|
fn json_arr(j : Json) -> Array[Json] {
  match j {
    Array(a) => a
    _ => abort("expected JSON array in ITF trace")
  }
}

///|
fn json_str(j : Json) -> String {
  match j {
    String(s) => s
    _ => abort("expected JSON string in ITF trace")
  }
}

///|
fn json_bool(j : Json) -> Bool {
  match j {
    True => true
    False => false
    _ => abort("expected JSON bool in ITF trace")
  }
}

///|
fn parse_int64_dec(s : String) -> Int64 {
  let mut neg = false
  let mut idx = 0
  if s.length() > 0 && s[0].to_int() == 45 {
    neg = true
    idx = 1
  }
  let mut acc = 0L
  for i = idx; i < s.length(); i = i + 1 {
    let d = s[i].to_int() - 48
    if d < 0 || d > 9 {
      abort("invalid decimal integer in ITF trace: " + s)
    }
    acc = acc * 10L + d.to_int64()
  }
  if neg {
    -acc
  } else {
    acc
  }
}

///|
fn json_bigint(j : Json) -> Int64 {
  match j {
    Object(m) =>
      match m.get("#bigint") {
        Some(String(s)) => parse_int64_dec(s)
        _ => abort("expected #bigint string in ITF trace")
      }
    Number(n, ..) => n.to_int64()
    _ => abort("expected #bigint or number in ITF trace")
  }
}

///|
fn json_pick_str(picks : Map[String, Json], key : String) -> String? {
  match picks.get(key) {
    Some(Object(opt)) =>
      match opt.get("tag") {
        Some(String("Some")) =>
          match opt.get("value") {
            Some(String(v)) => Some(v)
            _ => None
          }
        _ => None
      }
    _ => None
  }
}

///|
fn json_pick_bool(picks : Map[String, Json], key : String) -> Bool? {
  match picks.get(key) {
    Some(Object(opt)) =>
      match opt.get("tag") {
        Some(String("Some")) =>
          match opt.get("value") {
            Some(True) => Some(true)
            Some(False) => Some(false)
            _ => None
          }
        _ => None
      }
    _ => None
  }
}

///|
priv struct ItfPendingPipeline {
  curve : @vocab.EcdsaCurve
  handle_slot : String
  mat : String
  profile_id : String
  mode : String
  dig_id : String
  reserved : Bool
}

///|
priv struct ItfReleasedRecord {
  profile_id : String
  digest : @crypto_types.Digest32
  pub_key : EcdsaStoredPublicKey
  sig_bytes : Bytes
  rkey : String
}

///|
priv struct ItfMaterialInfo {
  curve : @vocab.EcdsaCurve
  phys_id : String
  primary_key_id : String
  mut epoch : Int64
  mut allow_prehashed : Bool
  mut revoked : Bool
  mut loaded : Bool
  mut primary_handle : EcdsaKeyHandle?
}

///|
priv struct ItfLoadedEntry {
  slot : String
  mat : String
  curve : @vocab.EcdsaCurve
  allow_prehashed : Bool
}

///|
fn parse_itf_loaded_keys(state : Map[String, Json]) -> Array[ItfLoadedEntry] {
  let out : Array[ItfLoadedEntry] = []
  let lk_obj = json_obj(
    state.get("ecdsa_custody::ecdsa_custody_core::loadedKeys").unwrap(),
  )
  let entries = json_arr(lk_obj.get("#map").unwrap())
  for entry in entries {
    let pair = json_arr(entry)
    let slot = json_str(pair[0])
    let rec = json_obj(pair[1])
    let mat = json_str(rec.get("mat").unwrap())
    let curve = itf_map_curve(json_str(rec.get("curve").unwrap()))
    let policy = json_obj(rec.get("policy").unwrap())
    let allow_pre = json_bool(policy.get("allowPrehashed").unwrap())
    out.push({ slot, mat, curve, allow_prehashed: allow_pre })
  }
  out
}

///|
fn itf_import_or_alias_slot(
  signer : EcdsaCustodySigner,
  materials : Map[String, ItfMaterialInfo],
  slot_to_handle : Map[String, EcdsaKeyHandle],
  slot_to_mat : Map[String, String],
  slot : String,
  mat : String,
  curve : @vocab.EcdsaCurve,
  epoch : Int64,
  allow_pre : Bool,
) -> Unit {
  let policy = if allow_pre {
    EcdsaKeyImportPolicy::with_prehashed()
  } else {
    EcdsaKeyImportPolicy::standard()
  }
  match materials.get(mat) {
    None => {
      let phys_id = "itf-phys-" + mat
      let key_id = "itf-" + slot + "-" + mat
      let h = match curve {
        @vocab.EcdsaCurve::Secp256k1 =>
          signer.import_secp256k1_key_with_policy(
            key_id,
            phys_id,
            epoch,
            itf_material_bytes(mat),
            policy,
          ).unwrap()
        @vocab.EcdsaCurve::P256 =>
          signer.import_p256_key_with_policy(
            key_id,
            phys_id,
            epoch,
            itf_material_bytes(mat),
            policy,
          ).unwrap()
      }
      materials.set(mat, {
        curve,
        phys_id,
        primary_key_id: key_id,
        epoch,
        allow_prehashed: allow_pre,
        revoked: false,
        loaded: true,
        primary_handle: Some(h),
      })
      slot_to_handle.set(slot, h)
      slot_to_mat.set(slot, mat)
    }
    Some(info) => {
      if info.revoked {
        abort("unexpected import/alias of already-revoked material " + mat)
      }
      if !info.loaded {
        let reload_policy = if info.allow_prehashed && allow_pre {
          EcdsaKeyImportPolicy::with_prehashed()
        } else {
          EcdsaKeyImportPolicy::standard()
        }
        let h = match info.curve {
          @vocab.EcdsaCurve::Secp256k1 =>
            signer.reload_recovered_secp256k1_key(
              info.primary_key_id,
              info.phys_id,
              info.epoch,
              itf_material_bytes(mat),
              policy=reload_policy,
            ).unwrap()
          @vocab.EcdsaCurve::P256 =>
            signer.reload_recovered_p256_key(
              info.primary_key_id,
              info.phys_id,
              info.epoch,
              itf_material_bytes(mat),
              policy=reload_policy,
            ).unwrap()
        }
        info.loaded = true
        info.primary_handle = Some(h)
      }
      if epoch > info.epoch {
        let h = match info.curve {
          @vocab.EcdsaCurve::Secp256k1 =>
            signer.import_secp256k1_key_with_policy(
              info.primary_key_id,
              info.phys_id,
              epoch,
              itf_material_bytes(mat),
              policy,
            ).unwrap()
          @vocab.EcdsaCurve::P256 =>
            signer.import_p256_key_with_policy(
              info.primary_key_id,
              info.phys_id,
              epoch,
              itf_material_bytes(mat),
              policy,
            ).unwrap()
        }
        info.epoch = epoch
        info.allow_prehashed = allow_pre
        info.primary_handle = Some(h)
      }
      let base_h = info.primary_handle.unwrap()
      let key_id = "itf-" + slot + "-" + mat
      let slot_h = if key_id == info.primary_key_id {
        base_h
      } else {
        match signer.register_alias(key_id, base_h) {
          Ok(ah) => ah
          Err(_) =>
            // Alias was already registered earlier in this lineage; refresh handle epoch
            { ..base_h, key_id }
        }
      }
      slot_to_handle.set(slot, slot_h)
      slot_to_mat.set(slot, mat)
    }
  }
}

///|
fn itf_assert_global_invariants(
  signer : EcdsaCustodySigner,
  materials : Map[String, ItfMaterialInfo],
  released : Array[ItfReleasedRecord],
  crashed_pending : Array[String],
  prev_hw_seq : UInt64,
  base_vault_active : UInt,
) -> UInt64 {
  if signer.is_fenced() {
    abort("ITF invariant violated: signer unexpectedly fenced")
  }
  let fsink = signer.file_sink.unwrap()
  let cur_hw = fsink.high_water_sequence()
  if cur_hw < prev_hw_seq {
    abort(
      "ITF invariant violated: high_water_sequence regressed from " +
      prev_hw_seq.to_string() +
      " to " +
      cur_hw.to_string(),
    )
  }
  let mut expected_live : UInt = 0U
  for entry in materials {
    let info = entry.1
    if info.revoked && info.loaded {
      abort("ITF invariant violated: revoked material still marked loaded")
    }
    if info.loaded {
      expected_live = expected_live + 1U
    }
  }
  let actual_active = ffi_ecdsa_vault_active_count()
  if actual_active != base_vault_active + expected_live {
    abort(
      "ITF invariant violated: native vault active count=" +
      actual_active.to_string() +
      " expected=" +
      (base_vault_active + expected_live).to_string(),
    )
  }
  for rec in released {
    let ok = match rec.pub_key {
      Secp256k1(q) =>
        verify_profile(
          rec.profile_id,
          q.to_sec1_compressed(),
          rec.digest.to_bytes(),
          rec.sig_bytes,
        ).outcome ==
        ProfileVerifyOutcome::Valid
      P256(q) =>
        verify_profile(
          rec.profile_id,
          q.to_sec1_compressed(),
          rec.digest.to_bytes(),
          rec.sig_bytes,
        ).outcome ==
        ProfileVerifyOutcome::Valid
    }
    if !ok {
      abort("ITF invariant violated: released signature failed verify_profile")
    }
    match signer.reservation_state(rec.rkey) {
      Some(Resolved(_)) => ()
      _ => abort("ITF invariant violated: released signature missing Resolved journal entry")
    }
  }
  for crk in crashed_pending {
    match signer.reservation_state(crk) {
      Some(Unresolved(_)) | Some(Pending) => ()
      _ => abort("ITF invariant violated: crashed pending reservation lost or resolved")
    }
  }
  cur_hw
}

///|
fn replay_quint_itf_trace(
  trace_name : String,
  filename : String,
  expected_min_states : Int,
  seed_tag : Byte,
) -> (Int, Int, Int, Int, Int) {
  let raw = itf_read_trace_text(filename)
  let root = json_obj(try { @json.parse(raw) } catch { _ => abort("ITF JSON parse failed") })
  let states = json_arr(root.get("states").unwrap())
  if states.length() < expected_min_states {
    abort("ITF trace too short for " + trace_name)
  }

  let dir = "/tmp/selune-v030-custody-itf-" + trace_name
  wb_cleanup_dir(dir)
  let seed = itf_seed_32(seed_tag)
  let base_active = ffi_ecdsa_vault_active_count()

  let (init_signer, init_auth) = EcdsaCustodySigner::new_durable_with_prehash_authority(
    dir,
    seed,
    "itf-prehash-auth-" + trace_name,
    vault=GuardedSecretVault::open_native_strict().unwrap(),
  ).unwrap()
  let mut signer = init_signer
  let mut auth = init_auth

  let materials : Map[String, ItfMaterialInfo] = Map([])
  let slot_to_handle : Map[String, EcdsaKeyHandle] = Map([])
  let slot_to_mat : Map[String, String] = Map([])
  let released : Array[ItfReleasedRecord] = []
  let crashed_pending : Array[String] = []

  let mut cur_epoch = 1L
  let mut crashed = false
  let mut prev_hw_seq = 0UL
  let mut pending_pipe : ItfPendingPipeline? = None
  let mut backup_snap : (Bytes, UInt64)? = None

  let mut total_signed = 0
  let mut total_retries_zero = 0
  let mut total_revokes = 0
  let mut total_rollbacks_blocked = 0

  for idx = 0; idx < states.length(); idx = idx + 1 {
    let st = json_obj(states[idx])
    let action = json_str(st.get("mbt::actionTaken").unwrap())
    let picks = json_obj(st.get("mbt::nondetPicks").unwrap())
    let active = json_obj(
      st.get("ecdsa_custody::ecdsa_custody_core::active").unwrap(),
    )
    let q_epoch = json_bigint(
      st.get("ecdsa_custody::ecdsa_custody_core::currentEpoch").unwrap(),
    )

    match action {
      "init" => {
        cur_epoch = q_epoch
        for le in parse_itf_loaded_keys(st) {
          itf_import_or_alias_slot(
            signer,
            materials,
            slot_to_handle,
            slot_to_mat,
            le.slot,
            le.mat,
            le.curve,
            cur_epoch,
            le.allow_prehashed,
          )
        }
      }
      "rotateEpoch" => {
        cur_epoch = q_epoch
        // Rotate every live non-revoked material to the new monotonic epoch
        for entry in materials {
          let mat = entry.0
          let info = entry.1
          if !info.revoked && info.loaded {
            let policy = if info.allow_prehashed {
              EcdsaKeyImportPolicy::with_prehashed()
            } else {
              EcdsaKeyImportPolicy::standard()
            }
            let h = match info.curve {
              @vocab.EcdsaCurve::Secp256k1 =>
                signer.import_secp256k1_key_with_policy(
                  info.primary_key_id,
                  info.phys_id,
                  cur_epoch,
                  itf_material_bytes(mat),
                  policy,
                ).unwrap()
              @vocab.EcdsaCurve::P256 =>
                signer.import_p256_key_with_policy(
                  info.primary_key_id,
                  info.phys_id,
                  cur_epoch,
                  itf_material_bytes(mat),
                  policy,
                ).unwrap()
            }
            info.epoch = cur_epoch
            info.primary_handle = Some(h)
          }
        }
        // Refresh active slot handles to the rotated epoch
        for entry in slot_to_mat {
          let slot = entry.0
          let mat = entry.1
          match materials.get(mat) {
            Some(info) if !info.revoked && info.loaded =>
              match slot_to_handle.get(slot) {
                Some(old_h) =>
                  slot_to_handle.set(slot, { ..old_h, key_epoch: cur_epoch })
                None => ()
              }
            _ => ()
          }
        }
      }
      "importKey" => {
        let slot = json_pick_str(picks, "l").unwrap()
        let mat = json_pick_str(picks, "m").unwrap()
        let curve = itf_map_curve(json_pick_str(picks, "c").unwrap())
        let allow_pre = json_pick_bool(picks, "allowPre").unwrap()
        // Advance epoch when re-importing already-persisted material to advance durable journal seq
        let target_epoch = match materials.get(mat) {
          Some(info) if !info.revoked => info.epoch + 1L
          _ => cur_epoch
        }
        if target_epoch > cur_epoch {
          cur_epoch = target_epoch
        }
        itf_import_or_alias_slot(
          signer,
          materials,
          slot_to_handle,
          slot_to_mat,
          slot,
          mat,
          curve,
          target_epoch,
          allow_pre,
        )
        // Refresh all slots pointing at `mat` to its latest epoch
        match materials.get(mat) {
          Some(info) =>
            for entry in slot_to_mat {
              if entry.1 == mat {
                match slot_to_handle.get(entry.0) {
                  Some(h0) =>
                    slot_to_handle.set(entry.0, { ..h0, key_epoch: info.epoch })
                  None => ()
                }
              }
            }
          None => ()
        }
      }
      "restartAndReload" => {
        let slot = json_pick_str(picks, "l").unwrap()
        let mat = json_pick_str(picks, "m").unwrap()
        let curve = itf_map_curve(json_pick_str(picks, "c").unwrap())
        let allow_pre = json_pick_bool(picks, "allowPre").unwrap()
        itf_import_or_alias_slot(
          signer,
          materials,
          slot_to_handle,
          slot_to_mat,
          slot,
          mat,
          curve,
          cur_epoch,
          allow_pre,
        )
      }
      "revoke" => {
        let slot = json_pick_str(picks, "l").unwrap()
        let mat = slot_to_mat.get(slot).unwrap()
        let h = slot_to_handle.get(slot).unwrap()
        let info = materials.get(mat).unwrap()
        signer.revoke_key(h).unwrap()
        info.revoked = true
        info.loaded = false
        info.primary_handle = None
        // Verify A2: EVERY alias slot sharing this revoked material is immediately unusable!
        let doomed_slots : Array[String] = []
        for entry in slot_to_mat {
          if entry.1 == mat {
            doomed_slots.push(entry.0)
          }
        }
        for ds in doomed_slots {
          let dh = slot_to_handle.get(ds).unwrap()
          let prof = itf_map_profile(info.curve, "strict_der")
          match signer.sign_transcript(dh, prof, itf_transcript_for("post-revoke")) {
            Err(@crypto_types.ProtocolErrorCode::RevokedKey)
            | Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle) => ()
            _ => abort("A2 invariant violated: aliased slot stayed usable after revoke")
          }
          slot_to_handle.remove(ds)
          slot_to_mat.remove(ds)
        }
        total_revokes = total_revokes + 1
      }
      "rejectRevokedAccess" => {
        let slot = json_pick_str(picks, "l").unwrap()
        let mat = json_pick_str(picks, "m").unwrap()
        let info = materials.get(mat).unwrap()
        if !info.revoked {
          abort("rejectRevokedAccess expected revoked material " + mat)
        }
        // Attempt to re-import revoked material under a fresh label: MUST fail closed with RevokedKey!
        let probe_res = match info.curve {
          @vocab.EcdsaCurve::Secp256k1 =>
            signer.import_secp256k1_key_with_policy(
              "itf-revoked-probe-" + slot + "-" + idx.to_string(),
              "itf-revoked-phys-" + slot + "-" + idx.to_string(),
              cur_epoch + 1L,
              itf_material_bytes(mat),
              EcdsaKeyImportPolicy::standard(),
            )
          @vocab.EcdsaCurve::P256 =>
            signer.import_p256_key_with_policy(
              "itf-revoked-probe-" + slot + "-" + idx.to_string(),
              "itf-revoked-phys-" + slot + "-" + idx.to_string(),
              cur_epoch + 1L,
              itf_material_bytes(mat),
              EcdsaKeyImportPolicy::standard(),
            )
        }
        match probe_res {
          Err(@crypto_types.ProtocolErrorCode::RevokedKey) => ()
          _ => abort("rejectRevokedAccess failed to reject revoked material with RevokedKey")
        }
      }
      "authorize" => {
        let curve = itf_map_curve(json_str(active.get("curve").unwrap()))
        let slot = json_str(active.get("handle").unwrap())
        let mat = json_str(active.get("mat").unwrap())
        let prof = itf_map_profile(curve, json_str(active.get("profile").unwrap()))
        pending_pipe = Some({
          curve,
          handle_slot: slot,
          mat,
          profile_id: prof,
          mode: "",
          dig_id: "",
          reserved: false,
        })
      }
      "bindInput" => {
        let mode = json_str(active.get("mode").unwrap())
        let dig_id = json_str(active.get("digestBound").unwrap())
        match pending_pipe {
          Some(p) =>
            pending_pipe = Some({
              ..p,
              mode,
              dig_id,
            })
          None => abort("bindInput without authorize")
        }
      }
      "reserve" =>
        match pending_pipe {
          Some(p) => pending_pipe = Some({ ..p, reserved: true })
          None => abort("reserve without bindInput")
        }
      "deriveK" | "signCore" | "selfVerifyPass" | "writePending" | "fsyncFile" | "fsyncDir" | "ackCommit" => ()
      "signCoreRetryZero" => {
        // Real pre-derivation zero-R retry fencing via whitebox seam (ForceZeroRAtRetry(0))
        let p = pending_pipe.unwrap()
        let h = slot_to_handle.get(p.handle_slot).unwrap()
        let dig = if p.mode == "prehashed" {
          itf_prehash_digest_for(p.dig_id)
        } else {
          itf_transcript_digest_for(p.dig_id)
        }
        let rz = wb_sign_digest_with_fault_and_seam(
          signer,
          h,
          p.profile_id,
          dig,
          Rfc6979Retry(0),
          NoFault,
          ForceZeroRAtRetry(0),
        )
        match rz {
          Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded) => ()
          _ => abort("signCoreRetryZero expected fenced SizeLimitExceeded at retry=0")
        }
        // Re-attempting retry=0 on the same digest must be fenced (NonceAlreadyReserved)
        let rz_again = wb_sign_digest_with_fault_and_seam(
          signer,
          h,
          p.profile_id,
          dig,
          Rfc6979Retry(0),
          NoFault,
          ZeroInjectionSeam::None,
        )
        match rz_again {
          Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved) => ()
          _ => abort("signCoreRetryZero failed to fence retry=0 against reuse")
        }
        pending_pipe = None
        total_retries_zero = total_retries_zero + 1
      }
      "release" => {
        let p = pending_pipe.unwrap()
        let h = slot_to_handle.get(p.handle_slot).unwrap()
        let info = materials.get(p.mat).unwrap()
        let pub_key = signer.stored_public_key(h).unwrap()
        let steps : Array[@vocab.SignStep] = []
        signer.set_test_trace_sink(Some(fn(s) { steps.push(s) }))
        let (signed_out, signed_digest, is_pre) = if p.mode == "prehashed" {
          let dig = itf_prehash_digest_for(p.dig_id)
          let cap = signer.authorize_prehashed_cap(auth, h, p.profile_id).unwrap()
          let out = signer.sign_prehashed(h, p.profile_id, dig, cap).unwrap()
          // Verify D9 single-use capability: reusing `cap` fails closed!
          match signer.sign_prehashed(h, p.profile_id, dig, cap) {
            Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability) => ()
            _ => abort("D9 violated during ITF replay: PrehashedSignCap was reusable")
          }
          (out, dig, true)
        } else {
          let tr = itf_transcript_for(p.dig_id)
          let out = signer.sign_transcript(h, p.profile_id, tr).unwrap()
          // Verify prehashed signing stays blocked if key policy forbids prehashed
          if !info.allow_prehashed {
            match signer.authorize_prehashed_cap(auth, h, p.profile_id) {
              Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability) => ()
              _ => abort("ITF policy violated: transcript-only key minted PrehashedSignCap")
            }
          }
          (out, itf_transcript_digest_for(p.dig_id), false)
        }
        signer.set_test_trace_sink(None)

        // Validate live SignStep trace against live ProtocolTerm + ecdsa_signing_trace_model!
        let step_verdict = @vocab.validate_ecdsa_sign_steps(
          p.curve,
          p.profile_id,
          info.phys_id,
          info.epoch,
          itf_stored_pk_hex(pub_key),
          signed_digest.to_hex(),
          steps,
          prehashed=is_pre,
        )
        match step_verdict {
          Ok(_) => ()
          Err(msg) =>
            abort("B3 SignStep trace replay failed in " + trace_name + ": " + msg)
        }

        // Verify signature & replay rejection
        let sig_bytes = if p.profile_id == "Secp256k1Cip49" {
          signed_out.p1363_bytes
        } else {
          signed_out.der_bytes
        }
        let rkey = signed_out.reservation_key
        released.push({
          profile_id: p.profile_id,
          digest: signed_digest,
          pub_key,
          sig_bytes,
          rkey,
        })
        if !is_pre {
          match signer.sign_transcript(h, p.profile_id, itf_transcript_for(p.dig_id)) {
            Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved) => ()
            _ => abort("ITF invariant violated: released transcript signature allowed replay")
          }
        }
        pending_pipe = None
        total_signed = total_signed + 1
      }
      "crashBeforeDispatch" => {
        // If crash occurred AFTER `reserve`, write a real uncommitted Pending record to disk!
        match pending_pipe {
          Some(p) if p.reserved => {
            let h = slot_to_handle.get(p.handle_slot).unwrap()
            let dig = if p.mode == "prehashed" {
              itf_prehash_digest_for(p.dig_id)
            } else {
              itf_transcript_digest_for(p.dig_id)
            }
            let crk = wb_simulate_crash_pending_on_disk(
              signer,
              h,
              p.profile_id,
              dig,
              retry_idx=0,
            ).unwrap()
            crashed_pending.push(crk)
          }
          _ => ()
        }
        pending_pipe = None
        prev_hw_seq = signer.file_sink.unwrap().high_water_sequence()
        match signer.close() {
          Ok(_) => ()
          Err(e) => abort("signer.close failed: " + e.code().to_string())
        }
        // Every native guarded vault slot must be wiped on crash/close!
        if ffi_ecdsa_vault_active_count() != base_active {
          abort("ITF crash close leaked native guarded vault slots")
        }
        for entry in materials {
          entry.1.loaded = false
          entry.1.primary_handle = None
        }
        crashed = true
      }
      "restartRecover" => {
        let (rec_signer, rec_auth) = EcdsaCustodySigner::recover_from_journal_with_prehash_authority(
          dir,
          seed,
          "itf-prehash-auth-" + trace_name,
          vault=GuardedSecretVault::open_native_strict().unwrap(),
        ).unwrap()
        signer = rec_signer
        auth = rec_auth
        crashed = false
        // Assert EVERY crashed-pending reservation transitioned to Unresolved on recovery!
        for crk in crashed_pending {
          match signer.reservation_state(crk) {
            Some(Unresolved(_)) => ()
            _ => abort("ITF recovery invariant violated: crashed pending did not become Unresolved")
          }
        }
        // Re-attach any non-revoked keys that Quint keeps in `loadedKeys` after recovery
        for le in parse_itf_loaded_keys(st) {
          match materials.get(le.mat) {
            Some(info) if !info.revoked =>
              itf_import_or_alias_slot(
                signer,
                materials,
                slot_to_handle,
                slot_to_mat,
                le.slot,
                le.mat,
                le.curve,
                info.epoch,
                le.allow_prehashed,
              )
            _ => ()
          }
        }
      }
      "takeBackup" => {
        let fsink = signer.file_sink.unwrap()
        let snap = fsink.latest_snapshot().unwrap()
        let seq = fsink.high_water_sequence()
        backup_snap = Some((snap, seq))
      }
      "rollbackRestore" => {
        let (bsnap, bseq) = backup_snap.unwrap()
        let fsink = signer.file_sink.unwrap()
        let cur_seq = fsink.high_water_sequence()
        if cur_seq <= bseq {
          abort(
            "rollbackRestore expected monotonic advance: cur=" +
            cur_seq.to_string() +
            " backup=" +
            bseq.to_string(),
          )
        }
        // Attempting to restore the stale backup snapshot MUST fail closed!
        match @custody.DurableJournalSink::persist_snapshot(fsink, bsnap, bseq) {
          Err(_) => ()
          Ok(_) => abort("ITF invariant violated: FileJournalSink accepted rollback snapshot!")
        }
        if fsink.high_water_sequence() != cur_seq {
          abort("ITF invariant violated: rollback attempt altered monotonic high-water anchor")
        }
        total_rollbacks_blocked = total_rollbacks_blocked + 1
      }
      other => abort("unhandled Quint ITF action: " + other)
    }

    if !crashed {
      prev_hw_seq = itf_assert_global_invariants(
        signer,
        materials,
        released,
        crashed_pending,
        prev_hw_seq,
        base_active,
      )
    }
  }

  if !crashed {
    match signer.close() {
      Ok(_) => ()
      Err(e) => abort("signer.close failed: " + e.code().to_string())
    }
  }
  if ffi_ecdsa_vault_active_count() != base_active {
    abort("ITF trace end leaked native vault slots in " + trace_name)
  }
  wb_cleanup_dir(dir)
  (
    states.length(),
    total_signed,
    total_retries_zero,
    total_revokes,
    total_rollbacks_blocked,
  )
}

///|
test "B3 (native): live SignStep trace sink replays cleanly against ProtocolTerm + ecdsa_signing_trace_model and rejects mutated traces" {
  let base_active = ffi_ecdsa_vault_active_count()
  let dir = "/tmp/selune-v030-custody-b3-signsteps"
  wb_cleanup_dir(dir)
  let (signer, auth) = EcdsaCustodySigner::new_durable_with_prehash_authority(
    dir,
    itf_seed_32(b'\xA1'),
    "b3-signsteps-auth",
    vault=GuardedSecretVault::open_native_strict().unwrap(),
  ).unwrap()

  let hk1 = signer.import_secp256k1_key_with_policy(
    "b3-k1",
    "b3-phys-k1",
    1L,
    itf_material_bytes("d1"),
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let hp2 = signer.import_p256_key_with_policy(
    "b3-p2",
    "b3-phys-p2",
    1L,
    itf_material_bytes("d2"),
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()

  // 1. Secp256k1Cip49 transcript signing trace
  let steps_k1_tr : Array[@vocab.SignStep] = []
  signer.set_test_trace_sink(Some(fn(s) { steps_k1_tr.push(s) }))
  let tr1 = itf_transcript_for("b3-tr-1")
  let _ = signer.sign_transcript(hk1, "Secp256k1Cip49", tr1).unwrap()
  signer.set_test_trace_sink(None)
  assert_eq(steps_k1_tr.length(), 8)
  let pk1_hex = itf_stored_pk_hex(signer.stored_public_key(hk1).unwrap())
  let ok_k1_tr = @vocab.validate_ecdsa_sign_steps(
    @vocab.EcdsaCurve::Secp256k1,
    "Secp256k1Cip49",
    "b3-phys-k1",
    1L,
    pk1_hex,
    itf_transcript_digest_for("b3-tr-1").to_hex(),
    steps_k1_tr,
    prehashed=false,
  )
  assert_true(ok_k1_tr is Ok(_))

  // 2. Secp256k1Cip49 prehashed signing trace
  let steps_k1_pre : Array[@vocab.SignStep] = []
  signer.set_test_trace_sink(Some(fn(s) { steps_k1_pre.push(s) }))
  let dig1 = itf_prehash_digest_for("b3-pre-1")
  let cap1 = signer.authorize_prehashed_cap(auth, hk1, "Secp256k1Cip49").unwrap()
  let _ = signer.sign_prehashed(hk1, "Secp256k1Cip49", dig1, cap1).unwrap()
  signer.set_test_trace_sink(None)
  assert_eq(steps_k1_pre.length(), 8)
  let ok_k1_pre = @vocab.validate_ecdsa_sign_steps(
    @vocab.EcdsaCurve::Secp256k1,
    "Secp256k1Cip49",
    "b3-phys-k1",
    1L,
    pk1_hex,
    dig1.to_hex(),
    steps_k1_pre,
    prehashed=true,
  )
  assert_true(ok_k1_pre is Ok(_))

  // 3. P256FipsCustody prehashed signing trace
  let steps_p2_pre : Array[@vocab.SignStep] = []
  signer.set_test_trace_sink(Some(fn(s) { steps_p2_pre.push(s) }))
  let dig2 = itf_prehash_digest_for("b3-p2-pre")
  let cap2 = signer.authorize_prehashed_cap(auth, hp2, "P256FipsCustody").unwrap()
  let _ = signer.sign_prehashed(hp2, "P256FipsCustody", dig2, cap2).unwrap()
  signer.set_test_trace_sink(None)
  let pk2_hex = itf_stored_pk_hex(signer.stored_public_key(hp2).unwrap())
  let ok_p2_pre = @vocab.validate_ecdsa_sign_steps(
    @vocab.EcdsaCurve::P256,
    "P256FipsCustody",
    "b3-phys-p2",
    1L,
    pk2_hex,
    dig2.to_hex(),
    steps_p2_pre,
    prehashed=true,
  )
  assert_true(ok_p2_pre is Ok(_))

  // 4. Negative controls (mutations MUST be refuted by replay_ecdsa_sign_steps!)
  // 4a. Dropping SelfVerify (mutant 06 M1)
  let drop_sv : Array[@vocab.SignStep] = []
  for s in steps_k1_tr {
    match s {
      @vocab.SignStep::SelfVerify => ()
      _ => drop_sv.push(s)
    }
  }
  assert_true(
    @vocab.replay_ecdsa_sign_steps(
      @vocab.EcdsaCurve::Secp256k1,
      "Secp256k1Cip49",
      "b3-phys-k1",
      1L,
      pk1_hex,
      itf_transcript_digest_for("b3-tr-1").to_hex(),
      drop_sv,
      prehashed=false,
    )
    is @vocab.TraceVerdict::Refuted(_, _, _),
  )

  // 4b. Swapping Record and Release (mutant 06 M2)
  let swap_rr : Array[@vocab.SignStep] = [
    @vocab.SignStep::Authorize,
    @vocab.SignStep::BindTranscript,
    @vocab.SignStep::Reserve,
    @vocab.SignStep::DeriveK,
    @vocab.SignStep::SignCore,
    @vocab.SignStep::SelfVerify,
    @vocab.SignStep::Release,
    @vocab.SignStep::Record,
  ]
  assert_true(
    @vocab.replay_ecdsa_sign_steps(
      @vocab.EcdsaCurve::Secp256k1,
      "Secp256k1Cip49",
      "b3-phys-k1",
      1L,
      pk1_hex,
      itf_transcript_digest_for("b3-tr-1").to_hex(),
      swap_rr,
      prehashed=false,
    )
    is @vocab.TraceVerdict::Refuted(_, _, _),
  )

  // 4c. Mode mismatch (transcript trace replayed as prehashed)
  assert_true(
    @vocab.replay_ecdsa_sign_steps(
      @vocab.EcdsaCurve::Secp256k1,
      "Secp256k1Cip49",
      "b3-phys-k1",
      1L,
      pk1_hex,
      itf_transcript_digest_for("b3-tr-1").to_hex(),
      steps_k1_tr,
      prehashed=true,
    )
    is @vocab.TraceVerdict::Refuted(_, _, _),
  )

  assert_eq(signer.close(), Ok(()))
  assert_eq(ffi_ecdsa_vault_active_count(), base_active)
  wb_cleanup_dir(dir)
}

///|
test "B3 (native): live Quint ITF trace replay (happy, crash_retry, revoke_rollback) against real EcdsaCustodySigner + POSIX FileJournalSink" {
  let (n_happy, s_happy, rz_happy, rv_happy, rb_happy) = replay_quint_itf_trace(
    "happy",
    "ecdsa_custody_trace_happy.itf.json",
    24,
    b'\x31',
  )
  assert_eq(n_happy, 24)
  assert_eq(s_happy, 2)
  assert_eq(rz_happy, 0)
  assert_eq(rv_happy, 0)
  assert_eq(rb_happy, 0)

  let (n_cr, s_cr, rz_cr, rv_cr, rb_cr) = replay_quint_itf_trace(
    "crash-retry",
    "ecdsa_custody_trace_crash_retry.itf.json",
    34,
    b'\x42',
  )
  assert_eq(n_cr, 34)
  assert_eq(s_cr, 1)
  assert_eq(rz_cr, 1)
  assert_eq(rv_cr, 1)
  assert_eq(rb_cr, 0)

  let (n_rr, s_rr, rz_rr, rv_rr, rb_rr) = replay_quint_itf_trace(
    "revoke-rollback",
    "ecdsa_custody_trace_revoke_rollback.itf.json",
    41,
    b'\x53',
  )
  assert_eq(n_rr, 41)
  assert_eq(s_rr, 1)
  assert_eq(rz_rr, 0)
  assert_eq(rv_rr, 1)
  assert_eq(rb_rr, 1)
}
