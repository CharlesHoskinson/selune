///|
/// Shared `LedgerProfile` interface plus both `UtxoProfile` and `AccountProfile`
/// implementations (`SCR-038`) and the exact 6-slot `QuintFixtureProfile`
/// corresponding to `verification/ledger/crypto_concurrency.qnt`.

///|
/// Deterministic ledger transition interface implemented by each ledger profile
/// (`SCR-038`). Both `UtxoProfile` and `AccountProfile` plug into the exact same
/// `Coordinator`, `serial_reference_fold`, `replay_schedule`, and `BlockWriter`.
pub(open) trait LedgerProfile {
  profile_id(Self) -> String
  evaluate_tx(Self, CheckedTx, SnapshotHost) -> TxEvalResult
}

///|
/// Evaluates a checked transaction against `base_store` through `SnapshotHost`,
/// enforcing declared writes, absence versions, and reuse eligibility (`SCR-027`).
fn[P : LedgerProfile] evaluate_checked_tx(
  profile : P,
  tx : CheckedTx,
  base_store : StateStore,
) -> (TxEffect, Array[(String, Int64)], ReuseEligibility) {
  let host = SnapshotHost::new(
    base_store,
    tx.declared_reads(),
    tx.declared_writes(),
  )
  let raw_res = profile.evaluate_tx(tx, host)
  let eligibility = host.check_reuse_eligibility(tx)
  if host.had_undeclared_write() {
    let key_msg = match host.undeclared_write_key() {
      Some(k) => "undeclared_write:" + k
      None => "undeclared_write"
    }
    let effect : TxEffect = {
      outcome: ProtocolOutcome::UndeclaredWrite,
      error_code: ProtocolOutcome::UndeclaredWrite.to_error_code(),
      gas: raw_res.gas,
      result_bytes: @utf8.encode(key_msg),
      step_charges: raw_res.step_charges,
      writes: [],
    }
    return (effect, host.snapshot_versions(), eligibility)
  }
  let writes = match raw_res.outcome {
    ProtocolOutcome::Applied => host.finalize_writes()
    _ => []
  }
  let effect : TxEffect = {
    outcome: raw_res.outcome,
    error_code: raw_res.outcome.to_error_code(),
    gas: raw_res.gas,
    result_bytes: raw_res.result_bytes,
    step_charges: raw_res.step_charges,
    writes,
  }
  (effect, host.snapshot_versions(), eligibility)
}

///|
/// Pure deterministic ASCII decimal integer parser for portable ledger state.
fn parse_i64_ascii(s : String) -> Int64? {
  if s.length() == 0 {
    return None
  }
  let bytes = @utf8.encode(s)
  let mut idx = 0
  let mut neg = false
  if bytes[0] == b'-' {
    neg = true
    idx = 1
    if bytes.length() == 1 {
      return None
    }
  }
  let mut acc = 0L
  while idx < bytes.length() {
    let b = bytes[idx].to_int()
    if b < 48 || b > 57 {
      return None
    }
    acc = acc * 10L + (b - 48).to_int64()
    idx = idx + 1
  }
  Some(if neg { -acc } else { acc })
}

///|
fn bytes_to_ascii(b : Bytes) -> String {
  let sb = StringBuilder(capacity=b.length())
  for i = 0; i < b.length(); i = i + 1 {
    sb.write_char(Int::unsafe_to_char(b[i].to_int() & 0xFF))
  }
  sb.to_string()
}

///|
fn split_ascii(s : String, sep : Char) -> Array[String] {
  let out : Array[String] = []
  let mut cur = StringBuilder(capacity=s.length())
  for ch in s {
    if ch == sep {
      out.push(cur.to_string())
      cur = StringBuilder(capacity=16)
    } else {
      cur.write_char(ch)
    }
  }
  out.push(cur.to_string())
  out
}

///|
/// Meters base gas + per-step VM charges against `tx_gas_limit` (`SCR-029`).
fn meter_steps(
  base_gas : Int64,
  step_charges : Array[Int64],
  tx_gas_limit : Int64,
) -> (Bool, Int64, Array[Int64]) {
  let recorded : Array[Int64] = []
  if base_gas > tx_gas_limit {
    recorded.push(base_gas)
    return (false, tx_gas_limit, recorded)
  }
  let mut total = base_gas
  recorded.push(base_gas)
  for step in step_charges {
    if step < 0L {
      return (false, total, recorded)
    }
    recorded.push(step)
    if total + step > tx_gas_limit {
      return (false, tx_gas_limit, recorded)
    }
    total = total + step
  }
  (true, total, recorded)
}

