///|
/// Conway `UTXOW`, `UTXO`, and `UTXOS` state transition systems (`Utxow.hs`, `Utxo.hs`, `Utxos.hs`,
/// `CLG-002`..`CLG-007`).
///
/// Enforces:
/// - Widened 128-bit Ada value conservation (`sum(in) + refund + withdraw == sum(out) + fee + deposit + donation`)
///   and widened signed multi-asset conservation across mint/burn (`CLG-003`)
/// - Exact tiered Conway reference-script fee calculation & ExUnits caps (`CLG-004`)
/// - Deterministic `Phase2Invalid` collateral settlement inserting collateral return at exact
///   `TxIx = tx.body.outputs.length()` (`CLG-005`)
/// - Metered Plutus script-hook boundary invoking real `libs/crypto_ecdsa::verify_secp256k1_cip49`
///   (preserving CIP-49 malformed-input abort vs catchable boolean `false`) and `libs/crypto_vm` (`CLG-007`).

///|
#derive(Eq, Debug)
pub(all) struct UtxoEnv {
  slot : Int64
  pp : PParams
  pre_cert_state : CertState
}

///|
pub fn lookup_utxo(utxos : Array[UTxOEntry], tx_in : TxIn) -> TxOut? {
  for i = 0; i < utxos.length(); i = i + 1 {
    if utxos[i].tx_in == tx_in {
      return Some(utxos[i].tx_out)
    }
  }
  None
}

///|
fn tx_in_in_list(list : Array[TxIn], target : TxIn) -> Bool {
  for i = 0; i < list.length(); i = i + 1 {
    if list[i] == target {
      return true
    }
  }
  false
}

///|
fn str_in_list(list : Array[String], target : String) -> Bool {
  for i = 0; i < list.length(); i = i + 1 {
    if list[i] == target {
      return true
    }
  }
  false
}

///|
/// Exact Conway tiered reference-script fee (`min_fee_ref_script_cost_per_byte`,
/// 25,600-byte tiers, `mult_num / mult_den` growth per tier) using exact integer arithmetic.
pub fn calc_ref_script_fee(pp : PParams, ref_script_bytes : Int) -> Int64? {
  if ref_script_bytes < 0 || pp.min_fee_ref_script_cost_per_byte < 0L {
    return None
  }
  if ref_script_bytes == 0 || pp.min_fee_ref_script_cost_per_byte == 0L {
    return Some(0L)
  }
  let stride = if pp.min_fee_ref_script_tier_size > 0 {
    pp.min_fee_ref_script_tier_size
  } else {
    25600
  }
  let mult_num = if pp.min_fee_ref_script_mult_num > 0UL {
    pp.min_fee_ref_script_mult_num
  } else {
    12UL
  }
  let mult_den = if pp.min_fee_ref_script_mult_den > 0UL {
    pp.min_fee_ref_script_mult_den
  } else {
    10UL
  }
  let mut remaining = ref_script_bytes
  let mut price_num = pp.min_fee_ref_script_cost_per_byte.reinterpret_as_uint64()
  let mut price_den : UInt64 = 1UL
  let mut total = U128::zero()
  while remaining > 0 {
    let chunk = if remaining > stride { stride } else { remaining }
    match mul_div_ceil_u64(chunk.to_uint64(), price_num, price_den) {
      Some(tier_fee) =>
        match total.checked_add(U128::from_u64(tier_fee)) {
          Some(s) => total = s
          None => return None
        }
      None => return None
    }
    remaining -= chunk
    if remaining > 0 {
      // Advance tier multiplier (keep fraction compact by reducing common factor 2)
      let next_num = U128::mul_u64(price_num, mult_num)
      let next_den = U128::mul_u64(price_den, mult_den)
      if next_num.hi != 0UL || next_den.hi != 0UL {
        return None
      }
      let mut pn = next_num.lo
      let mut pd = next_den.lo
      while (pn & 1UL) == 0UL && (pd & 1UL) == 0UL {
        pn = pn >> 1
        pd = pd >> 1
      }
      price_num = pn
      price_den = pd
    }
  }
  total.to_nonneg_i64()
}

///|
/// Total ExUnits declared across all redeemers in `tx.witnesses`.
pub fn sum_tx_ex_units(tx : ConwayTx) -> ExUnits? {
  let mut acc = ExUnits::zero()
  for i = 0; i < tx.witnesses.redeemers.length(); i = i + 1 {
    let eu = tx.witnesses.redeemers[i].ex_units
    if eu.mem < 0L || eu.steps < 0L {
      return None
    }
    match acc.checked_add(eu) {
      Some(s) => acc = s
      None => return None
    }
  }
  Some(acc)
}

///|
/// Total reference-script byte size across resolved `inputs` and `reference_inputs`.
pub fn collect_ref_scripts_size(
  utxos : Array[UTxOEntry],
  tx : ConwayTx,
) -> Int {
  let seen : Array[TxIn] = []
  let mut total = 0
  for i = 0; i < tx.body.inputs.length(); i = i + 1 {
    let ti = tx.body.inputs[i]
    if !tx_in_in_list(seen, ti) {
      seen.push(ti)
      match lookup_utxo(utxos, ti) {
        Some(out) =>
          match out.ref_script {
            Some(s) => total += s.size_bytes
            None => ()
          }
        None => ()
      }
    }
  }
  for i = 0; i < tx.body.reference_inputs.length(); i = i + 1 {
    let ti = tx.body.reference_inputs[i]
    if !tx_in_in_list(seen, ti) {
      seen.push(ti)
      match lookup_utxo(utxos, ti) {
        Some(out) =>
          match out.ref_script {
            Some(s) => total += s.size_bytes
            None => ()
          }
        None => ()
      }
    }
  }
  total
}

