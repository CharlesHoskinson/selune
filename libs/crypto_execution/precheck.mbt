///|
/// Immutable ahead-of-cursor public prechecks (`SCR-026`).
///
/// `public_precheck` accepts ONLY `RawTx` and immutable `PrecheckContext` —
/// never a mutable `StateStore` — and mints package-abstract `CheckedTx`
/// handles (`SCR-025`).

///|
/// Computes the deterministic immutable signature binding tag for a raw transaction.
pub fn compute_tx_signature_tag(
  profile_id : String,
  verifier_id : String,
  parent_root : @ct.Digest32,
  sender : String,
  auth_key_id : String,
  suite : @ct.CryptoSuite,
  payload_bytes : Bytes,
) -> String {
  sha256_domain("selune.v030.public_precheck_sig.v1", [
    @utf8.encode(profile_id),
    @utf8.encode(verifier_id),
    parent_root.to_bytes(),
    @utf8.encode(sender),
    @utf8.encode(auth_key_id),
    u32_be_bytes(suite.wire_tag()),
    payload_bytes,
  ]).to_hex()
}

///|
/// Validates a `RawTx` using strictly immutable block-bound inputs (`SCR-026`)
/// and returns a package-abstract `CheckedTx` on success (`SCR-025`).
pub fn public_precheck(
  raw : RawTx,
  ctx : PrecheckContext,
) -> Result[CheckedTx, PrecheckError] {
  if raw.slot < 0 {
    return Err(InvalidSlot(raw.slot))
  }
  if raw.profile_id != ctx.profile_id {
    return Err(WrongProfile(expected=ctx.profile_id, actual=raw.profile_id))
  }
  if raw.verifier_id != ctx.verifier_id {
    return Err(WrongVerifier(expected=ctx.verifier_id, actual=raw.verifier_id))
  }
  if raw.parent_root != ctx.parent_root {
    return Err(WrongParent)
  }
  if raw.payload_bytes.length() > ctx.max_tx_bytes {
    return Err(
      SizeExceeded(actual=raw.payload_bytes.length(), limit=ctx.max_tx_bytes),
    )
  }
  if raw.tx_gas_limit <= 0L {
    return Err(InvalidGasLimit(raw.tx_gas_limit))
  }
  if raw.work_units <= 0L {
    return Err(InvalidWorkUnits(raw.work_units))
  }
  match ctx.suite_activation_height(raw.suite) {
    None => return Err(SuiteNotRegistered(raw.suite))
    Some(act_h) =>
      if ctx.block_height < act_h {
        return Err(
          SuiteNotActive(
            suite=raw.suite,
            height=ctx.block_height,
            activation_height=act_h,
          ),
        )
      }
  }
  let expected_sig = compute_tx_signature_tag(
    ctx.profile_id,
    ctx.verifier_id,
    ctx.parent_root,
    raw.sender,
    raw.auth_key_id,
    raw.suite,
    raw.payload_bytes,
  )
  if raw.signature_hex != expected_sig {
    return Err(MalformedSignature("immutable signature binding mismatch"))
  }
  let payload_digest = sha256_domain("selune.v030.tx_payload.v1", [
    raw.payload_bytes,
  ])
  Ok({
    tx_id: raw.tx_id,
    slot: raw.slot,
    profile_id: raw.profile_id,
    verifier_id: raw.verifier_id,
    parent_root: raw.parent_root,
    block_height: ctx.block_height,
    suite: raw.suite,
    payload_bytes: raw.payload_bytes,
    payload_digest,
    sender: raw.sender,
    auth_key_id: raw.auth_key_id,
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
/// Prechecks an ordered batch of raw transactions against immutable `ctx`.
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