///|
fn suite_state_key(suite : @ct.CryptoSuite) -> String {
  "sys:suite_min_height:" + suite.wire_tag().to_string()
}

///|
fn check_state_suite_activation(
  tx : CheckedTx,
  host : SnapshotHost,
) -> Bool {
  let sk = suite_state_key(tx.suite())
  match host.read_point(sk) {
    None => true
    Some(raw) =>
      match parse_i64_ascii(bytes_to_ascii(raw)) {
        Some(min_h) => tx.block_height() >= min_h
        None => false
      }
  }
}

///|
/// ============================================================================
/// Profile 1: UTXO Ledger Profile (`SCR-038`)
/// ============================================================================
#derive(Eq, Debug)
pub(all) struct UtxoProfile {
  version : Int
}

///|
pub fn UtxoProfile::new() -> UtxoProfile {
  { version: 1 }
}

///|
pub fn utxo_key(utxo_id : String) -> String {
  "utxo:" + utxo_id
}

///|
pub fn utxo_auth_key(owner : String) -> String {
  "auth:" + owner
}

///|
pub fn encode_utxo_value(owner : String, amount : Int64) -> Bytes {
  @utf8.encode(owner + "|" + amount.to_string())
}

///|
pub fn decode_utxo_value(raw : Bytes) -> (String, Int64)? {
  let parts = split_ascii(bytes_to_ascii(raw), '|')
  if parts.length() != 2 {
    return None
  }
  match parse_i64_ascii(parts[1]) {
    Some(amt) => Some((parts[0], amt))
    None => None
  }
}

///|
pub fn make_utxo_raw_tx(
  tx_id : String,
  slot : Int,
  ctx : PrecheckContext,
  suite : @ct.CryptoSuite,
  sender : String,
  auth_key_id : String,
  tx_gas_limit : Int64,
  work_units : Int64,
  utxo_tx : UtxoTx,
  state_dependent_auth? : Bool = false,
  auth_dependency_keys? : Array[String] = [],
) -> RawTx {
  let reads : Array[String] = []
  let writes : Array[String] = []
  if state_dependent_auth {
    for k in auth_dependency_keys {
      reads.push(k)
    }
  }
  if utxo_tx.require_state_suite_check {
    reads.push(suite_state_key(suite))
  }
  for inp in utxo_tx.inputs {
    let k = utxo_key(inp)
    reads.push(k)
    writes.push(k)
  }
  for out in utxo_tx.outputs {
    let k = utxo_key(out.utxo_id)
    reads.push(k)
    writes.push(k)
  }
  for abs_k in utxo_tx.require_absent_keys {
    reads.push(abs_k)
  }
  match utxo_tx.blind_write_key {
    Some(bk) => writes.push(bk)
    None => ()
  }
  let sb = StringBuilder(capacity=64)
  sb.write_string("utxo:")
  sb.write_string(tx_id)
  sb.write_string(":sender=")
  sb.write_string(sender)
  sb.write_string(":fee=")
  sb.write_string(utxo_tx.fee.to_string())
  for inp in utxo_tx.inputs {
    sb.write_string(":in=")
    sb.write_string(inp)
  }
  for out in utxo_tx.outputs {
    sb.write_string(":out=")
    sb.write_string(out.utxo_id)
    sb.write_string("/")
    sb.write_string(out.owner)
    sb.write_string("/")
    sb.write_string(out.amount.to_string())
  }
  let payload_bytes = @utf8.encode(sb.to_string())
  let sig = compute_tx_signature_tag(
    ctx.profile_id,
    ctx.verifier_id,
    ctx.parent_root,
    sender,
    auth_key_id,
    suite,
    payload_bytes,
  )
  let uses_range_or_global = utxo_tx.read_range_prefix != None ||
    utxo_tx.read_rolling_root
  {
    tx_id,
    slot,
    profile_id: ctx.profile_id,
    verifier_id: ctx.verifier_id,
    parent_root: ctx.parent_root,
    suite,
    payload_bytes,
    sender,
    auth_key_id,
    signature_hex: sig,
    tx_gas_limit,
    declared_reads: reads,
    declared_writes: writes,
    uses_range_or_global_read: uses_range_or_global,
    state_dependent_auth,
    auth_dependency_keys,
    work_units,
    payload: TxPayload::Utxo(utxo_tx),
  }
}

///|
pub impl LedgerProfile for UtxoProfile with profile_id(_self) {
  "utxo-v1"
}