///|
/// Deterministic Conway minimum fee (`min_fee_b + min_fee_a * size + ex_units_fee + tiered_ref_script_fee`),
/// invoking the formally proved `@ck.conway_min_fee_checked` kernel directly (`CLG-004`, `CLG-024`).
pub fn calc_min_fee(
  pp : PParams,
  tx : ConwayTx,
  ref_script_bytes : Int,
) -> Int64? {
  if pp.min_fee_a < 0L || pp.min_fee_b < 0L {
    return None
  }
  let size = tx_serialized_size(tx)
  let ex_units = match sum_tx_ex_units(tx) {
    Some(e) => e
    None => return None
  }
  let mem_fee = match
    mul_div_ceil_u64(
      ex_units.mem.reinterpret_as_uint64(),
      pp.price_mem_num,
      pp.price_mem_den,
    ) {
    Some(f) =>
      match U128::from_u64(f).to_nonneg_i64() {
        Some(v) => v
        None => return None
      }
    None => return None
  }
  let step_fee = match
    mul_div_ceil_u64(
      ex_units.steps.reinterpret_as_uint64(),
      pp.price_step_num,
      pp.price_step_den,
    ) {
    Some(f) =>
      match U128::from_u64(f).to_nonneg_i64() {
        Some(v) => v
        None => return None
      }
    None => return None
  }
  let (ok_sc, script_fee) = @ck.conway_checked_add_i64(mem_fee, step_fee)
  if !ok_sc {
    return None
  }
  let ref_fee = match calc_ref_script_fee(pp, ref_script_bytes) {
    Some(f) => f
    None => return None
  }
  let (ok_fee, total_fee) = @ck.conway_min_fee_checked(
    pp.min_fee_b,
    pp.min_fee_a,
    size.to_int64(),
    script_fee,
    ref_fee,
  )
  if ok_fee {
    Some(total_fee)
  } else {
    None
  }
}

///|
/// Minimum UTxO lovelace (`(160 + tx_out_serialized_size(out)) * coins_per_utxo_byte`).
pub fn min_utxo_coin(pp : PParams, out : TxOut) -> Int64? {
  if pp.coins_per_utxo_byte < 0L {
    return None
  }
  let eff_bytes = 160 + tx_out_serialized_size(out)
  U128::mul_u64(
    eff_bytes.to_uint64(),
    pp.coins_per_utxo_byte.reinterpret_as_uint64(),
  ).to_nonneg_i64()
}

///|
fn resolve_script_by_hash(
  utxos : Array[UTxOEntry],
  tx : ConwayTx,
  hash : String,
) -> ScriptRef? {
  for i = 0; i < tx.witnesses.scripts.length(); i = i + 1 {
    if tx.witnesses.scripts[i].script_hash == hash {
      return Some(tx.witnesses.scripts[i])
    }
  }
  for i = 0; i < tx.body.inputs.length(); i = i + 1 {
    match lookup_utxo(utxos, tx.body.inputs[i]) {
      Some(out) =>
        match out.ref_script {
          Some(s) => if s.script_hash == hash { return Some(s) }
          None => ()
        }
      None => ()
    }
  }
  for i = 0; i < tx.body.reference_inputs.length(); i = i + 1 {
    match lookup_utxo(utxos, tx.body.reference_inputs[i]) {
      Some(out) =>
        match out.ref_script {
          Some(s) => if s.script_hash == hash { return Some(s) }
          None => ()
        }
      None => ()
    }
  }
  None
}

///|
fn witness_has_key_hash(witnesses : TxWitnessSet, kh : String) -> Bool {
  for i = 0; i < witnesses.vkey_witnesses.length(); i = i + 1 {
    if witnesses.vkey_witnesses[i].key_hash == kh {
      return true
    }
  }
  false
}

///|
fn lookup_redeemer(witnesses : TxWitnessSet, sh : String) -> Redeemer? {
  for i = 0; i < witnesses.redeemers.length(); i = i + 1 {
    if witnesses.redeemers[i].script_hash == sh {
      return Some(witnesses.redeemers[i])
    }
  }
  None
}

