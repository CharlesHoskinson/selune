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
  if raw.slot < 0 {
    return Err(PrecheckError::InvalidSlot(raw.slot))
  }
  if raw.chain_id != ctx.chain_id {
    return Err(
      PrecheckError::WrongChain(expected=ctx.chain_id, actual=raw.chain_id),
    )
  }
  if raw.profile_id != ctx.profile_id {
    return Err(
      PrecheckError::WrongProfile(
        expected=ctx.profile_id,
        actual=raw.profile_id,
      ),
    )
  }
  if raw.verifier_id != ctx.verifier_id {
    return Err(
      PrecheckError::WrongVerifier(
        expected=ctx.verifier_id,
        actual=raw.verifier_id,
      ),
    )
  }
  if raw.parent_root != ctx.parent_root {
    return Err(PrecheckError::WrongParent)
  }
  if raw.tx_gas_limit <= 0L {
    return Err(PrecheckError::InvalidGasLimit(raw.tx_gas_limit))
  }
  if raw.work_units <= 0L {
    return Err(PrecheckError::InvalidWorkUnits(raw.work_units))
  }
  match validate_payload_nonneg_bounds(raw.payload) {
    Some(err) => return Err(err)
    None => ()
  }
  match ctx.suite_activation_height(raw.suite) {
    None => return Err(PrecheckError::SuiteNotRegistered(raw.suite))
    Some(act_h) =>
      if ctx.block_height < act_h {
        return Err(
          PrecheckError::SuiteNotActive(
            suite=raw.suite,
            height=ctx.block_height,
            activation_height=act_h,
          ),
        )
      }
  }
  // Bind sender key strictly against immutable registered_keys (`RB-24`)
  let reg_pk = match ctx.registered_keys.get(raw.auth_key_id) {
    None => return Err(PrecheckError::UnknownSignerKey(raw.auth_key_id))
    Some(pk) => pk
  }
  match ed25519_validate_public_key(reg_pk) {
    Err(msg) => return Err(PrecheckError::InvalidPublicKey(msg))
    Ok(_) => ()
  }
  let declared_pk = match hex_to_bytes_strict(raw.sender_pubkey_hex) {
    None => return Err(PrecheckError::InvalidPublicKey("malformed_pubkey_hex"))
    Some(b) => b
  }
  if !ct_bytes_eq(reg_pk, declared_pk) {
    return Err(PrecheckError::SignerKeyMismatch)
  }
  // Derive canonical payload bytes directly from full `raw.payload` + envelope
  let canonical_bytes = canonical_encode_tx_signing_bytes(raw, ctx)
  if canonical_bytes.length() > ctx.max_tx_bytes {
    return Err(
      PrecheckError::SizeExceeded(
        actual=canonical_bytes.length(),
        limit=ctx.max_tx_bytes,
      ),
    )
  }
  let sig_bytes = match hex_to_bytes_strict(raw.signature_hex) {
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
    tx_id: raw.tx_id,
    slot: raw.slot,
    chain_id: raw.chain_id,
    profile_id: raw.profile_id,
    verifier_id: raw.verifier_id,
    parent_root: raw.parent_root,
    block_height: ctx.block_height,
    suite: raw.suite,
    payload_bytes: canonical_bytes,
    payload_digest,
    sender: raw.sender,
    auth_key_id: raw.auth_key_id,
    sender_pubkey: reg_pk,
    sender_pubkey_hex: bytes_to_hex(reg_pk),
    nonce: raw.nonce,
    tx_gas_limit: raw.tx_gas_limit,
    declared_reads: raw.declared_reads.copy(),
    declared_writes: raw.declared_writes.copy(),
    uses_range_or_global_read: raw.uses_range_or_global_read,
    state_dependent_auth: raw.state_dependent_auth,
    auth_dependency_keys: raw.auth_dependency_keys.copy(),
    work_units: raw.work_units,
    payload: raw.payload,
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
/// Per-lane precheck batch summary for genuinely partitioned `ParallelPrecheck` (`RB-26`).
#derive(Eq, Debug)
pub(all) struct PrecheckLaneReport {
  lane_id : Int
  slots_checked : Array[Int]
  ed25519_verifications : Int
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
/// encodings independently per lane in reverse lane completion order, and
/// reassembles the authoritative slot-ordered `Array[CheckedTx]` (`SCR-026`, `RB-26`).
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
    for idx in slots {
      match public_precheck(raws[idx], ctx) {
        Ok(c) => {
          completed_by_slot[idx] = c
          checked_slots.push(idx)
          total_verifies = total_verifies + 1
        }
        Err(e) => return Err((idx, e))
      }
    }
    lane_reports.push({
      lane_id: lane,
      slots_checked: checked_slots,
      ed25519_verifications: checked_slots.length(),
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