///|
pub impl LedgerProfile for UtxoProfile with evaluate_tx(_self, tx, host) {
  let u = match tx.payload() {
    TxPayload::Utxo(u) => u
    _ =>
      return {
        outcome: ProtocolOutcome::InvalidTransaction,
        gas: 1L,
        result_bytes: @utf8.encode("expected_utxo_payload"),
        step_charges: [1L],
      }
  }
  let (gas_ok, total_gas, steps) = meter_steps(
    u.base_gas,
    u.step_gas_charges,
    tx.tx_gas_limit(),
  )
  if !gas_ok {
    return {
      outcome: ProtocolOutcome::OutOfGas,
      gas: total_gas,
      result_bytes: @utf8.encode("tx_out_of_gas"),
      step_charges: steps,
    }
  }
  if u.require_state_suite_check {
    if !check_state_suite_activation(tx, host) {
      return {
        outcome: ProtocolOutcome::BadAuthorization,
        gas: total_gas,
        result_bytes: @utf8.encode("suite_not_active_in_state"),
        step_charges: steps,
      }
    }
  }
  if tx.state_dependent_auth() {
    let ak = utxo_auth_key(tx.sender())
    match host.read_point(ak) {
      Some(active_key_bytes) =>
        if bytes_to_ascii(active_key_bytes) != tx.auth_key_id() {
          return {
            outcome: ProtocolOutcome::BadAuthorization,
            gas: total_gas,
            result_bytes: @utf8.encode("rotated_utxo_key"),
            step_charges: steps,
          }
        }
      None => ()
    }
  }
  match u.read_range_prefix {
    Some(pref) => {
      let _ = host.read_range(pref)
    }
    None => ()
  }
  if u.read_rolling_root {
    let _ = host.read_rolling_root()
  }
  for abs_k in u.require_absent_keys {
    let (present, _, _) = host.read_cell_info(abs_k)
    if present {
      return {
        outcome: ProtocolOutcome::ExpectedAbsent,
        gas: total_gas,
        result_bytes: @utf8.encode("expected_absent:" + abs_k),
        step_charges: steps,
      }
    }
  }
  if u.fee < 0L {
    return {
      outcome: ProtocolOutcome::InvalidTransaction,
      gas: total_gas,
      result_bytes: @utf8.encode("negative_fee"),
      step_charges: steps,
    }
  }
  // Check duplicate input IDs inside the same tx
  let seen_inputs : Map[String, Bool] = Map([])
  let mut total_in = 0L
  for inp in u.inputs {
    if seen_inputs.contains(inp) {
      return {
        outcome: ProtocolOutcome::DoubleSpend,
        gas: total_gas,
        result_bytes: @utf8.encode("duplicate_input:" + inp),
        step_charges: steps,
      }
    }
    seen_inputs[inp] = true
    let (present, raw, ver) = host.read_cell_info(utxo_key(inp))
    if !present {
      let outc = if ver > 0L {
        ProtocolOutcome::DoubleSpend
      } else {
        ProtocolOutcome::MissingInput
      }
      return {
        outcome: outc,
        gas: total_gas,
        result_bytes: @utf8.encode("input_unavailable:" + inp),
        step_charges: steps,
      }
    }
    match decode_utxo_value(raw) {
      None =>
        return {
          outcome: ProtocolOutcome::InvalidTransaction,
          gas: total_gas,
          result_bytes: @utf8.encode("corrupt_utxo:" + inp),
          step_charges: steps,
        }
      Some((owner, amt)) => {
        if owner != tx.sender() {
          return {
            outcome: ProtocolOutcome::BadAuthorization,
            gas: total_gas,
            result_bytes: @utf8.encode("wrong_owner:" + inp),
            step_charges: steps,
          }
        }
        total_in = total_in + amt
      }
    }
  }
  let mut total_out = 0L
  let seen_outputs : Map[String, Bool] = Map([])
  for out in u.outputs {
    if out.amount <= 0L {
      return {
        outcome: ProtocolOutcome::InvalidTransaction,
        gas: total_gas,
        result_bytes: @utf8.encode("non_positive_output"),
        step_charges: steps,
      }
    }
    if seen_outputs.contains(out.utxo_id) {
      return {
        outcome: ProtocolOutcome::ExpectedAbsent,
        gas: total_gas,
        result_bytes: @utf8.encode("duplicate_output:" + out.utxo_id),
        step_charges: steps,
      }
    }
    seen_outputs[out.utxo_id] = true
    let (present, _, _) = host.read_cell_info(utxo_key(out.utxo_id))
    if present && !seen_inputs.contains(out.utxo_id) {
      return {
        outcome: ProtocolOutcome::ExpectedAbsent,
        gas: total_gas,
        result_bytes: @utf8.encode("output_exists:" + out.utxo_id),
        step_charges: steps,
      }
    }
    total_out = total_out + out.amount
  }
  if total_in != total_out + u.fee {
    return {
      outcome: ProtocolOutcome::InsufficientBalance,
      gas: total_gas,
      result_bytes: @utf8.encode("value_conservation_failed"),
      step_charges: steps,
    }
  }
  // Apply deletions and output creations
  for inp in u.inputs {
    if !host.delete_point(utxo_key(inp)) {
      return {
        outcome: ProtocolOutcome::UndeclaredWrite,
        gas: total_gas,
        result_bytes: @utf8.encode("undeclared_delete:" + inp),
        step_charges: steps,
      }
    }
  }
  for out in u.outputs {
    if !host.write_point(
        utxo_key(out.utxo_id),
        encode_utxo_value(out.owner, out.amount),
      ) {
      return {
        outcome: ProtocolOutcome::UndeclaredWrite,
        gas: total_gas,
        result_bytes: @utf8.encode("undeclared_output:" + out.utxo_id),
        step_charges: steps,
      }
    }
  }
  match (u.blind_write_key, u.blind_write_value) {
    (Some(bk), Some(bv)) =>
      if !host.write_point(bk, bv) {
        return {
          outcome: ProtocolOutcome::UndeclaredWrite,
          gas: total_gas,
          result_bytes: @utf8.encode("undeclared_blind_write:" + bk),
          step_charges: steps,
        }
      }
    _ => ()
  }
  match u.extra_undeclared_write {
    Some(bad_key) =>
      if !host.write_point(bad_key, b"illegal") {
        return {
          outcome: ProtocolOutcome::UndeclaredWrite,
          gas: total_gas,
          result_bytes: @utf8.encode("undeclared_write:" + bad_key),
          step_charges: steps,
        }
      }
    None => ()
  }
  {
    outcome: ProtocolOutcome::Applied,
    gas: total_gas,
    result_bytes: @utf8.encode(
      "utxo_ok:in=" +
      total_in.to_string() +
      ":out=" +
      total_out.to_string() +
      ":fee=" +
      u.fee.to_string(),
    ),
    step_charges: steps,
  }
}

