///|
/// Immutable ahead-of-cursor public prechecks with canonical full-payload
/// encoding and real RFC 8032 Ed25519 signature verification (`SCR-026`, `RB-24`,
/// `RB-25`, `RB-26`).
///
/// `public_precheck` accepts ONLY `RawTx` and immutable `PrecheckContext` —
/// never a mutable `StateStore` — canonically encodes the full `raw.payload`
/// plus all bound envelope fields, verifies a strict RFC 8032 Ed25519 signature
/// against the sender's registered 32-byte public key, and mints package-abstract
/// `CheckedTx` handles (`SCR-025`).

///|
fn push_len_bytes(buf : Array[Byte], data : Bytes) -> Unit {
  let len_b = u32_be_bytes(data.length())
  for i = 0; i < 4; i = i + 1 {
    buf.push(len_b[i])
  }
  for i = 0; i < data.length(); i = i + 1 {
    buf.push(data[i])
  }
}

///|
fn push_len_str(buf : Array[Byte], s : String) -> Unit {
  push_len_bytes(buf, @utf8.encode(s))
}

///|
fn push_u32(buf : Array[Byte], v : Int) -> Unit {
  let b = u32_be_bytes(v)
  for i = 0; i < 4; i = i + 1 {
    buf.push(b[i])
  }
}

///|
fn push_i64(buf : Array[Byte], v : Int64) -> Unit {
  let b = u64_be_bytes(v)
  for i = 0; i < 8; i = i + 1 {
    buf.push(b[i])
  }
}

///|
fn push_bool(buf : Array[Byte], b : Bool) -> Unit {
  buf.push(if b { b'\x01' } else { b'\x00' })
}

///|
fn push_str_array(buf : Array[Byte], arr : Array[String]) -> Unit {
  push_u32(buf, arr.length())
  for s in arr {
    push_len_str(buf, s)
  }
}

///|
fn push_i64_array(buf : Array[Byte], arr : Array[Int64]) -> Unit {
  push_u32(buf, arr.length())
  for v in arr {
    push_i64(buf, v)
  }
}

///|
fn push_opt_str(buf : Array[Byte], opt : String?) -> Unit {
  match opt {
    None => buf.push(b'\x00')
    Some(s) => {
      buf.push(b'\x01')
      push_len_str(buf, s)
    }
  }
}

///|
fn push_opt_bytes(buf : Array[Byte], opt : Bytes?) -> Unit {
  match opt {
    None => buf.push(b'\x00')
    Some(b) => {
      buf.push(b'\x01')
      push_len_bytes(buf, b)
    }
  }
}