///|
/// Evaluate a single metered script-hook program (`CLG-007`).
/// Distinguishes:
/// - `Cip49VerifyEcdsa` / `Cip49VerifySchnorr` `Err(detail)` => Plutus builtin abort (fails EVEN if `invert == true`!)
/// - `Cip49VerifyEcdsa` / `Cip49VerifySchnorr` `Ok(false)` => catchable boolean `false` (`invert == true` evaluates to `true`!)
/// - `UplcCekScript` => decodes FLAT UPLC and runs CEK with bounded CPU/mem budgets; Plutus V3 succeeds (`Ok(true)`) iff evaluation finishes with `Constant::Unit`.
/// - `WasmMeteredScript` => runs inside `libs/crypto_vm::validate_and_execute` with ExUnits gas cap.
pub fn eval_script_hook(
  program : ScriptHookProgram,
  witnesses : TxWitnessSet,
  gas_limit : Int64,
  verifier : EcdsaCip49Verifier,
) -> Result[Bool, String] {
  match program {
    AlwaysSucceed => Ok(true)
    AlwaysFail => Ok(false)
    RequireKeyHash(kh) => Ok(witness_has_key_hash(witnesses, kh))
    Cip49VerifyEcdsa(pubkey~, digest~, sig~, invert~) =>
      match verifier.verify(pubkey, digest, sig) {
        Err(detail) => Err(detail)
        Ok(valid) => Ok(if invert { !valid } else { valid })
      }
    Cip49VerifySchnorr(pubkey~, msg~, sig~, invert~) =>
      match @ecdsa.verify_secp256k1_schnorr_cip49(pubkey, msg, sig) {
        MalformedInputError(_, detail) => Err(detail)
        Valid => Ok(!invert)
        InvalidSignature(_) => Ok(invert)
      }
    UplcCekScript(flat_bytes~, cpu_budget~, mem_budget~) => {
      if gas_limit <= 0L {
        return Err("uplc script gas_limit <= 0")
      }
      if mem_budget <= 0L {
        return Err("uplc script mem_budget <= 0")
      }
      let default_mem = @cek.ExBudget::default_budget().mem
      let eff_cpu = if cpu_budget <= 0L || cpu_budget > gas_limit {
        gas_limit
      } else {
        cpu_budget
      }
      let eff_mem = if mem_budget > default_mem {
        default_mem
      } else {
        mem_budget
      }
      match
        @cek.eval_flat_bytes(
          flat_bytes,
          budget={ cpu: eff_cpu, mem: eff_mem },
          restricting=true,
        ) {
        Ok(res) =>
          if res.term == @cek.Term::Constant(@cek.Constant::Unit) {
            Ok(true)
          } else {
            Ok(false)
          }
        Err(EvaluationFailure(m)) => Err("uplc evaluation failure: " + m)
        Err(OutOfBudget(_)) => Err("uplc out of budget")
        Err(DecodeError(m)) => Err("uplc flat decode error: " + m)
        Err(UnsupportedBuiltin(name)) => Err("uplc unsupported builtin: " + name)
        Err(BuiltinError(m)) => Err("uplc builtin error: " + m)
        Err(_) => Err("uplc cek machine error")
      }
    }
    WasmMeteredScript(wasm_bytes~, entrypoint~, expected_ret~) => {
      let base_pol = @cvm.VmAdmissionPolicy::default_v030()
      let bounded_gas = if gas_limit > 0L { gas_limit } else { 1L }
      let pol : @cvm.VmAdmissionPolicy = {
        ..base_pol,
        limits: { ..base_pol.limits, max_gas: bounded_gas },
      }
      match
        @cvm.validate_and_execute(
          wasm_bytes,
          entrypoint,
          [],
          b"",
          @cvm.StateStore::empty(),
          @cvm.ExecutionMode::ReadOnly,
          pol,
        ) {
        Err(rej) => Err("crypto_vm admission rejected: " + rej.detail)
        Ok(receipt) =>
          if !receipt.committed {
            Err("crypto_vm trapped during metered execution")
          } else if receipt.return_values.length() == 1 &&
            receipt.return_values[0] == @cvm.Val::I32(expected_ret) {
            Ok(true)
          } else {
            Ok(false)
          }
      }
    }
  }
}

///|
/// `UTXOS` transition (`Utxos.hs`, `CLG-005`, `CLG-007`):
/// Evaluates Plutus scripts, enforces `ValidationTagMismatch`, and applies either
/// normal `Phase2Valid` state updates or `Phase2Invalid` collateral settlement
/// (inserting collateral return at exact `TxIx = tx.body.outputs.length()`).
fn apply_utxos(
  utxo_state : UTxOState,
  tx : ConwayTx,
  plutus_scripts : Array[ScriptRef],
  col_in_i64 : Int64?,
  col_ret_i64 : Int64?,
  net_collateral : Int64,
  verifier : EcdsaCip49Verifier,
) -> Result[(UTxOState, Array[ConwayEvent]), ConwayUtxosPredFailure] {
  let tx_id = compute_tx_id(tx.body)
  let script_hashes : Array[String] = []
  let mut all_passed = true
  let mut fail_reason = ""
  for i = 0; i < plutus_scripts.length(); i = i + 1 {
    let sc = plutus_scripts[i]
    script_hashes.push(sc.script_hash)
    let gas_limit = match lookup_redeemer(tx.witnesses, sc.script_hash) {
      Some(r) => r.ex_units.steps
      None => 1_000_000L
    }
    match eval_script_hook(sc.program, tx.witnesses, gas_limit, verifier) {
      Ok(true) => ()
      Ok(false) => {
        all_passed = false
        fail_reason = "script " + sc.script_hash + " returned false"
        break
      }
      Err(err_msg) => {
        all_passed = false
        fail_reason = "script " + sc.script_hash + " aborted: " + err_msg
        break
      }
    }
  }
  if all_passed != tx.is_phase2_valid {
    return Err(
      ValidationTagMismatch(
        is_valid=tx.is_phase2_valid,
        reason=if all_passed {
          "scripts succeeded on Phase2Invalid tx"
        } else {
          fail_reason
        },
      ),
    )
  }

  let events : Array[ConwayEvent] = []
  if tx.is_phase2_valid {
    // Normal Phase2Valid settlement: remove spend inputs, insert outputs at TxIx = 0..n-1
    let next_utxos : Array[UTxOEntry] = []
    for i = 0; i < utxo_state.utxos.length(); i = i + 1 {
      let e = utxo_state.utxos[i]
      if !tx_in_in_list(tx.body.inputs, e.tx_in) {
        next_utxos.push(e)
      }
    }
    for ix = 0; ix < tx.body.outputs.length(); ix = ix + 1 {
      next_utxos.push({ tx_in: { tx_id, tx_ix: ix }, tx_out: tx.body.outputs[ix] })
    }
    let next_fees = match checked_add_coin(utxo_state.fees, tx.body.fee) {
      Some(f) => f
      None => return Err(CollectErrors(["utxos_fees overflow"]))
    }
    let (ok_don, next_donation) = @ck.donation_accrual_gated(
      true,
      utxo_state.donation,
      tx.body.treasury_donation,
    )
    if !ok_don {
      return Err(CollectErrors(["utxos_donation overflow"]))
    }
    if script_hashes.length() > 0 {
      events.push(SuccessfulPlutusScriptsEvent(script_hashes))
    }
    Ok(
      (
        {
          ..utxo_state,
          utxos: next_utxos,
          fees: next_fees,
          donation: next_donation,
        },
        events,
      ),
    )
  } else {
    // Phase2Invalid collateral settlement (Babbage/Conway exact semantics):
    // - Remove ONLY collateral inputs
    // - Insert collateral return (if present) at exact TxIx = tx.body.outputs.length()
    // - Add net_collateral to utxos.fees via proved `@ck.collateral_conserves_ada`
    // - Gate donation via proved `@ck.donation_accrual_gated(false, ...)` (leaves donation UNCHANGED!)
    // - Leave normal spend inputs, outputs, and gov_state UNCHANGED!
    let next_utxos : Array[UTxOEntry] = []
    for i = 0; i < utxo_state.utxos.length(); i = i + 1 {
      let e = utxo_state.utxos[i]
      if !tx_in_in_list(tx.body.collateral_inputs, e.tx_in) {
        next_utxos.push(e)
      }
    }
    match tx.body.collateral_return {
      Some(ret_out) =>
        next_utxos.push({
          tx_in: { tx_id, tx_ix: tx.body.outputs.length() },
          tx_out: ret_out,
        })
      None => ()
    }
    let next_fees = match (col_in_i64, col_ret_i64) {
      (Some(ci), Some(cr)) => {
        let (ok_col, nf) = @ck.collateral_conserves_ada(ci, cr, utxo_state.fees)
        if ok_col {
          nf
        } else {
          match checked_add_coin(utxo_state.fees, net_collateral) {
            Some(f) => f
            None => return Err(CollectErrors(["utxos_fees collateral overflow"]))
          }
        }
      }
      _ =>
        match checked_add_coin(utxo_state.fees, net_collateral) {
          Some(f) => f
          None => return Err(CollectErrors(["utxos_fees collateral overflow"]))
        }
    }
    let (ok_don, next_donation) = @ck.donation_accrual_gated(
      false,
      utxo_state.donation,
      tx.body.treasury_donation,
    )
    if !ok_don {
      return Err(CollectErrors(["utxos_donation invalid"]))
    }
    if script_hashes.length() > 0 {
      events.push(FailedPlutusScriptsEvent(script_hashes))
    }
    Ok(
      (
        { ..utxo_state, utxos: next_utxos, fees: next_fees, donation: next_donation },
        events,
      ),
    )
  }
}