///|
/// ============================================================================
/// Profile 2: Account Ledger Profile (`SCR-038`, `SCR-026`, `SCR-027`, `SCR-029`)
/// ============================================================================
#derive(Eq, Debug)
pub(all) struct AccountProfile {
  version : Int
}

///|
pub fn AccountProfile::new() -> AccountProfile {
  { version: 1 }
}

///|
#derive(Eq, Debug)
pub(all) struct AccountRecord {
  balance : Int64
  nonce : Int64
  auth_key_id : String
}

///|
pub fn account_key(addr : String) -> String {
  "acct:" + addr
}

///|
pub fn encode_account_record(rec : AccountRecord) -> Bytes {
  @utf8.encode(
    rec.balance.to_string() +
    "|" +
    rec.nonce.to_string() +
    "|" +
    rec.auth_key_id,
  )
}

///|
pub fn decode_account_record(raw : Bytes) -> AccountRecord? {
  let parts = split_ascii(bytes_to_ascii(raw), '|')
  if parts.length() != 3 {
    return None
  }
  match (parse_i64_ascii(parts[0]), parse_i64_ascii(parts[1])) {
    (Some(balance), Some(nonce)) =>
      Some({ balance, nonce, auth_key_id: parts[2] })
    _ => None
  }
}

///|
pub fn make_account_raw_tx(
  tx_id : String,
  slot : Int,
  ctx : PrecheckContext,
  suite : @ct.CryptoSuite,
  sender : String,
  auth_key_id : String,
  tx_gas_limit : Int64,
  work_units : Int64,
  acct_tx : AccountTx,
  state_dependent_auth? : Bool = true,
  include_auth_dep_keys? : Bool = true,
  include_suite_state_dep? : Bool = false,
) -> RawTx {
  let reads : Array[String] = []
  let writes : Array[String] = []
  let auth_deps : Array[String] = []
  let mut uses_range_or_global = false
  if include_suite_state_dep {
    let sk = suite_state_key(suite)
    reads.push(sk)
    if include_auth_dep_keys {
      auth_deps.push(sk)
    }
  }
  let desc = match acct_tx {
    Transfer(from~, to~, amount~, expected_nonce~, fee~, step_gas_charges=_) => {
      let fk = account_key(from)
      let tk = account_key(to)
      reads.push(fk)
      reads.push(tk)
      writes.push(fk)
      writes.push(tk)
      if include_auth_dep_keys {
        auth_deps.push(fk)
      }
      "xfer:" +
      from +
      "->" +
      to +
      ":" +
      amount.to_string() +
      ":n=" +
      expected_nonce.to_string() +
      ":f=" +
      fee.to_string()
    }
    RotateKey(account~, expected_nonce~, new_key_id~, fee~, gas=_) => {
      let ak = account_key(account)
      reads.push(ak)
      writes.push(ak)
      if include_auth_dep_keys {
        auth_deps.push(ak)
      }
      "rotate:" +
      account +
      ":n=" +
      expected_nonce.to_string() +
      ":new=" +
      new_key_id +
      ":f=" +
      fee.to_string()
    }
    ActivateSuite(suite=s, min_height~, gas=_) => {
      let sk = suite_state_key(s)
      reads.push(sk)
      writes.push(sk)
      if include_auth_dep_keys {
        auth_deps.push(sk)
      }
      "activate_suite:" + s.wire_tag().to_string() + ":" + min_height.to_string()
    }
    MutateSlot(
      key~,
      create_value=_,
      delete_key~,
      expect_absent~,
      blind_write~,
      undeclared_target=_,
      gas=_
    ) => {
      if !blind_write {
        reads.push(key)
      }
      writes.push(key)
      if include_auth_dep_keys && state_dependent_auth {
        auth_deps.push(key)
      }
      "mutate:" +
      key +
      ":del=" +
      delete_key.to_string() +
      ":abs=" +
      expect_absent.to_string() +
      ":blind=" +
      blind_write.to_string()
    }
    GlobalAudit(prefix~, use_rolling_root~, gas=_) => {
      uses_range_or_global = true
      "audit:" + prefix + ":root=" + use_rolling_root.to_string()
    }
  }
  let payload_bytes = @utf8.encode(tx_id + "|" + desc)
  let sig = compute_tx_signature_tag(
    ctx.profile_id,
    ctx.verifier_id,
    ctx.parent_root,
    sender,
    auth_key_id,
    suite,
    payload_bytes,
  )
  {
    tx_id,
    slot,
    profile_id: ctx.profile_id,
    verifier_id: ctx.verifier_id,
    parent_root: ctx.parent_root,
    suite,
    payload_bytes,
    sender,
    auth_key_id,
    signature_hex: sig,
    tx_gas_limit,
    declared_reads: reads,
    declared_writes: writes,
    uses_range_or_global_read: uses_range_or_global,
    state_dependent_auth,
    auth_dependency_keys: auth_deps,
    work_units,
    payload: TxPayload::Account(acct_tx),
  }
}