///|
/// Canonically, injectively encodes the full `TxPayload` so ANY mutation to ANY
/// payload field changes the signed bytes and `payload_digest` (`RB-24`).
pub fn canonical_encode_tx_payload(payload : TxPayload) -> Bytes {
  let buf : Array[Byte] = []
  match payload {
    TxPayload::Utxo(u) => {
      buf.push(b'\x01')
      push_str_array(buf, u.inputs)
      push_u32(buf, u.outputs.length())
      for out in u.outputs {
        push_len_str(buf, out.utxo_id)
        push_len_str(buf, out.owner)
        push_len_str(buf, out.owner_pubkey_hex)
        push_i64(buf, out.amount)
      }
      push_i64(buf, u.fee)
      push_i64(buf, u.base_gas)
      push_i64_array(buf, u.step_gas_charges)
      push_opt_str(buf, u.extra_undeclared_write)
      push_str_array(buf, u.require_absent_keys)
      push_opt_str(buf, u.blind_write_key)
      push_opt_bytes(buf, u.blind_write_value)
      push_opt_str(buf, u.read_range_prefix)
      push_bool(buf, u.read_rolling_root)
      push_bool(buf, u.require_state_suite_check)
    }
    TxPayload::Account(a) => {
      buf.push(b'\x02')
      match a {
        AccountTx::Transfer(
          from~,
          to~,
          to_pubkey_hex~,
          amount~,
          expected_nonce~,
          fee~,
          step_gas_charges~
        ) => {
          buf.push(b'\x01')
          push_len_str(buf, from)
          push_len_str(buf, to)
          push_len_str(buf, to_pubkey_hex)
          push_i64(buf, amount)
          push_i64(buf, expected_nonce)
          push_i64(buf, fee)
          push_i64_array(buf, step_gas_charges)
        }
        AccountTx::RotateKey(
          account~,
          expected_nonce~,
          new_key_id~,
          new_pubkey_hex~,
          fee~,
          gas~
        ) => {
          buf.push(b'\x02')
          push_len_str(buf, account)
          push_i64(buf, expected_nonce)
          push_len_str(buf, new_key_id)
          push_len_str(buf, new_pubkey_hex)
          push_i64(buf, fee)
          push_i64(buf, gas)
        }
        AccountTx::ActivateSuite(suite~, min_height~, gas~) => {
          buf.push(b'\x03')
          push_u32(buf, suite.wire_tag())
          push_i64(buf, min_height)
          push_i64(buf, gas)
        }
        AccountTx::MutateSlot(
          key~,
          create_value~,
          delete_key~,
          expect_absent~,
          blind_write~,
          undeclared_target~,
          gas~
        ) => {
          buf.push(b'\x04')
          push_len_str(buf, key)
          push_opt_bytes(buf, create_value)
          push_bool(buf, delete_key)
          push_bool(buf, expect_absent)
          push_bool(buf, blind_write)
          push_opt_str(buf, undeclared_target)
          push_i64(buf, gas)
        }
        AccountTx::GlobalAudit(prefix~, use_rolling_root~, gas~) => {
          buf.push(b'\x05')
          push_len_str(buf, prefix)
          push_bool(buf, use_rolling_root)
          push_i64(buf, gas)
        }
      }
    }
    TxPayload::QuintSlot(n) => {
      buf.push(b'\x03')
      push_u32(buf, n)
    }
    TxPayload::Custom(raw_b) => {
      buf.push(b'\x04')
      push_len_bytes(buf, raw_b)
    }
  }
  Bytes::from_array(buf)
}

///|
/// Canonically encodes the FULL transaction envelope (`chain_id`, profile,
/// verifier, parent_root, block_height, sender, pubkey, nonce, gas_limit,
/// declared_reads, declared_writes, auth dependencies, and full `TxPayload`)
/// into the exact bytes signed by Ed25519 and committed by `payload_digest` (`RB-24`).
pub fn canonical_encode_tx_signing_bytes(
  raw : RawTx,
  ctx : PrecheckContext,
) -> Bytes {
  let buf : Array[Byte] = []
  push_len_str(buf, "selune.v030.tx_envelope.v1")
  push_len_str(buf, ctx.chain_id)
  push_len_str(buf, ctx.profile_id)
  push_len_str(buf, ctx.verifier_id)
  push_len_bytes(buf, ctx.parent_root.to_bytes())
  push_i64(buf, ctx.block_height)
  push_len_str(buf, raw.tx_id)
  push_u32(buf, raw.slot)
  push_u32(buf, raw.suite.wire_tag())
  push_len_str(buf, raw.sender)
  push_len_str(buf, raw.auth_key_id)
  push_len_str(buf, raw.sender_pubkey_hex)
  push_i64(buf, raw.nonce)
  push_i64(buf, raw.tx_gas_limit)
  push_i64(buf, raw.work_units)
  push_str_array(buf, raw.declared_reads)
  push_str_array(buf, raw.declared_writes)
  push_bool(buf, raw.uses_range_or_global_read)
  push_bool(buf, raw.state_dependent_auth)
  push_str_array(buf, raw.auth_dependency_keys)
  push_len_bytes(buf, canonical_encode_tx_payload(raw.payload))
  Bytes::from_array(buf)
}