///|
/// `UTXO` transition (`Utxo.hs`, `CLG-002`..`CLG-005`).
/// Receives **pre-`CERTS` `cert_state`** inside `UtxoEnv` so deregistration deposit refunds
/// are visible during Ada value preservation checks (`CLG-019`).
pub fn apply_utxo(
  env : UtxoEnv,
  utxo_state : UTxOState,
  tx : ConwayTx,
  plutus_scripts : Array[ScriptRef],
  verifier : EcdsaCip49Verifier,
) -> Result[(UTxOState, Array[ConwayEvent]), ConwayUtxoPredFailure] {
  let body = tx.body
  let pp = env.pp

  // 1. Non-empty spend inputs
  if body.inputs.length() == 0 {
    return Err(InputSetEmptyUTxO)
  }

  // 2. Disjoint spend & reference inputs (BabbageNonDisjointRefInputs)
  let non_disjoint : Array[TxIn] = []
  for i = 0; i < body.reference_inputs.length(); i = i + 1 {
    if tx_in_in_list(body.inputs, body.reference_inputs[i]) {
      non_disjoint.push(body.reference_inputs[i])
    }
  }
  if non_disjoint.length() > 0 {
    return Err(BabbageNonDisjointRefInputs(non_disjoint))
  }

  // 3. Validity interval
  match body.validity_start {
    Some(s) =>
      if env.slot < s {
        return Err(
          OutsideValidityIntervalUTxO(
            slot=env.slot,
            start=body.validity_start,
            end=body.validity_end,
          ),
        )
      }
    None => ()
  }
  match body.validity_end {
    Some(e) =>
      if env.slot >= e {
        return Err(
          OutsideValidityIntervalUTxO(
            slot=env.slot,
            start=body.validity_start,
            end=body.validity_end,
          ),
        )
      }
    None => ()
  }

  // 4. All spend, reference, and collateral inputs exist in UTxO
  let bad_ins : Array[TxIn] = []
  for i = 0; i < body.inputs.length(); i = i + 1 {
    if lookup_utxo(utxo_state.utxos, body.inputs[i]) is None {
      bad_ins.push(body.inputs[i])
    }
  }
  for i = 0; i < body.reference_inputs.length(); i = i + 1 {
    if lookup_utxo(utxo_state.utxos, body.reference_inputs[i]) is None {
      bad_ins.push(body.reference_inputs[i])
    }
  }
  for i = 0; i < body.collateral_inputs.length(); i = i + 1 {
    if lookup_utxo(utxo_state.utxos, body.collateral_inputs[i]) is None {
      bad_ins.push(body.collateral_inputs[i])
    }
  }
  if bad_ins.length() > 0 {
    return Err(BadInputsUTxO(bad_ins))
  }

  // 5. Max transaction size
  let actual_size = tx_serialized_size(tx)
  if actual_size > pp.max_tx_size {
    return Err(MaxTxSizeUTxO(actual=actual_size, max=pp.max_tx_size))
  }

  // 6. Network checks
  match body.network_id {
    Some(nid) =>
      if nid != pp.network {
        return Err(WrongNetworkInTxBody(expected=pp.network, actual=nid))
      }
    None => ()
  }
  for i = 0; i < body.outputs.length(); i = i + 1 {
    if body.outputs[i].addr.network != pp.network {
      return Err(
        WrongNetwork(expected=pp.network, actual=body.outputs[i].addr.network),
      )
    }
  }
  match body.collateral_return {
    Some(co) =>
      if co.addr.network != pp.network {
        return Err(WrongNetwork(expected=pp.network, actual=co.addr.network))
      }
    None => ()
  }
  for i = 0; i < body.withdrawals.length(); i = i + 1 {
    if body.withdrawals[i].0.network != pp.network {
      return Err(
        WrongNetworkWithdrawal(
          expected=pp.network,
          actual=body.withdrawals[i].0.network,
        ),
      )
    }
  }

  // 7. Output value positivity, max output size, and min-UTxO lovelace
  for i = 0; i < body.outputs.length(); i = i + 1 {
    let out = body.outputs[i]
    if out.value.coin < 0L || !out.value.assets.is_all_positive() {
      return Err(ValueNotConservedUTxO(detail="negative output coin or non-positive asset"))
    }
    let osize = tx_out_serialized_size(out)
    if osize > pp.max_val_size {
      return Err(
        OutputTooBigUTxO(output_ix=i, actual_size=osize, max_size=pp.max_val_size),
      )
    }
    match min_utxo_coin(pp, out) {
      None => return Err(ValueNotConservedUTxO(detail="min_utxo_coin overflow"))
      Some(min_c) =>
        if out.value.coin < min_c {
          return Err(
            BabbageOutputTooSmallUTxO(
              output_ix=i,
              min_coin=min_c,
              actual_coin=out.value.coin,
            ),
          )
        }
    }
  }
  match body.collateral_return {
    Some(co) => {
      if co.value.coin < 0L || !co.value.assets.is_all_positive() {
        return Err(
          ValueNotConservedUTxO(detail="negative collateral return coin or asset"),
        )
      }
      let osize = tx_out_serialized_size(co)
      if osize > pp.max_val_size {
        return Err(
          OutputTooBigUTxO(
            output_ix=body.outputs.length(),
            actual_size=osize,
            max_size=pp.max_val_size,
          ),
        )
      }
      match min_utxo_coin(pp, co) {
        None => return Err(ValueNotConservedUTxO(detail="collateral min_utxo overflow"))
        Some(min_c) =>
          if co.value.coin < min_c {
            return Err(
              BabbageOutputTooSmallUTxO(
                output_ix=body.outputs.length(),
                min_coin=min_c,
                actual_coin=co.value.coin,
              ),
            )
          }
      }
    }
    None => ()
  }

  // 8. ExUnits cap
  let tx_ex = match sum_tx_ex_units(tx) {
    Some(eu) => eu
    None =>
      return Err(
        ExUnitsTooBigUTxO(actual=ExUnits::zero(), max=pp.max_tx_ex_units),
      )
  }
  if !tx_ex.le(pp.max_tx_ex_units) {
    return Err(ExUnitsTooBigUTxO(actual=tx_ex, max=pp.max_tx_ex_units))
  }

  // 9. Min fee (base + ExUnits + tiered reference-script bytes)
  if body.fee < 0L || body.treasury_donation < 0L {
    return Err(ValueNotConservedUTxO(detail="negative fee or treasury donation"))
  }
  let ref_script_bytes = collect_ref_scripts_size(utxo_state.utxos, tx)
  let min_fee = match calc_min_fee(pp, tx, ref_script_bytes) {
    Some(f) => f
    None => return Err(ValueNotConservedUTxO(detail="min_fee overflow"))
  }
  if body.fee < min_fee {
    return Err(FeeTooSmallUTxO(min_fee=min_fee, supplied=body.fee))
  }

  // 10. Widened 128-bit Ada value preservation & proved `@ck.conway_value_conserved` kernel (CLG-003, CLG-024)
  let mut in_sum_u128 = U128::zero()
  let mut withdraw_u128 = U128::zero()
  let mut out_sum_u128 = U128::zero()
  let asset_balance = WideMultiAsset::empty()

  // Spend inputs (deduplicated defensively so duplicate inputs cannot double-spend!)
  let seen_ins : Array[TxIn] = []
  for i = 0; i < body.inputs.length(); i = i + 1 {
    let ti = body.inputs[i]
    if tx_in_in_list(seen_ins, ti) {
      return Err(BadInputsUTxO([ti]))
    }
    seen_ins.push(ti)
    let out = match lookup_utxo(utxo_state.utxos, ti) {
      Some(o) => o
      None => return Err(BadInputsUTxO([ti]))
    }
    match U128::from_nonneg_i64(out.value.coin) {
      Some(c) =>
        match in_sum_u128.checked_add(c) {
          Some(s) => in_sum_u128 = s
          None => return Err(ValueNotConservedUTxO(detail="consumed_coin overflow"))
        }
      None => return Err(ValueNotConservedUTxO(detail="negative input coin"))
    }
    if !asset_balance.add_multi_asset(out.value.assets, false) {
      return Err(ValueNotConservedUTxO(detail="input asset overflow"))
    }
  }
  // Mint (positive adds to consumed/available, negative burns)
  if !asset_balance.add_multi_asset(body.mint, false) {
    return Err(ValueNotConservedUTxO(detail="mint asset overflow"))
  }
  // Withdrawals
  for i = 0; i < body.withdrawals.length(); i = i + 1 {
    let w = body.withdrawals[i].1
    match U128::from_nonneg_i64(w) {
      Some(c) =>
        match withdraw_u128.checked_add(c) {
          Some(s) => withdraw_u128 = s
          None => return Err(ValueNotConservedUTxO(detail="withdrawal sum overflow"))
        }
      None => return Err(ValueNotConservedUTxO(detail="negative withdrawal"))
    }
  }
  // Stored deposits & refunds evaluated against PRE-CERTS CertState!
  let (deposits_u128, refunds_u128) = match
    compute_tx_deposits_and_refunds(pp, env.pre_cert_state, body) {
    Some(pair) => pair
    None => return Err(ValueNotConservedUTxO(detail="deposit/refund overflow or negative"))
  }

  // Produced: outputs + fee + deposits + donation
  for i = 0; i < body.outputs.length(); i = i + 1 {
    let out = body.outputs[i]
    match U128::from_nonneg_i64(out.value.coin) {
      Some(c) =>
        match out_sum_u128.checked_add(c) {
          Some(s) => out_sum_u128 = s
          None => return Err(ValueNotConservedUTxO(detail="produced_coin overflow"))
        }
      None => return Err(ValueNotConservedUTxO(detail="negative output coin"))
    }
    if !asset_balance.add_multi_asset(out.value.assets, true) {
      return Err(ValueNotConservedUTxO(detail="output asset overflow"))
    }
  }
  let consumed_coin = match in_sum_u128.checked_add(refunds_u128) {
    Some(c1) =>
      match c1.checked_add(withdraw_u128) {
        Some(c2) => c2
        None => return Err(ValueNotConservedUTxO(detail="consumed_coin overflow"))
      }
    None => return Err(ValueNotConservedUTxO(detail="refund sum overflow"))
  }
  let produced_coin = match
    out_sum_u128.checked_add(U128::from_u64(body.fee.reinterpret_as_uint64())) {
    Some(p1) =>
      match p1.checked_add(deposits_u128) {
        Some(p2) =>
          match
            p2.checked_add(
              U128::from_u64(body.treasury_donation.reinterpret_as_uint64()),
            ) {
            Some(p3) => p3
            None => return Err(ValueNotConservedUTxO(detail="produced_coin overflow"))
          }
        None => return Err(ValueNotConservedUTxO(detail="produced_coin overflow"))
      }
    None => return Err(ValueNotConservedUTxO(detail="produced_coin overflow"))
  }
  // Direct call to formally proved `@ck.conway_value_conserved` whenever totals fit in Int64,
  // preserving widened U128 conservation when legitimate multi-input totals exceed 2^63 - 1.
  let ada_conserved = match
    (
      in_sum_u128.to_nonneg_i64(),
      refunds_u128.to_nonneg_i64(),
      withdraw_u128.to_nonneg_i64(),
      out_sum_u128.to_nonneg_i64(),
      deposits_u128.to_nonneg_i64(),
      consumed_coin.to_nonneg_i64(),
      produced_coin.to_nonneg_i64(),
    ) {
    (
      Some(in_i),
      Some(ref_i),
      Some(wd_i),
      Some(out_i),
      Some(dep_i),
      Some(_),
      Some(_),
    ) =>
      @ck.conway_value_conserved(
        in_i,
        ref_i,
        wd_i,
        out_i,
        body.fee,
        dep_i,
        body.treasury_donation,
      )
    _ => consumed_coin == produced_coin
  }
  if !ada_conserved {
    return Err(
      ValueNotConservedUTxO(
        detail="Ada conservation mismatch: consumed != produced",
      ),
    )
  }
  if !asset_balance.is_all_zero() {
    return Err(
      ValueNotConservedUTxO(detail="MultiAsset conservation mismatch"),
    )
  }

  // 11. Collateral validation whenever Plutus scripts execute or Phase2Invalid is flagged
  let needs_collateral = plutus_scripts.length() > 0 || !tx.is_phase2_valid
  let mut net_collateral_i64 = 0L
  let mut col_in_i64 : Int64? = None
  let mut col_ret_i64 : Int64? = None
  if needs_collateral {
    if body.collateral_inputs.length() == 0 {
      return Err(NoCollateralInputs)
    }
    if body.collateral_inputs.length() > pp.max_collateral_inputs {
      return Err(
        TooManyCollateralInputs(
          actual=body.collateral_inputs.length(),
          max=pp.max_collateral_inputs,
        ),
      )
    }
    let script_locked_col : Array[TxIn] = []
    let mut col_in_coin = U128::zero()
    let col_assets = WideMultiAsset::empty()
    let seen_col : Array[TxIn] = []
    for i = 0; i < body.collateral_inputs.length(); i = i + 1 {
      let ci = body.collateral_inputs[i]
      if tx_in_in_list(seen_col, ci) {
        return Err(BadInputsUTxO([ci]))
      }
      seen_col.push(ci)
      let cout = match lookup_utxo(utxo_state.utxos, ci) {
        Some(o) => o
        None => return Err(BadInputsUTxO([ci]))
      }
      if cout.addr.payment_cred.is_script() {
        script_locked_col.push(ci)
      }
      match U128::from_nonneg_i64(cout.value.coin) {
        Some(c) =>
          match col_in_coin.checked_add(c) {
            Some(s) => col_in_coin = s
            None => return Err(InsufficientCollateral(net_collateral=0L, required_min=body.fee))
          }
        None => return Err(InsufficientCollateral(net_collateral=0L, required_min=body.fee))
      }
      if !col_assets.add_multi_asset(cout.value.assets, false) {
        return Err(CollateralContainsNonADA("collateral input asset overflow"))
      }
    }
    if script_locked_col.length() > 0 {
      return Err(ScriptsNotPaidUTxO(script_locked_col))
    }
    let col_ret_coin = match body.collateral_return {
      None => U128::zero()
      Some(ret_out) => {
        if !col_assets.add_multi_asset(ret_out.value.assets, true) {
          return Err(CollateralContainsNonADA("collateral return asset overflow"))
        }
        match U128::from_nonneg_i64(ret_out.value.coin) {
          Some(c) => c
          None => return Err(InsufficientCollateral(net_collateral=0L, required_min=body.fee))
        }
      }
    }
    // Net collateral MUST be strictly Ada-only (collateral return may restore tokens from inputs!)
    if !col_assets.is_all_zero() {
      return Err(
        CollateralContainsNonADA("net collateral contains non-ADA native tokens"),
      )
    }
    col_in_i64 = col_in_coin.to_nonneg_i64()
    col_ret_i64 = col_ret_coin.to_nonneg_i64()
    let net_col_u128 = match col_in_coin.checked_sub(col_ret_coin) {
      Some(d) => d
      None => return Err(InsufficientCollateral(net_collateral=0L, required_min=body.fee))
    }
    net_collateral_i64 = match net_col_u128.to_nonneg_i64() {
      Some(v) => v
      None => return Err(InsufficientCollateral(net_collateral=0L, required_min=body.fee))
    }
    match body.total_collateral {
      Some(decl) =>
        if decl != net_collateral_i64 {
          return Err(
            IncorrectTotalCollateralField(
              declared=decl,
              actual=net_collateral_i64,
            ),
          )
        }
      None => ()
    }
    let fee_u64 = body.fee.reinterpret_as_uint64()
    let col_ok = if col_in_coin.hi == 0UL &&
      col_ret_coin.hi == 0UL &&
      pp.collateral_percentage < 4294967296UL {
      @ck.conway_collateral_sufficient(
        col_in_coin.lo,
        col_ret_coin.lo,
        fee_u64,
        pp.collateral_percentage,
      )
    } else {
      collateral_meets_percentage(
        net_collateral_i64.reinterpret_as_uint64(),
        fee_u64,
        pp.collateral_percentage,
      )
    }
    if !col_ok {
      let req_min = match mul_div_ceil_u64(fee_u64, pp.collateral_percentage, 100UL) {
        Some(v) => v.reinterpret_as_int64()
        None => body.fee
      }
      return Err(
        InsufficientCollateral(
          net_collateral=net_collateral_i64,
          required_min=req_min,
        ),
      )
    }
  }

  // 12. Delegate to UTXOS
  match
    apply_utxos(
      utxo_state,
      tx,
      plutus_scripts,
      col_in_i64,
      col_ret_i64,
      net_collateral_i64,
      verifier,
    ) {
    Ok(res) => Ok(res)
    Err(e) => Err(UtxosFailure(e))
  }
}