///|
pub impl LedgerProfile for AccountProfile with profile_id(_self) {
  "account-v1"
}

///|
pub impl LedgerProfile for AccountProfile with evaluate_tx(_self, tx, host) {
  let atx = match tx.payload() {
    TxPayload::Account(a) => a
    _ =>
      return {
        outcome: ProtocolOutcome::InvalidTransaction,
        gas: 1L,
        result_bytes: @utf8.encode("expected_account_payload"),
        step_charges: [1L],
      }
  }
  // If suite activation key was declared as a dependency, check it against block_height
  let sk = suite_state_key(tx.suite())
  for dr in tx.declared_reads() {
    if dr == sk {
      if !check_state_suite_activation(tx, host) {
        return {
          outcome: ProtocolOutcome::BadAuthorization,
          gas: 2L,
          result_bytes: @utf8.encode("suite_activation_blocked"),
          step_charges: [2L],
        }
      }
      break
    }
  }
  match atx {
    Transfer(from~, to~, amount~, expected_nonce~, fee~, step_gas_charges~) => {
      let (gas_ok, total_gas, steps) = meter_steps(
        2L,
        step_gas_charges,
        tx.tx_gas_limit(),
      )
      if !gas_ok {
        return {
          outcome: ProtocolOutcome::OutOfGas,
          gas: total_gas,
          result_bytes: @utf8.encode("tx_out_of_gas"),
          step_charges: steps,
        }
      }
      if amount < 0L || fee < 0L {
        return {
          outcome: ProtocolOutcome::InvalidTransaction,
          gas: total_gas,
          result_bytes: @utf8.encode("negative_amount_or_fee"),
          step_charges: steps,
        }
      }
      if from != tx.sender() {
        return {
          outcome: ProtocolOutcome::BadAuthorization,
          gas: total_gas,
          result_bytes: @utf8.encode("sender_mismatch"),
          step_charges: steps,
        }
      }
      let fk = account_key(from)
      let tk = account_key(to)
      let from_rec = match host.read_point(fk) {
        None =>
          return {
            outcome: ProtocolOutcome::MissingInput,
            gas: total_gas,
            result_bytes: @utf8.encode("missing_sender:" + from),
            step_charges: steps,
          }
        Some(raw) =>
          match decode_account_record(raw) {
            Some(r) => r
            None =>
              return {
                outcome: ProtocolOutcome::InvalidTransaction,
                gas: total_gas,
                result_bytes: @utf8.encode("corrupt_sender"),
                step_charges: steps,
              }
          }
      }
      if from_rec.auth_key_id != tx.auth_key_id() {
        return {
          outcome: ProtocolOutcome::BadAuthorization,
          gas: total_gas,
          result_bytes: @utf8.encode("key_mismatch:" + from),
          step_charges: steps,
        }
      }
      if from_rec.nonce != expected_nonce {
        return {
          outcome: ProtocolOutcome::InvalidNonce,
          gas: total_gas,
          result_bytes: @utf8.encode("bad_nonce:" + from),
          step_charges: steps,
        }
      }
      let total_debit = amount + fee
      if from_rec.balance < total_debit {
        return {
          outcome: ProtocolOutcome::InsufficientBalance,
          gas: total_gas,
          result_bytes: @utf8.encode("insufficient_balance:" + from),
          step_charges: steps,
        }
      }
      if from == to {
        let updated : AccountRecord = {
          balance: from_rec.balance - fee,
          nonce: from_rec.nonce + 1L,
          auth_key_id: from_rec.auth_key_id,
        }
        let _ = host.write_point(fk, encode_account_record(updated))
      } else {
        let to_rec = match host.read_point(tk) {
          None => { balance: 0L, nonce: 0L, auth_key_id: to + "-k0" }
          Some(raw) =>
            match decode_account_record(raw) {
              Some(r) => r
              None =>
                return {
                  outcome: ProtocolOutcome::InvalidTransaction,
                  gas: total_gas,
                  result_bytes: @utf8.encode("corrupt_recipient"),
                  step_charges: steps,
                }
            }
        }
        let next_from : AccountRecord = {
          balance: from_rec.balance - total_debit,
          nonce: from_rec.nonce + 1L,
          auth_key_id: from_rec.auth_key_id,
        }
        let next_to : AccountRecord = {
          balance: to_rec.balance + amount,
          nonce: to_rec.nonce,
          auth_key_id: to_rec.auth_key_id,
        }
        let _ = host.write_point(fk, encode_account_record(next_from))
        let _ = host.write_point(tk, encode_account_record(next_to))
      }
      {
        outcome: ProtocolOutcome::Applied,
        gas: total_gas,
        result_bytes: @utf8.encode(
          "acct_xfer:" + from + "->" + to + ":" + amount.to_string(),
        ),
        step_charges: steps,
      }
    }
    RotateKey(account~, expected_nonce~, new_key_id~, fee~, gas~) => {
      if gas > tx.tx_gas_limit() {
        return {
          outcome: ProtocolOutcome::OutOfGas,
          gas: tx.tx_gas_limit(),
          result_bytes: @utf8.encode("tx_out_of_gas"),
          step_charges: [gas],
        }
      }
      if account != tx.sender() {
        return {
          outcome: ProtocolOutcome::BadAuthorization,
          gas,
          result_bytes: @utf8.encode("rotate_sender_mismatch"),
          step_charges: [gas],
        }
      }
      let ak = account_key(account)
      let rec = match host.read_point(ak) {
        None =>
          return {
            outcome: ProtocolOutcome::MissingInput,
            gas,
            result_bytes: @utf8.encode("missing_account"),
            step_charges: [gas],
          }
        Some(raw) =>
          match decode_account_record(raw) {
            Some(r) => r
            None =>
              return {
                outcome: ProtocolOutcome::InvalidTransaction,
                gas,
                result_bytes: @utf8.encode("corrupt_account"),
                step_charges: [gas],
              }
          }
      }
      if rec.auth_key_id != tx.auth_key_id() {
        return {
          outcome: ProtocolOutcome::BadAuthorization,
          gas,
          result_bytes: @utf8.encode("rotate_bad_key"),
          step_charges: [gas],
        }
      }
      if rec.nonce != expected_nonce {
        return {
          outcome: ProtocolOutcome::InvalidNonce,
          gas,
          result_bytes: @utf8.encode("rotate_bad_nonce"),
          step_charges: [gas],
        }
      }
      if rec.balance < fee {
        return {
          outcome: ProtocolOutcome::InsufficientBalance,
          gas,
          result_bytes: @utf8.encode("rotate_low_balance"),
          step_charges: [gas],
        }
      }
      let next_rec : AccountRecord = {
        balance: rec.balance - fee,
        nonce: rec.nonce + 1L,
        auth_key_id: new_key_id,
      }
      let _ = host.write_point(ak, encode_account_record(next_rec))
      {
        outcome: ProtocolOutcome::Applied,
        gas,
        result_bytes: @utf8.encode("rotated:" + account + "->" + new_key_id),
        step_charges: [gas],
      }
    }
    ActivateSuite(suite~, min_height~, gas~) => {
      if gas > tx.tx_gas_limit() {
        return {
          outcome: ProtocolOutcome::OutOfGas,
          gas: tx.tx_gas_limit(),
          result_bytes: @utf8.encode("tx_out_of_gas"),
          step_charges: [gas],
        }
      }
      let target_key = suite_state_key(suite)
      let _ = host.read_point(target_key)
      let _ = host.write_point(target_key, @utf8.encode(min_height.to_string()))
      {
        outcome: ProtocolOutcome::Applied,
        gas,
        result_bytes: @utf8.encode(
          "suite_min_height:" + min_height.to_string(),
        ),
        step_charges: [gas],
      }
    }
    MutateSlot(
      key~,
      create_value~,
      delete_key~,
      expect_absent~,
      blind_write~,
      undeclared_target~,
      gas~
    ) => {
      if gas > tx.tx_gas_limit() {
        return {
          outcome: ProtocolOutcome::OutOfGas,
          gas: tx.tx_gas_limit(),
          result_bytes: @utf8.encode("tx_out_of_gas"),
          step_charges: [gas],
        }
      }
      if !blind_write {
        let (present, _, _) = host.read_cell_info(key)
        if expect_absent && present {
          return {
            outcome: ProtocolOutcome::ExpectedAbsent,
            gas,
            result_bytes: @utf8.encode("expected_absent:" + key),
            step_charges: [gas],
          }
        }
      }
      if delete_key {
        let _ = host.delete_point(key)
      } else {
        match create_value {
          Some(v) => {
            let _ = host.write_point(key, v)
          }
          None => ()
        }
      }
      match undeclared_target {
        Some(bad_k) => {
          let _ = host.write_point(bad_k, b"undeclared")
        }
        None => ()
      }
      {
        outcome: ProtocolOutcome::Applied,
        gas,
        result_bytes: @utf8.encode("mutated:" + key),
        step_charges: [gas],
      }
    }
    GlobalAudit(prefix~, use_rolling_root~, gas~) => {
      if gas > tx.tx_gas_limit() {
        return {
          outcome: ProtocolOutcome::OutOfGas,
          gas: tx.tx_gas_limit(),
          result_bytes: @utf8.encode("tx_out_of_gas"),
          step_charges: [gas],
        }
      }
      if use_rolling_root {
        let root = host.read_rolling_root()
        {
          outcome: ProtocolOutcome::Applied,
          gas,
          result_bytes: @utf8.encode("rolling_root:" + root.to_hex()),
          step_charges: [gas],
        }
      } else {
        let items = host.read_range(prefix)
        {
          outcome: ProtocolOutcome::Applied,
          gas,
          result_bytes: @utf8.encode(
            "range_count:" + prefix + "=" + items.length().to_string(),
          ),
          step_charges: [gas],
        }
      }
    }
  }
}