///|
/// Signs a `RawTx` using a real 32-byte RFC 8032 Ed25519 private seed over its
/// canonical full-payload signing bytes (`RB-24`).
pub fn sign_raw_tx(
  raw : RawTx,
  ctx : PrecheckContext,
  seed : Bytes,
) -> Result[RawTx, String] {
  let pk = match ed25519_public_key_from_seed(seed) {
    Ok(k) => k
    Err(e) => return Err(e)
  }
  let pk_hex = bytes_to_hex(pk)
  let with_pk : RawTx = { ..raw, sender_pubkey_hex: pk_hex }
  let msg = canonical_encode_tx_signing_bytes(with_pk, ctx)
  let sig = match ed25519_sign(seed, msg) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  Ok({ ..with_pk, signature_hex: bytes_to_hex(sig) })
}

///|
fn validate_payload_nonneg_bounds(payload : TxPayload) -> PrecheckError? {
  match payload {
    TxPayload::Utxo(u) => {
      if u.base_gas < 0L {
        return Some(PrecheckError::InvalidGasComponent("negative_utxo_base_gas"))
      }
      if u.fee < 0L {
        return Some(PrecheckError::InvalidAmountOrFee("negative_utxo_fee"))
      }
      for step in u.step_gas_charges {
        if step < 0L {
          return Some(
            PrecheckError::InvalidGasComponent("negative_utxo_step_gas"),
          )
        }
      }
      for out in u.outputs {
        if out.amount <= 0L {
          return Some(
            PrecheckError::InvalidAmountOrFee("non_positive_utxo_output"),
          )
        }
      }
      None
    }
    TxPayload::Account(a) =>
      match a {
        AccountTx::Transfer(amount~, fee~, step_gas_charges~, ..) => {
          if amount < 0L {
            return Some(
              PrecheckError::InvalidAmountOrFee("negative_transfer_amount"),
            )
          }
          if fee < 0L {
            return Some(
              PrecheckError::InvalidAmountOrFee("negative_transfer_fee"),
            )
          }
          for step in step_gas_charges {
            if step < 0L {
              return Some(
                PrecheckError::InvalidGasComponent("negative_transfer_step_gas"),
              )
            }
          }
          None
        }
        AccountTx::RotateKey(fee~, gas~, ..) => {
          if fee < 0L {
            return Some(PrecheckError::InvalidAmountOrFee("negative_rotate_fee"))
          }
          if gas < 0L {
            return Some(
              PrecheckError::InvalidGasComponent("negative_rotate_gas"),
            )
          }
          None
        }
        AccountTx::ActivateSuite(gas~, ..) =>
          if gas < 0L {
            Some(
              PrecheckError::InvalidGasComponent("negative_activate_suite_gas"),
            )
          } else {
            None
          }
        AccountTx::MutateSlot(gas~, ..) =>
          if gas < 0L {
            Some(PrecheckError::InvalidGasComponent("negative_mutate_slot_gas"))
          } else {
            None
          }
        AccountTx::GlobalAudit(gas~, ..) =>
          if gas < 0L {
            Some(
              PrecheckError::InvalidGasComponent("negative_global_audit_gas"),
            )
          } else {
            None
          }
      }
    TxPayload::QuintSlot(_) | TxPayload::Custom(_) => None
  }
}