///|
/// `UTXOW` transition (`Utxow.hs`, `CLG-006`):
/// Validates VKey witnesses (with real Ed25519 verification when keys/sigs are attached),
/// native/Plutus script witnesses, auxiliary data hash, required/supplemental datums,
/// redeemers, and `ScriptIntegrityHash` before delegating to `UTXO`.
pub fn apply_utxow(
  env : UtxoEnv,
  utxo_state : UTxOState,
  tx : ConwayTx,
  verifier : EcdsaCip49Verifier,
) -> Result[(UTxOState, Array[ConwayEvent]), ConwayUtxowPredFailure] {
  let body = tx.body
  let wits = tx.witnesses
  let tx_id = compute_tx_id(body)
  let tx_id_bytes = @utf8.encode(tx_id)

  // 1. Auxiliary data / metadata hash check
  match (tx.aux_data, body.aux_data_hash) {
    (None, None) => ()
    (None, Some(h)) => return Err(MissingTxMetadata(h))
    (Some(aux), None) =>
      return Err(MissingTxBodyMetadataHash(compute_aux_data_hash(aux)))
    (Some(aux), Some(h)) => {
      let actual = compute_aux_data_hash(aux)
      if actual != h {
        return Err(ConflictingMetadataHash(expected=actual, actual=h))
      }
    }
  }

  // 2. Cryptographic Ed25519 VKey witness validation when pubkey/sig are attached
  let invalid_wits : Array[String] = []
  for i = 0; i < wits.vkey_witnesses.length(); i = i + 1 {
    let vw = wits.vkey_witnesses[i]
    match (vw.ed25519_pubkey, vw.ed25519_sig) {
      (Some(pk), Some(sig)) =>
        match @cexec.ed25519_verify_strict(pk, tx_id_bytes, sig) {
          Ok(_) => ()
          Err(_) => invalid_wits.push(vw.key_hash)
        }
      (Some(_), None) | (None, Some(_)) => invalid_wits.push(vw.key_hash)
      (None, None) => ()
    }
  }
  if invalid_wits.length() > 0 {
    return Err(InvalidWitnessesUTXOW(invalid_wits))
  }

  // 3. Required VKey witnesses
  let req_keys : Array[String] = []
  for i = 0; i < body.inputs.length(); i = i + 1 {
    match lookup_utxo(utxo_state.utxos, body.inputs[i]) {
      Some(out) =>
        match out.addr.payment_cred {
          KeyHash(kh) => if !str_in_list(req_keys, kh) { req_keys.push(kh) }
          ScriptHash(_) => ()
        }
      None => ()
    }
  }
  for i = 0; i < body.collateral_inputs.length(); i = i + 1 {
    match lookup_utxo(utxo_state.utxos, body.collateral_inputs[i]) {
      Some(out) =>
        match out.addr.payment_cred {
          KeyHash(kh) => if !str_in_list(req_keys, kh) { req_keys.push(kh) }
          ScriptHash(_) => ()
        }
      None => ()
    }
  }
  for i = 0; i < body.req_signer_hashes.length(); i = i + 1 {
    let kh = body.req_signer_hashes[i]
    if !str_in_list(req_keys, kh) {
      req_keys.push(kh)
    }
  }
  for i = 0; i < body.withdrawals.length(); i = i + 1 {
    match body.withdrawals[i].0.cred {
      KeyHash(kh) => if !str_in_list(req_keys, kh) { req_keys.push(kh) }
      ScriptHash(_) => ()
    }
  }
  let missing_keys : Array[String] = []
  for i = 0; i < req_keys.length(); i = i + 1 {
    if !witness_has_key_hash(wits, req_keys[i]) {
      missing_keys.push(req_keys[i])
    }
  }
  if missing_keys.length() > 0 {
    return Err(MissingVKeyWitnessesUTXOW(missing_keys))
  }

  // 4. Required scripts, datums, and redeemers for script-locked inputs and minting policies
  let req_script_hashes : Array[String] = []
  let req_datum_hashes : Array[String] = []
  let missing_scripts : Array[String] = []
  let unspendable_no_datum : Array[TxIn] = []
  let native_scripts : Array[ScriptRef] = []
  let plutus_scripts : Array[ScriptRef] = []

  for i = 0; i < body.inputs.length(); i = i + 1 {
    let ti = body.inputs[i]
    match lookup_utxo(utxo_state.utxos, ti) {
      Some(out) =>
        match out.addr.payment_cred {
          ScriptHash(sh) => {
            if !str_in_list(req_script_hashes, sh) {
              req_script_hashes.push(sh)
            }
            match resolve_script_by_hash(utxo_state.utxos, tx, sh) {
              None =>
                if !str_in_list(missing_scripts, sh) {
                  missing_scripts.push(sh)
                }
              Some(sc) =>
                match sc.kind {
                  NativeScript => native_scripts.push(sc)
                  PlutusV3 => {
                    plutus_scripts.push(sc)
                    match out.datum {
                      NoDatum => unspendable_no_datum.push(ti)
                      DatumHash(dh) =>
                        if !str_in_list(req_datum_hashes, dh) {
                          req_datum_hashes.push(dh)
                        }
                      InlineDatum(_) => ()
                    }
                  }
                }
            }
          }
          KeyHash(_) => ()
        }
      None => ()
    }
  }
  // Minting policies require corresponding script witnesses
  for i = 0; i < body.mint.entries.length(); i = i + 1 {
    let pid = body.mint.entries[i].0.policy_id
    if !str_in_list(req_script_hashes, pid) {
      req_script_hashes.push(pid)
      match resolve_script_by_hash(utxo_state.utxos, tx, pid) {
        None => missing_scripts.push(pid)
        Some(sc) =>
          match sc.kind {
            NativeScript => native_scripts.push(sc)
            PlutusV3 => plutus_scripts.push(sc)
          }
      }
    }
  }
  if missing_scripts.length() > 0 {
    return Err(MissingScriptWitnessesUTXOW(missing_scripts))
  }
  if unspendable_no_datum.length() > 0 {
    return Err(UnspendableUTxONoDatumHash(unspendable_no_datum))
  }

  // Check for extraneous script witnesses (witness scripts never needed)
  let extra_scripts : Array[String] = []
  for i = 0; i < wits.scripts.length(); i = i + 1 {
    let sh = wits.scripts[i].script_hash
    if !str_in_list(req_script_hashes, sh) {
      extra_scripts.push(sh)
    }
  }
  if extra_scripts.length() > 0 {
    return Err(ExtraneousScriptWitnessesUTXOW(extra_scripts))
  }

  // Check required and supplemental datums
  let provided_datum_hashes : Array[String] = []
  for i = 0; i < wits.datums.length(); i = i + 1 {
    provided_datum_hashes.push(wits.datums[i].0)
  }
  let missing_datums : Array[String] = []
  for i = 0; i < req_datum_hashes.length(); i = i + 1 {
    if !str_in_list(provided_datum_hashes, req_datum_hashes[i]) {
      missing_datums.push(req_datum_hashes[i])
    }
  }
  if missing_datums.length() > 0 {
    return Err(MissingRequiredDatums(missing_datums))
  }
  let allowed_supp_datums : Array[String] = []
  for i = 0; i < req_datum_hashes.length(); i = i + 1 {
    allowed_supp_datums.push(req_datum_hashes[i])
  }
  for i = 0; i < body.outputs.length(); i = i + 1 {
    match body.outputs[i].datum {
      DatumHash(dh) =>
        if !str_in_list(allowed_supp_datums, dh) {
          allowed_supp_datums.push(dh)
        }
      _ => ()
    }
  }
  let bad_supp : Array[String] = []
  for i = 0; i < provided_datum_hashes.length(); i = i + 1 {
    if !str_in_list(allowed_supp_datums, provided_datum_hashes[i]) {
      bad_supp.push(provided_datum_hashes[i])
    }
  }
  if bad_supp.length() > 0 {
    return Err(NotAllowedSupplementalDatums(bad_supp))
  }

  // Check required & extra redeemers for Plutus scripts
  let plutus_hashes : Array[String] = []
  for i = 0; i < plutus_scripts.length(); i = i + 1 {
    if !str_in_list(plutus_hashes, plutus_scripts[i].script_hash) {
      plutus_hashes.push(plutus_scripts[i].script_hash)
    }
  }
  let missing_reds : Array[String] = []
  for i = 0; i < plutus_hashes.length(); i = i + 1 {
    if lookup_redeemer(wits, plutus_hashes[i]) is None {
      missing_reds.push(plutus_hashes[i])
    }
  }
  if missing_reds.length() > 0 {
    return Err(MissingRedeemers(missing_reds))
  }
  let extra_reds : Array[String] = []
  for i = 0; i < wits.redeemers.length(); i = i + 1 {
    if !str_in_list(plutus_hashes, wits.redeemers[i].script_hash) {
      extra_reds.push(wits.redeemers[i].script_hash)
    }
  }
  if extra_reds.length() > 0 {
    return Err(ExtraRedeemers(extra_reds))
  }

  // 5. Script integrity hash / PPView hash check
  let expected_sih = compute_script_integrity_hash(wits)
  if body.script_integrity_hash != expected_sih {
    return Err(
      ScriptIntegrityHashMismatch(
        expected=expected_sih,
        actual=body.script_integrity_hash,
      ),
    )
  }

  // 6. Phase-1 Native script validation
  let failed_native : Array[String] = []
  for i = 0; i < native_scripts.length(); i = i + 1 {
    match eval_script_hook(native_scripts[i].program, wits, 0L, verifier) {
      Ok(true) => ()
      _ => failed_native.push(native_scripts[i].script_hash)
    }
  }
  if failed_native.length() > 0 {
    return Err(ScriptWitnessNotValidatingUTXOW(failed_native))
  }

  // 7. Delegate to UTXO
  match apply_utxo(env, utxo_state, tx, plutus_scripts, verifier) {
    Ok(res) => Ok(res)
    Err(e) => Err(UtxoFailure(e))
  }
}