///|
/// ============================================================================
/// Profile 3: Exact 6-Slot Quint Reference Fixture (`crypto_concurrency.qnt`)
/// ============================================================================
#derive(Eq, Debug)
pub(all) struct QuintFixtureProfile {
  version : Int
}

///|
pub fn QuintFixtureProfile::new() -> QuintFixtureProfile {
  { version: 1 }
}

///|
pub fn quint_fixture_parent_store() -> StateStore {
  StateStore::from_entries([("z", @utf8.encode("0"))])
}

///|
pub fn quint_fixture_raw_txs(ctx : PrecheckContext) -> Array[RawTx] {
  let specs : Array[(Int, Array[String], Array[String], Int64)] = [
    (0, ["x"], ["x"], 2L),
    (1, ["x", "y"], ["y"], 3L),
    (2, ["x"], ["x"], 2L),
    (3, ["x", "w"], ["w"], 2L),
    (4, ["z"], ["z"], 3L),
    (5, ["w"], [], 2L),
  ]
  let out : Array[RawTx] = []
  for item in specs {
    let (slot, reads, writes, work) = item
    let payload_bytes = @utf8.encode("quint_slot_" + slot.to_string())
    let sig = compute_tx_signature_tag(
      ctx.profile_id,
      ctx.verifier_id,
      ctx.parent_root,
      "quint",
      "qk0",
      @ct.CryptoSuite::Ed25519Pure,
      payload_bytes,
    )
    out.push({
      tx_id: "q-" + slot.to_string(),
      slot,
      profile_id: ctx.profile_id,
      verifier_id: ctx.verifier_id,
      parent_root: ctx.parent_root,
      suite: @ct.CryptoSuite::Ed25519Pure,
      payload_bytes,
      sender: "quint",
      auth_key_id: "qk0",
      signature_hex: sig,
      tx_gas_limit: 10L,
      declared_reads: reads,
      declared_writes: writes,
      uses_range_or_global_read: false,
      state_dependent_auth: false,
      auth_dependency_keys: [],
      work_units: work,
      payload: TxPayload::QuintSlot(slot),
    })
  }
  out
}