///|
/// Validates a `RawTx` using strictly immutable block-bound inputs (`SCR-026`,
/// `RB-24`, `RB-25`), verifies its RFC 8032 Ed25519 signature over the canonically
/// encoded full payload + envelope, and returns a package-abstract `CheckedTx` (`SCR-025`).
pub fn public_precheck(
  raw : RawTx,
  ctx : PrecheckContext,
) -> Result[CheckedTx, PrecheckError] {
  // Deep-copy all mutable containers before validation, encoding, and signing
  // verification so post-precheck mutations on `raw` cannot alias `CheckedTx` (`RB-24`).
  let payload_copy = clone_tx_payload(raw.payload)
  let reads_copy = raw.declared_reads.copy()
  let writes_copy = raw.declared_writes.copy()
  let auth_deps_copy = raw.auth_dependency_keys.copy()
  let raw_snap : RawTx = {
    ..raw,
    declared_reads: reads_copy,
    declared_writes: writes_copy,
    auth_dependency_keys: auth_deps_copy,
    payload: payload_copy,
  }
  if raw_snap.slot < 0 {
    return Err(PrecheckError::InvalidSlot(raw_snap.slot))
  }
  if raw_snap.chain_id != ctx.chain_id {
    return Err(
      PrecheckError::WrongChain(
        expected=ctx.chain_id,
        actual=raw_snap.chain_id,
      ),
    )
  }
  if raw_snap.profile_id != ctx.profile_id {
    return Err(
      PrecheckError::WrongProfile(
        expected=ctx.profile_id,
        actual=raw_snap.profile_id,
      ),
    )
  }
  if raw_snap.verifier_id != ctx.verifier_id {
    return Err(
      PrecheckError::WrongVerifier(
        expected=ctx.verifier_id,
        actual=raw_snap.verifier_id,
      ),
    )
  }
  if raw_snap.parent_root != ctx.parent_root {
    return Err(PrecheckError::WrongParent)
  }
  if raw_snap.tx_gas_limit <= 0L {
    return Err(PrecheckError::InvalidGasLimit(raw_snap.tx_gas_limit))
  }
  if raw_snap.work_units <= 0L {
    return Err(PrecheckError::InvalidWorkUnits(raw_snap.work_units))
  }
  match validate_payload_nonneg_bounds(raw_snap.payload) {
    Some(err) => return Err(err)
    None => ()
  }
  match ctx.suite_activation_height(raw_snap.suite) {
    None => return Err(PrecheckError::SuiteNotRegistered(raw_snap.suite))
    Some(act_h) =>
      if ctx.block_height < act_h {
        return Err(
          PrecheckError::SuiteNotActive(
            suite=raw_snap.suite,
            height=ctx.block_height,
            activation_height=act_h,
          ),
        )
      }
  }
  // Bind sender key strictly against immutable registered_keys (`RB-24`)
  let reg_pk = match ctx.registered_keys.get(raw_snap.auth_key_id) {
    None => return Err(PrecheckError::UnknownSignerKey(raw_snap.auth_key_id))
    Some(pk) => pk
  }
  match ed25519_validate_public_key(reg_pk) {
    Err(msg) => return Err(PrecheckError::InvalidPublicKey(msg))
    Ok(_) => ()
  }
  let declared_pk = match hex_to_bytes_strict(raw_snap.sender_pubkey_hex) {
    None => return Err(PrecheckError::InvalidPublicKey("malformed_pubkey_hex"))
    Some(b) => b
  }
  if !ct_bytes_eq(reg_pk, declared_pk) {
    return Err(PrecheckError::SignerKeyMismatch)
  }
  // Derive canonical payload bytes directly from deep-copied `raw_snap.payload` + envelope
  let canonical_bytes = canonical_encode_tx_signing_bytes(raw_snap, ctx)
  if canonical_bytes.length() > ctx.max_tx_bytes {
    return Err(
      PrecheckError::SizeExceeded(
        actual=canonical_bytes.length(),
        limit=ctx.max_tx_bytes,
      ),
    )
  }
  let sig_bytes = match hex_to_bytes_strict(raw_snap.signature_hex) {
    None =>
      return Err(PrecheckError::MalformedSignature("invalid_signature_hex"))
    Some(b) => b
  }
  match ed25519_verify_strict(reg_pk, canonical_bytes, sig_bytes) {
    Err(msg) => return Err(PrecheckError::MalformedSignature(msg))
    Ok(_) => ()
  }
  let payload_digest = sha256_domain("selune.v030.tx_payload.v1", [
    canonical_bytes,
  ])
  Ok({
    tx_id: raw_snap.tx_id,
    slot: raw_snap.slot,
    chain_id: raw_snap.chain_id,
    profile_id: raw_snap.profile_id,
    verifier_id: raw_snap.verifier_id,
    parent_root: raw_snap.parent_root,
    block_height: ctx.block_height,
    suite: raw_snap.suite,
    payload_bytes: canonical_bytes,
    payload_digest,
    sender: raw_snap.sender,
    auth_key_id: raw_snap.auth_key_id,
    sender_pubkey: reg_pk,
    sender_pubkey_hex: bytes_to_hex(reg_pk),
    nonce: raw_snap.nonce,
    tx_gas_limit: raw_snap.tx_gas_limit,
    declared_reads: reads_copy.copy(),
    declared_writes: writes_copy.copy(),
    uses_range_or_global_read: raw_snap.uses_range_or_global_read,
    state_dependent_auth: raw_snap.state_dependent_auth,
    auth_dependency_keys: auth_deps_copy.copy(),
    work_units: raw_snap.work_units,
    payload: clone_tx_payload(payload_copy),
  })
}

///|
/// Prechecks an ordered batch of raw transactions sequentially against immutable `ctx`.
pub fn public_precheck_batch(
  raws : Array[RawTx],
  ctx : PrecheckContext,
) -> Result[Array[CheckedTx], (Int, PrecheckError)] {
  let out : Array[CheckedTx] = []
  for i = 0; i < raws.length(); i = i + 1 {
    match public_precheck(raws[i], ctx) {
      Ok(checked) => out.push(checked)
      Err(e) => return Err((i, e))
    }
  }
  Ok(out)
}

///|
/// Computes a domain-separated canonical commitment over one parallel-precheck
/// lane's `(lane_id, worker_count)` partition and its verified slot payload digests (`RB-26`).
pub fn compute_precheck_lane_digest(
  lane_id : Int,
  worker_count : Int,
  slot_digests : Array[(Int, @ct.Digest32)],
) -> @ct.Digest32 {
  let chunks : Array[Bytes] = [
    u32_be_bytes(lane_id),
    u32_be_bytes(worker_count),
    u32_be_bytes(slot_digests.length()),
  ]
  for pair in slot_digests {
    let (slot, digest) = pair
    chunks.push(u32_be_bytes(slot))
    chunks.push(digest.to_bytes())
  }
  sha256_domain("selune.v030.precheck_lane.v1", chunks)
}

///|
/// Recomputes the expected slot list and canonical lane commitment for `lane_id`
/// under a `worker_count`-lane strided partition of `txs` (`RB-26`).
pub fn compute_expected_lane_digest(
  txs : Array[CheckedTx],
  worker_count : Int,
  lane_id : Int,
) -> (Array[Int], @ct.Digest32) {
  let w = if worker_count < 1 { 1 } else { worker_count }
  let slots : Array[Int] = []
  let pairs : Array[(Int, @ct.Digest32)] = []
  for i = 0; i < txs.length(); i = i + 1 {
    if i % w == lane_id {
      slots.push(i)
      pairs.push((i, txs[i].payload_digest()))
    }
  }
  (slots, compute_precheck_lane_digest(lane_id, w, pairs))
}

///|
/// Per-lane precheck batch summary with canonical per-lane digest commitment (`RB-26`).
#derive(Eq, Debug)
pub(all) struct PrecheckLaneReport {
  lane_id : Int
  slots_checked : Array[Int]
  ed25519_verifications : Int
  lane_digest : @ct.Digest32
}

///|
/// Result of partitioned ahead-of-cursor parallel precheck lanes (`RB-26`).
#derive(Eq, Debug)
pub(all) struct ParallelPrecheckOutput {
  checked : Array[CheckedTx]
  lanes : Array[PrecheckLaneReport]
  total_ed25519_verifications : Int
}