///|
pub impl LedgerProfile for QuintFixtureProfile with profile_id(_self) {
  "quint-fixture-v1"
}

///|
pub impl LedgerProfile for QuintFixtureProfile with evaluate_tx(_self, tx, host) {
  let i = match tx.payload() {
    TxPayload::QuintSlot(n) => n
    _ => -1
  }
  if i == 0 {
    let _ = host.write_point("x", @utf8.encode("1"))
    {
      outcome: ProtocolOutcome::Applied,
      gas: 2L,
      result_bytes: @utf8.encode("x=1"),
      step_charges: [2L],
    }
  } else if i == 1 {
    match host.read_point("x") {
      Some(raw) => {
        let xv = parse_i64_ascii(bytes_to_ascii(raw)).unwrap_or(0L)
        let yv = xv + 1L
        let _ = host.write_point("y", @utf8.encode(yv.to_string()))
        {
          outcome: ProtocolOutcome::Applied,
          gas: 4L,
          result_bytes: @utf8.encode("y=" + yv.to_string()),
          step_charges: [4L],
        }
      }
      None =>
        {
          outcome: ProtocolOutcome::MissingInput,
          gas: 1L,
          result_bytes: @utf8.encode("missing_x"),
          step_charges: [1L],
        }
    }
  } else if i == 2 {
    let _ = host.delete_point("x")
    {
      outcome: ProtocolOutcome::Applied,
      gas: 2L,
      result_bytes: @utf8.encode("del_x"),
      step_charges: [2L],
    }
  } else if i == 3 {
    match host.read_point("x") {
      Some(_) =>
        {
          outcome: ProtocolOutcome::ExpectedAbsent,
          gas: 1L,
          result_bytes: @utf8.encode("x_present"),
          step_charges: [1L],
        }
      None => {
        let _ = host.write_point("w", @utf8.encode("1"))
        {
          outcome: ProtocolOutcome::Applied,
          gas: 2L,
          result_bytes: @utf8.encode("w=1"),
          step_charges: [2L],
        }
      }
    }
  } else if i == 4 {
    let zv = match host.read_point("z") {
      Some(raw) => parse_i64_ascii(bytes_to_ascii(raw)).unwrap_or(0L)
      None => 0L
    }
    let next_z = zv + 1L
    let _ = host.write_point("z", @utf8.encode(next_z.to_string()))
    {
      outcome: ProtocolOutcome::Applied,
      gas: 3L,
      result_bytes: @utf8.encode("z=" + next_z.to_string()),
      step_charges: [3L],
    }
  } else if i == 5 {
    match host.read_point("w") {
      Some(_) =>
        {
          outcome: ProtocolOutcome::Applied,
          gas: 1L,
          result_bytes: @utf8.encode("w_ok"),
          step_charges: [1L],
        }
      None =>
        {
          outcome: ProtocolOutcome::BadAuthorization,
          gas: 1L,
          result_bytes: @utf8.encode("w_missing"),
          step_charges: [1L],
        }
    }
  } else {
    {
      outcome: ProtocolOutcome::InvalidTransaction,
      gas: 1L,
      result_bytes: @utf8.encode("invalid_quint_slot"),
      step_charges: [1L],
    }
  }
}