///|
/// Partitions `raws` across `worker_count` independent precheck lanes using
/// strided assignment (`slot % w`), verifies Ed25519 signatures and canonical
/// encodings independently per lane in reverse lane completion order, computes
/// a cryptographic per-lane digest commitment, and reassembles the authoritative
/// slot-ordered `Array[CheckedTx]` (`SCR-026`, `RB-26`).
pub fn public_precheck_parallel_lanes(
  raws : Array[RawTx],
  ctx : PrecheckContext,
  worker_count : Int,
) -> Result[ParallelPrecheckOutput, (Int, PrecheckError)] {
  let w = if worker_count < 1 { 1 } else { worker_count }
  let n = raws.length()
  let lane_buckets : Array[Array[Int]] = []
  for _l = 0; _l < w; _l = _l + 1 {
    lane_buckets.push([])
  }
  for i = 0; i < n; i = i + 1 {
    lane_buckets[i % w].push(i)
  }
  // Complete lanes in reverse order (w-1 down to 0) to prove order-independent lane merging
  let completed_by_slot : Map[Int, CheckedTx] = Map([])
  let lane_reports : Array[PrecheckLaneReport] = []
  let mut total_verifies = 0
  let mut lane = w - 1
  while lane >= 0 {
    let slots = lane_buckets[lane]
    let checked_slots : Array[Int] = []
    let lane_pairs : Array[(Int, @ct.Digest32)] = []
    for idx in slots {
      match public_precheck(raws[idx], ctx) {
        Ok(c) => {
          completed_by_slot[idx] = c
          checked_slots.push(idx)
          lane_pairs.push((idx, c.payload_digest()))
          total_verifies = total_verifies + 1
        }
        Err(e) => return Err((idx, e))
      }
    }
    let lane_digest = compute_precheck_lane_digest(lane, w, lane_pairs)
    lane_reports.push({
      lane_id: lane,
      slots_checked: checked_slots,
      ed25519_verifications: checked_slots.length(),
      lane_digest,
    })
    lane = lane - 1
  }
  // Reassemble in canonical block slot order 0..n-1
  let ordered : Array[CheckedTx] = []
  for i = 0; i < n; i = i + 1 {
    match completed_by_slot.get(i) {
      Some(c) => ordered.push(c)
      None => return Err((i, PrecheckError::InvalidSlot(i)))
    }
  }
  Ok({
    checked: ordered,
    lanes: lane_reports,
    total_ed25519_verifications: total_verifies,
  })
}

///|
/// Partitions already-prechecked `txs` across `worker_count` lanes in reverse
/// lane order, re-verifies each transaction's canonical `payload_digest` and
/// context bindings per lane, and produces verified `PrecheckLaneReport`s (`RB-26`).
pub fn verify_checked_txs_parallel_lanes(
  txs : Array[CheckedTx],
  ctx : PrecheckContext,
  worker_count : Int,
) -> Result[Array[PrecheckLaneReport], @ct.ProtocolErrorCode] {
  let w = if worker_count < 1 { 1 } else { worker_count }
  let n = txs.length()
  let lane_buckets : Array[Array[Int]] = []
  for _l = 0; _l < w; _l = _l + 1 {
    lane_buckets.push([])
  }
  for i = 0; i < n; i = i + 1 {
    lane_buckets[i % w].push(i)
  }
  let lane_reports : Array[PrecheckLaneReport] = []
  let mut lane = w - 1
  while lane >= 0 {
    let slots = lane_buckets[lane]
    let checked_slots : Array[Int] = []
    let lane_pairs : Array[(Int, @ct.Digest32)] = []
    for idx in slots {
      let tx = txs[idx]
      if tx.slot() != idx ||
        tx.chain_id() != ctx.chain_id ||
        tx.profile_id() != ctx.profile_id ||
        tx.verifier_id() != ctx.verifier_id ||
        tx.parent_root() != ctx.parent_root ||
        tx.block_height() != ctx.block_height {
        return Err(@ct.ProtocolErrorCode::BoundaryMismatch)
      }
      let expected_digest = sha256_domain("selune.v030.tx_payload.v1", [
        tx.payload_bytes(),
      ])
      if tx.payload_digest() != expected_digest {
        return Err(@ct.ProtocolErrorCode::BoundaryMismatch)
      }
      checked_slots.push(idx)
      lane_pairs.push((idx, tx.payload_digest()))
    }
    let lane_digest = compute_precheck_lane_digest(lane, w, lane_pairs)
    lane_reports.push({
      lane_id: lane,
      slots_checked: checked_slots,
      ed25519_verifications: 0,
      lane_digest,
    })
    lane = lane - 1
  }
  Ok(lane_reports)
}
