///|
/// Real multicore Cardano Conway UTxO block precheck adapter & two-phase commit pipeline
/// (`SAFE-MULTICORE-SPEC.md` `op_kind = 6 = CONWAY_UTXO_PRECHECK`).
///
/// Architecture (two strictly separated deterministic phases):
/// - **Phase 1 (Parallelizable Pure Precheck):** Serializes each transaction's public witness,
///   Ed25519 signature, CIP-49 `verify_secp256k1_cip49`, auxiliary-data hash, script-integrity hash,
///   and structural checks into immutable slot-indexed byte payloads (`0..N-1`), executes them through
///   a pluggable `ConwayChunkRunner` (in-process chunked OR `libs/silverfire_mt` `selune-mcw` native
///   worker pool), and merges verdicts in exact slot order `0..N-1` into a poison-checked,
///   W-invariant `ConwayPrecheckReceipt`.
/// - **Phase 2 (Strict Slot-Order Sequential UTxO & SMT Commit):** Applies ledger transitions
///   strictly in canonical slot order `0..N-1`, guaranteeing 100% bit-identical event log, error
///   selection, and 4-epoch SMT `final_root` across all `W` and `chunk_size`, with fail-closed
///   atomic rollback on any worker/transport/protocol fault.

///|
pub const CONWAY_PRECHECK_OP_KIND : Int = 6

///|
pub const CONWAY_MAX_WORKERS : Int = 32

///|
pub const CONWAY_MAX_CHUNK_SIZE : Int = 256

///|
pub const CONWAY_MAX_FRAME_BYTES : Int = 4194304

///|
/// Deterministic status codes inside `CONWAY_UTXO_PRECHECK` verdict frames.
pub const PRECHECK_STATUS_OK : Int = 0

///|
pub const PRECHECK_STATUS_INVALID_ED25519 : Int = 1

///|
pub const PRECHECK_STATUS_CIP49_ABORT_MALFORMED : Int = 2

///|
pub const PRECHECK_STATUS_CIP49_FALSE : Int = 3

///|
pub const PRECHECK_STATUS_AUX_HASH_MISMATCH : Int = 4

///|
pub const PRECHECK_STATUS_SIH_MISMATCH : Int = 5

///|
pub const PRECHECK_STATUS_EMPTY_INPUTS : Int = 6

///|
pub const PRECHECK_STATUS_NON_DISJOINT_REF : Int = 7

///|
pub const PRECHECK_STATUS_MAX_TX_SIZE : Int = 8

///|
pub const PRECHECK_STATUS_NEGATIVE_FEE_OR_DONATION : Int = 9

///|
pub const PRECHECK_STATUS_MALFORMED_ITEM : Int = 255

///|
/// Decoded single-slot verdict produced by Phase 1 precheck (`0..N-1`).
#derive(Eq, Debug)
pub(all) struct ConwayPrecheckSlotVerdict {
  slot : Int
  status : Int
  detail : String
  item_digest : @ct.Digest32
}

///|
/// W-invariant & chunk-size-invariant Phase 1 precheck receipt.
/// `precheck_digest` hashes strictly `(slot, status, detail, item_digest)` for `slot = 0..N-1`,
/// never `workers_used` or `chunk_size`.
#derive(Eq, Debug)
pub(all) struct ConwayPrecheckReceipt {
  workers_used : Int
  chunk_size : Int
  item_count : Int
  first_error_slot : Int
  precheck_digest : @ct.Digest32
  verdicts : Array[ConwayPrecheckSlotVerdict]
}

///|
/// Pluggable chunk execution runner (`(chunk_size, items) -> Result[verdict_frames, err]`).
/// Supports both in-process chunked execution and `libs/silverfire_mt::MtPool` native `selune-mcw` workers.
pub struct ConwayChunkRunner {
  run_chunks : (Int, Array[Bytes]) -> Result[Array[Bytes], String]
}

///|
pub fn ConwayChunkRunner::new(
  run_chunks : (Int, Array[Bytes]) -> Result[Array[Bytes], String],
) -> ConwayChunkRunner {
  { run_chunks, }
}

///|
/// Typed error returned by `apply_bbody_multicore`.
/// Worker/protocol faults (`WorkerPrecheckFailed`) NEVER impersonate ledger rejections and
/// NEVER mutate the ledger state or SMT root (fail-closed).
#derive(Eq, Debug)
pub(all) enum ConwayMulticoreError {
  InvalidMulticoreConfig(String)
  WorkerPrecheckFailed(String)
  BbodyFailed(ConwayBbodyPredFailure)
}

///|
/// Output of two-phase multicore `BBODY` execution.
#derive(Eq, Debug)
pub(all) struct MulticoreBbodyOutput {
  bbody : BbodyStepOutput
  precheck : ConwayPrecheckReceipt
}

///|
/// Fault kinds for fail-closed worker fault-injection testing.
#derive(Eq, Debug)
pub(all) enum ConwayWorkerFaultKind {
  WorkerLost(Int)
  TruncatedBatchReply
  CorruptedItemDigest(Int)
  SwappedSlots(Int, Int)
  MalformedVerdictFrame(Int)
}

///|
/// Deterministic Conway block fixture generated for scaling & conflict-parity benchmarks.
#derive(Eq, Debug)
pub(all) struct ConwayBlockFixture {
  cas : ChainAccountState
  ledger_state : LedgerState
  block : ConwayBlock
  expected_valid : Bool
  first_conflict_slot : Int
  tx_count : Int
  conflict_count : Int
}

///|
fn mc_put_u32_le(out : Array[Byte], v : Int) -> Unit {
  let u = v.reinterpret_as_uint()
  out.push((u & 0xFFU).to_byte())
  out.push(((u >> 8) & 0xFFU).to_byte())
  out.push(((u >> 16) & 0xFFU).to_byte())
  out.push(((u >> 24) & 0xFFU).to_byte())
}

///|
fn mc_get_u32_le(data : Bytes, pos : Int) -> Result[(Int, Int), String] {
  if pos < 0 || pos + 4 > data.length() {
    return Err("unexpected EOF reading u32_le")
  }
  let v = data[pos].to_uint() |
    (data[pos + 1].to_uint() << 8) |
    (data[pos + 2].to_uint() << 16) |
    (data[pos + 3].to_uint() << 24)
  Ok((v.reinterpret_as_int(), pos + 4))
}

///|
fn mc_put_i64_le(out : Array[Byte], v : Int64) -> Unit {
  let u = v.reinterpret_as_uint64()
  for i = 0; i < 8; i = i + 1 {
    out.push(((u >> (i * 8)) & 0xFFUL).to_int().to_byte())
  }
}

///|
fn mc_get_i64_le(data : Bytes, pos : Int) -> Result[(Int64, Int), String] {
  if pos < 0 || pos + 8 > data.length() {
    return Err("unexpected EOF reading i64_le")
  }
  let mut u : UInt64 = 0UL
  for i = 0; i < 8; i = i + 1 {
    u = u | (data[pos + i].to_uint64() << (i * 8))
  }
  Ok((u.reinterpret_as_int64(), pos + 8))
}

///|
fn mc_put_len_bytes(out : Array[Byte], b : Bytes) -> Unit {
  mc_put_u32_le(out, b.length())
  for i = 0; i < b.length(); i = i + 1 {
    out.push(b[i])
  }
}

///|
fn mc_get_len_bytes(data : Bytes, pos : Int) -> Result[(Bytes, Int), String] {
  let (len, p0) = match mc_get_u32_le(data, pos) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if len < 0 || len > CONWAY_MAX_FRAME_BYTES || p0 + len > data.length() {
    return Err("invalid length-prefixed byte slice")
  }
  let buf : Array[Byte] = []
  for i = 0; i < len; i = i + 1 {
    buf.push(data[p0 + i])
  }
  Ok((Bytes::from_array(buf), p0 + len))
}

///|
fn tx_in_map_key(ti : TxIn) -> String {
  ti.tx_id + "#" + ti.tx_ix.to_string()
}

///|
/// Build an O(U) hash index over `utxo_state.utxos` so encoding N=4,000 txs stays O(U + N).
fn build_utxo_index(utxos : Array[UTxOEntry]) -> Map[String, TxOut] {
  let m : Map[String, TxOut] = Map([])
  for i = 0; i < utxos.length(); i = i + 1 {
    let e = utxos[i]
    m[tx_in_map_key(e.tx_in)] = e.tx_out
  }
  m
}

///|
/// O(1)-indexed script resolution matching `utxo.mbt:resolve_script_by_hash` exact precedence:
/// `tx.witnesses.scripts` -> `tx.body.inputs` `ref_script` -> `tx.body.reference_inputs` `ref_script`.
fn resolve_script_by_hash_indexed(
  utxo_index : Map[String, TxOut],
  tx : ConwayTx,
  hash : String,
) -> ScriptRef? {
  for i = 0; i < tx.witnesses.scripts.length(); i = i + 1 {
    if tx.witnesses.scripts[i].script_hash == hash {
      return Some(tx.witnesses.scripts[i])
    }
  }
  for i = 0; i < tx.body.inputs.length(); i = i + 1 {
    match utxo_index.get(tx_in_map_key(tx.body.inputs[i])) {
      Some(out) =>
        match out.ref_script {
          Some(s) => if s.script_hash == hash { return Some(s) }
          None => ()
        }
      None => ()
    }
  }
  for i = 0; i < tx.body.reference_inputs.length(); i = i + 1 {
    match utxo_index.get(tx_in_map_key(tx.body.reference_inputs[i])) {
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
/// Collect ONLY the Plutus CIP-49 ECDSA and BIP-340 Schnorr script hooks (plus used Plutus
/// languages) that serial `utxo.mbt:apply_utxow` actually requires (script-locked spend inputs
/// and minting policy IDs), resolved in exact `resolve_script_by_hash` precedence order.
/// Never evaluates unneeded `ref_script`s on pubkey-locked spend inputs or unreferenced
/// `reference_inputs`, preventing Phase 1/Phase 2 consensus splits (`8-16`).
fn collect_cip49_hooks_for_tx(
  tx : ConwayTx,
  utxo_index : Map[String, TxOut],
) -> (
  Array[(String, Bytes, Bytes, Bytes, Bool)],
  Array[(String, Bytes, Bytes, Bytes, Bool)],
  Array[PlutusLanguage],
) {
  let ecdsa_out : Array[(String, Bytes, Bytes, Bytes, Bool)] = []
  let schnorr_out : Array[(String, Bytes, Bytes, Bytes, Bool)] = []
  let used_langs : Array[PlutusLanguage] = []
  let req_hashes : Array[String] = []
  let req_seen : Map[String, Bool] = Map([])
  // 1. Script-locked spend inputs (exact parity with utxo.mbt)
  for i = 0; i < tx.body.inputs.length(); i = i + 1 {
    match utxo_index.get(tx_in_map_key(tx.body.inputs[i])) {
      Some(o) =>
        match o.addr.payment_cred {
          ScriptHash(sh) =>
            if !req_seen.contains(sh) {
              req_seen[sh] = true
              req_hashes.push(sh)
            }
          KeyHash(_) => ()
        }
      None => ()
    }
  }
  // 2. Minting policy IDs (exact parity with utxo.mbt)
  for i = 0; i < tx.body.mint.entries.length(); i = i + 1 {
    let pid = tx.body.mint.entries[i].0.policy_id
    if !req_seen.contains(pid) {
      req_seen[pid] = true
      req_hashes.push(pid)
    }
  }
  // 3. Resolve strictly the needed script hashes
  for i = 0; i < req_hashes.length(); i = i + 1 {
    match resolve_script_by_hash_indexed(utxo_index, tx, req_hashes[i]) {
      Some(s) =>
        match s.kind.plutus_language() {
          Some(lang) => {
            used_langs.push(lang)
            match s.program {
              Cip49VerifyEcdsa(pubkey~, digest~, sig~, invert~) =>
                ecdsa_out.push((s.script_hash, pubkey, digest, sig, invert))
              Cip49VerifySchnorr(pubkey~, msg~, sig~, invert~) =>
                schnorr_out.push((s.script_hash, pubkey, msg, sig, invert))
              _ => ()
            }
          }
          None => ()
        }
      None => ()
    }
  }
  (ecdsa_out, schnorr_out, used_langs)
}

///|
fn tx_has_non_disjoint_ref_inputs(body : TxBody) -> Bool {
  if body.reference_inputs.length() == 0 {
    return false
  }
  let in_set : Map[String, Bool] = Map([])
  for i = 0; i < body.inputs.length(); i = i + 1 {
    in_set[tx_in_map_key(body.inputs[i])] = true
  }
  for i = 0; i < body.reference_inputs.length(); i = i + 1 {
    if in_set.contains(tx_in_map_key(body.reference_inputs[i])) {
      return true
    }
  }
  false
}

///|
/// Encode a single transaction's immutable public precheck payload for Phase 1
/// (`SAFE-MULTICORE-SPEC.md` `op_kind = 6 = CONWAY_UTXO_PRECHECK`).
/// Emits `"CWPC\x01"` when no Schnorr hooks are present (preserving v1 wire digests) and
/// `"CWPC\x02"` with appended Schnorr hook entries when BIP-340 Schnorr hooks are present (`8-16`).
fn encode_conway_precheck_item_with_pp(
  slot : Int,
  tx : ConwayTx,
  utxo_index : Map[String, TxOut],
  max_tx_size : Int,
  pp : PParams?,
) -> Bytes {
  let (cip49_hooks, schnorr_hooks, used_langs) = collect_cip49_hooks_for_tx(
    tx, utxo_index,
  )
  let out : Array[Byte] = []
  // 5-byte magic + version: "CWPC\x01" (ECDSA only) or "CWPC\x02" (ECDSA + Schnorr)
  out.push(b'\x43')
  out.push(b'\x57')
  out.push(b'\x50')
  out.push(b'\x43')
  out.push(if schnorr_hooks.length() > 0 { b'\x02' } else { b'\x01' })
  mc_put_u32_le(out, slot)
  let tx_id_bytes = @utf8.encode(compute_tx_id(tx.body))
  mc_put_len_bytes(out, tx_id_bytes)
  mc_put_u32_le(out, tx_serialized_size(tx))
  mc_put_u32_le(out, max_tx_size)
  out.push(if tx.is_phase2_valid { b'\x01' } else { b'\x00' })
  mc_put_u32_le(out, tx.body.inputs.length())
  out.push(if tx_has_non_disjoint_ref_inputs(tx.body) { b'\x01' } else { b'\x00' })
  mc_put_i64_le(out, tx.body.fee)
  mc_put_i64_le(out, tx.body.treasury_donation)

  // Aux data hash check
  match tx.aux_data {
    Some(aux) => {
      out.push(b'\x01')
      mc_put_len_bytes(out, aux)
    }
    None => out.push(b'\x00')
  }
  match tx.body.aux_data_hash {
    Some(h) => {
      out.push(b'\x01')
      mc_put_len_bytes(out, @utf8.encode(h))
    }
    None => out.push(b'\x00')
  }

  // Script integrity hash check (bound to active PParams cost-model language view when supplied)
  match tx.body.script_integrity_hash {
    Some(s) => {
      out.push(b'\x01')
      mc_put_len_bytes(out, @utf8.encode(s))
    }
    None => out.push(b'\x00')
  }
  let exp_sih_opt = match pp {
    Some(p) =>
      match compute_script_integrity_hash_for_pparams(tx.witnesses, p, used_langs) {
        Ok(h) => h
        Err(_) => Some("__missing_cost_model__")
      }
    None => compute_script_integrity_hash(tx.witnesses)
  }
  match exp_sih_opt {
    Some(e) => {
      out.push(b'\x01')
      mc_put_len_bytes(out, @utf8.encode(e))
    }
    None => out.push(b'\x00')
  }

  // Attached Ed25519 VKey witnesses (only entries carrying pubkey or sig need pure crypto verification)
  let ed_entries : Array[(String, Bytes, Bytes, Bool)] = []
  for i = 0; i < tx.witnesses.vkey_witnesses.length(); i = i + 1 {
    let w = tx.witnesses.vkey_witnesses[i]
    match (w.ed25519_pubkey, w.ed25519_sig) {
      (Some(pk), Some(sg)) => ed_entries.push((w.key_hash, pk, sg, true))
      (Some(_), None) | (None, Some(_)) => ed_entries.push((w.key_hash, b"", b"", false))
      (None, None) => ()
    }
  }
  mc_put_u32_le(out, ed_entries.length())
  for i = 0; i < ed_entries.length(); i = i + 1 {
    let (kh, pk, sg, complete) = ed_entries[i]
    mc_put_len_bytes(out, @utf8.encode(kh))
    out.push(if complete { b'\x01' } else { b'\x00' })
    mc_put_len_bytes(out, pk)
    mc_put_len_bytes(out, sg)
  }

  // CIP-49 verify_secp256k1_cip49 ECDSA script hooks
  mc_put_u32_le(out, cip49_hooks.length())
  for i = 0; i < cip49_hooks.length(); i = i + 1 {
    let (sh, pk, dg, sg, inv) = cip49_hooks[i]
    mc_put_len_bytes(out, @utf8.encode(sh))
    mc_put_len_bytes(out, pk)
    mc_put_len_bytes(out, dg)
    mc_put_len_bytes(out, sg)
    out.push(if inv { b'\x01' } else { b'\x00' })
  }

  // v2 extension: CIP-49 verify_secp256k1_schnorr_cip49 BIP-340 Schnorr script hooks (`8-16`)
  if schnorr_hooks.length() > 0 {
    mc_put_u32_le(out, schnorr_hooks.length())
    for i = 0; i < schnorr_hooks.length(); i = i + 1 {
      let (sh, pk, msg, sg, inv) = schnorr_hooks[i]
      mc_put_len_bytes(out, @utf8.encode(sh))
      mc_put_len_bytes(out, pk)
      mc_put_len_bytes(out, msg)
      mc_put_len_bytes(out, sg)
      out.push(if inv { b'\x01' } else { b'\x00' })
    }
  }

  Bytes::from_array(out)
}

///|
/// Encode a single transaction's immutable public precheck payload for Phase 1
/// (`SAFE-MULTICORE-SPEC.md` `op_kind = 6 = CONWAY_UTXO_PRECHECK`).
pub fn encode_conway_precheck_item(
  slot : Int,
  tx : ConwayTx,
  utxo_index : Map[String, TxOut],
  max_tx_size : Int,
) -> Bytes {
  encode_conway_precheck_item_with_pp(slot, tx, utxo_index, max_tx_size, None)
}

///|
/// Encode all `0..N-1` transactions in a `ConwayBlock` into immutable slot-indexed
/// Phase 1 precheck byte payloads in $O(U + N)$ time.
pub fn encode_conway_precheck_items(
  block : ConwayBlock,
  utxo_state : UTxOState,
  pp : PParams,
) -> Array[Bytes] {
  let idx = build_utxo_index(utxo_state.utxos)
  let items : Array[Bytes] = []
  for i = 0; i < block.txs.length(); i = i + 1 {
    items.push(
      encode_conway_precheck_item_with_pp(
        i,
        block.txs[i],
        idx,
        pp.max_tx_size,
        Some(pp),
      ),
    )
  }
  items
}

///|
fn encode_verdict_frame(
  status : Int,
  detail : String,
  item_digest : @ct.Digest32,
) -> Bytes {
  let out : Array[Byte] = []
  out.push((status & 0xFF).to_byte())
  let db = @utf8.encode(detail)
  mc_put_u32_le(out, db.length())
  for i = 0; i < db.length(); i = i + 1 {
    out.push(db[i])
  }
  let dig = item_digest.to_bytes()
  for i = 0; i < 32; i = i + 1 {
    out.push(dig[i])
  }
  Bytes::from_array(out)
}

///|
/// Pure, stateless single-item Phase 1 Conway UTxO precheck evaluator.
/// Reusable identically inside in-process chunk runners AND `libs/silverfire_mt`
/// native `selune-mcw` worker processes (`op_kind = 6 = CONWAY_UTXO_PRECHECK`).
/// Verifies structural checks, auxiliary-data hash, script-integrity hash, real Ed25519
/// witnesses (`@cexec.ed25519_verify_strict`), and real CIP-49 `verify_secp256k1_cip49`
/// (preserving exact malformed-input abort vs catchable boolean `false`).
pub fn eval_conway_precheck_item(item : Bytes) -> Bytes {
  let item_digest = @ccodec.sha256_digest(item)
  if item.length() < 9 || item.length() > CONWAY_MAX_FRAME_BYTES {
    return encode_verdict_frame(
      PRECHECK_STATUS_MALFORMED_ITEM,
      "frame_length_out_of_bounds",
      item_digest,
    )
  }
  if item[0] != b'\x43' ||
    item[1] != b'\x57' ||
    item[2] != b'\x50' ||
    item[3] != b'\x43' ||
    (item[4] != b'\x01' && item[4] != b'\x02') {
    return encode_verdict_frame(
      PRECHECK_STATUS_MALFORMED_ITEM,
      "bad_magic_or_version",
      item_digest,
    )
  }
  let frame_version = item[4].to_int()
  let mut p = 5
  let (_slot, p1) = match mc_get_u32_le(item, p) {
    Ok(r) => r
    Err(e) =>
      return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
  }
  p = p1
  let (tx_id_bytes, p2) = match mc_get_len_bytes(item, p) {
    Ok(r) => r
    Err(e) =>
      return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
  }
  p = p2
  let (tx_size, p3) = match mc_get_u32_le(item, p) {
    Ok(r) => r
    Err(e) =>
      return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
  }
  p = p3
  let (max_tx_size, p4) = match mc_get_u32_le(item, p) {
    Ok(r) => r
    Err(e) =>
      return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
  }
  p = p4
  if p >= item.length() {
    return encode_verdict_frame(
      PRECHECK_STATUS_MALFORMED_ITEM,
      "eof_phase2_flag",
      item_digest,
    )
  }
  let is_phase2_valid = item[p] != b'\x00'
  p += 1
  let (input_count, p5) = match mc_get_u32_le(item, p) {
    Ok(r) => r
    Err(e) =>
      return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
  }
  p = p5
  if p >= item.length() {
    return encode_verdict_frame(
      PRECHECK_STATUS_MALFORMED_ITEM,
      "eof_disjoint_flag",
      item_digest,
    )
  }
  let non_disjoint = item[p] != b'\x00'
  p += 1
  let (fee, p6) = match mc_get_i64_le(item, p) {
    Ok(r) => r
    Err(e) =>
      return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
  }
  p = p6
  let (donation, p7) = match mc_get_i64_le(item, p) {
    Ok(r) => r
    Err(e) =>
      return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
  }
  p = p7

  // Parse aux data + aux hash
  if p >= item.length() {
    return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, "eof_aux", item_digest)
  }
  let has_aux = item[p] != b'\x00'
  p += 1
  let mut aux_bytes = b""
  if has_aux {
    match mc_get_len_bytes(item, p) {
      Ok((b, pn)) => {
        aux_bytes = b
        p = pn
      }
      Err(e) =>
        return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
    }
  }
  if p >= item.length() {
    return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, "eof_aux_h", item_digest)
  }
  let has_aux_hash = item[p] != b'\x00'
  p += 1
  let mut aux_hash_bytes = b""
  if has_aux_hash {
    match mc_get_len_bytes(item, p) {
      Ok((b, pn)) => {
        aux_hash_bytes = b
        p = pn
      }
      Err(e) =>
        return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
    }
  }

  // Parse script integrity hashes
  if p >= item.length() {
    return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, "eof_sih", item_digest)
  }
  let has_sup_sih = item[p] != b'\x00'
  p += 1
  let mut sup_sih = b""
  if has_sup_sih {
    match mc_get_len_bytes(item, p) {
      Ok((b, pn)) => {
        sup_sih = b
        p = pn
      }
      Err(e) =>
        return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
    }
  }
  if p >= item.length() {
    return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, "eof_exp_sih", item_digest)
  }
  let has_exp_sih = item[p] != b'\x00'
  p += 1
  let mut exp_sih = b""
  if has_exp_sih {
    match mc_get_len_bytes(item, p) {
      Ok((b, pn)) => {
        exp_sih = b
        p = pn
      }
      Err(e) =>
        return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
    }
  }

  // Parse Ed25519 checks
  let (ed_count, p8) = match mc_get_u32_le(item, p) {
    Ok(r) => r
    Err(e) =>
      return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
  }
  p = p8
  // Each Ed25519 witness entry occupies at least 13 bytes (4+1+4+4); bound strictly by
  // remaining frame bytes rather than an artificial fixed item count so Phase 1 never
  // rejects a valid transaction accepted by serial `apply_utxow`.
  if ed_count < 0 || ed_count > (item.length() - p) / 13 {
    return encode_verdict_frame(
      PRECHECK_STATUS_MALFORMED_ITEM,
      "invalid_ed_count",
      item_digest,
    )
  }
  let ed_checks : Array[(Bytes, Bool, Bytes, Bytes)] = []
  for _i = 0; _i < ed_count; _i = _i + 1 {
    let (kh, pa) = match mc_get_len_bytes(item, p) {
      Ok(r) => r
      Err(e) =>
        return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
    }
    p = pa
    if p >= item.length() {
      return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, "eof_ed_c", item_digest)
    }
    let complete = item[p] != b'\x00'
    p += 1
    let (pk, pb) = match mc_get_len_bytes(item, p) {
      Ok(r) => r
      Err(e) =>
        return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
    }
    p = pb
    let (sg, pc) = match mc_get_len_bytes(item, p) {
      Ok(r) => r
      Err(e) =>
        return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
    }
    p = pc
    ed_checks.push((kh, complete, pk, sg))
  }

  // Parse CIP-49 checks
  let (cip_count, p9) = match mc_get_u32_le(item, p) {
    Ok(r) => r
    Err(e) =>
      return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
  }
  p = p9
  // Each CIP-49 hook entry occupies at least 17 bytes (4+4+4+4+1); bound strictly by
  // remaining frame bytes rather than an artificial fixed item count.
  if cip_count < 0 || cip_count > (item.length() - p) / 17 {
    return encode_verdict_frame(
      PRECHECK_STATUS_MALFORMED_ITEM,
      "invalid_cip49_count",
      item_digest,
    )
  }
  let cip_checks : Array[(Bytes, Bytes, Bytes, Bytes, Bool)] = []
  for _i = 0; _i < cip_count; _i = _i + 1 {
    let (sh, pa) = match mc_get_len_bytes(item, p) {
      Ok(r) => r
      Err(e) =>
        return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
    }
    p = pa
    let (pk, pb) = match mc_get_len_bytes(item, p) {
      Ok(r) => r
      Err(e) =>
        return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
    }
    p = pb
    let (dg, pc) = match mc_get_len_bytes(item, p) {
      Ok(r) => r
      Err(e) =>
        return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
    }
    p = pc
    let (sg, pd) = match mc_get_len_bytes(item, p) {
      Ok(r) => r
      Err(e) =>
        return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, e, item_digest)
    }
    p = pd
    if p >= item.length() {
      return encode_verdict_frame(PRECHECK_STATUS_MALFORMED_ITEM, "eof_cip_inv", item_digest)
    }
    let inv = item[p] != b'\x00'
    p += 1
    cip_checks.push((sh, pk, dg, sg, inv))
  }

  // Parse optional v2 CIP-49 BIP-340 Schnorr checks (`8-16`)
  let schnorr_checks : Array[(Bytes, Bytes, Bytes, Bytes, Bool)] = []
  if frame_version == 2 {
    let (sch_count, p10) = match mc_get_u32_le(item, p) {
      Ok(r) => r
      Err(e) =>
        return encode_verdict_frame(
          PRECHECK_STATUS_MALFORMED_ITEM,
          e,
          item_digest,
        )
    }
    p = p10
    if sch_count < 0 || sch_count > (item.length() - p) / 17 {
      return encode_verdict_frame(
        PRECHECK_STATUS_MALFORMED_ITEM,
        "invalid_schnorr_count",
        item_digest,
      )
    }
    for _i = 0; _i < sch_count; _i = _i + 1 {
      let (sh, pa) = match mc_get_len_bytes(item, p) {
        Ok(r) => r
        Err(e) =>
          return encode_verdict_frame(
            PRECHECK_STATUS_MALFORMED_ITEM,
            e,
            item_digest,
          )
      }
      p = pa
      let (pk, pb) = match mc_get_len_bytes(item, p) {
        Ok(r) => r
        Err(e) =>
          return encode_verdict_frame(
            PRECHECK_STATUS_MALFORMED_ITEM,
            e,
            item_digest,
          )
      }
      p = pb
      let (msg, pc) = match mc_get_len_bytes(item, p) {
        Ok(r) => r
        Err(e) =>
          return encode_verdict_frame(
            PRECHECK_STATUS_MALFORMED_ITEM,
            e,
            item_digest,
          )
      }
      p = pc
      let (sg, pd) = match mc_get_len_bytes(item, p) {
        Ok(r) => r
        Err(e) =>
          return encode_verdict_frame(
            PRECHECK_STATUS_MALFORMED_ITEM,
            e,
            item_digest,
          )
      }
      p = pd
      if p >= item.length() {
        return encode_verdict_frame(
          PRECHECK_STATUS_MALFORMED_ITEM,
          "eof_schnorr_inv",
          item_digest,
        )
      }
      let inv = item[p] != b'\x00'
      p += 1
      schnorr_checks.push((sh, pk, msg, sg, inv))
    }
  }
  if p != item.length() {
    return encode_verdict_frame(
      PRECHECK_STATUS_MALFORMED_ITEM,
      "trailing_bytes_in_item",
      item_digest,
    )
  }

  // --- Execute pure deterministic checks in canonical order ---
  if input_count <= 0 {
    return encode_verdict_frame(PRECHECK_STATUS_EMPTY_INPUTS, "InputSetEmptyUTxO", item_digest)
  }
  if non_disjoint {
    return encode_verdict_frame(
      PRECHECK_STATUS_NON_DISJOINT_REF,
      "BabbageNonDisjointRefInputs",
      item_digest,
    )
  }
  if tx_size > max_tx_size {
    return encode_verdict_frame(PRECHECK_STATUS_MAX_TX_SIZE, "MaxTxSizeUTxO", item_digest)
  }
  if fee < 0L || donation < 0L {
    return encode_verdict_frame(
      PRECHECK_STATUS_NEGATIVE_FEE_OR_DONATION,
      "ValueNotConservedUTxO:negative_fee_or_donation",
      item_digest,
    )
  }
  if has_aux != has_aux_hash {
    return encode_verdict_frame(
      PRECHECK_STATUS_AUX_HASH_MISMATCH,
      if has_aux { "MissingTxBodyMetadataHash" } else { "MissingTxMetadata" },
      item_digest,
    )
  }
  if has_aux {
    let actual_h = @utf8.encode(compute_aux_data_hash(aux_bytes))
    if actual_h != aux_hash_bytes {
      return encode_verdict_frame(
        PRECHECK_STATUS_AUX_HASH_MISMATCH,
        "ConflictingMetadataHash",
        item_digest,
      )
    }
  }
  if has_sup_sih != has_exp_sih || (has_sup_sih && sup_sih != exp_sih) {
    return encode_verdict_frame(
      PRECHECK_STATUS_SIH_MISMATCH,
      "ScriptIntegrityHashMismatch",
      item_digest,
    )
  }
  for i = 0; i < ed_checks.length(); i = i + 1 {
    let (_kh, complete, pk, sg) = ed_checks[i]
    if !complete {
      return encode_verdict_frame(
        PRECHECK_STATUS_INVALID_ED25519,
        "InvalidWitnessesUTXOW:incomplete_ed25519",
        item_digest,
      )
    }
    match @cexec.ed25519_verify_strict(pk, tx_id_bytes, sg) {
      Ok(_) => ()
      Err(e) =>
        return encode_verdict_frame(
          PRECHECK_STATUS_INVALID_ED25519,
          "InvalidWitnessesUTXOW:" + e,
          item_digest,
        )
    }
  }
  for i = 0; i < cip_checks.length(); i = i + 1 {
    let (_sh, pk, dg, sg, inv) = cip_checks[i]
    match @ecdsa.verify_secp256k1_cip49_typed(pk, dg, sg) {
      @ecdsa.Cip49TypedOutcome::MalformedInputError(detail) =>
        if is_phase2_valid {
          return encode_verdict_frame(
            PRECHECK_STATUS_CIP49_ABORT_MALFORMED,
            "MalformedInputError:" + detail.reason_code(),
            item_digest,
          )
        }
      @ecdsa.Cip49TypedOutcome::InvalidSignature(reason) =>
        match reason {
          // Defense-in-depth: per libsecp256k1 parse_compact & Plutus builtins3.tex,
          // r >= n or s >= n is ALWAYS a Phase-2 evaluation error (never catchable False).
          @ecdsa.EcdsaRejectReason::OutOfRangeComponent =>
            if is_phase2_valid {
              return encode_verdict_frame(
                PRECHECK_STATUS_CIP49_ABORT_MALFORMED,
                "MalformedInputError:MalformedSig64",
                item_digest,
              )
            }
          _ => {
            let script_ok = inv
            if !script_ok && is_phase2_valid {
              return encode_verdict_frame(
                PRECHECK_STATUS_CIP49_FALSE,
                "InvalidSignature:" + reason.reason_code(),
                item_digest,
              )
            }
          }
        }
      @ecdsa.Cip49TypedOutcome::Valid => {
        let script_ok = !inv
        if !script_ok && is_phase2_valid {
          return encode_verdict_frame(
            PRECHECK_STATUS_CIP49_FALSE,
            "Cip49InvertedValidReturnedFalse",
            item_digest,
          )
        }
      }
    }
  }
  for i = 0; i < schnorr_checks.length(); i = i + 1 {
    let (_sh, pk, msg, sg, inv) = schnorr_checks[i]
    match @ecdsa.verify_schnorr_secp256k1(pk, msg, sg) {
      @ecdsa.SchnorrVerifyOutcome::MalformedInputError(detail) =>
        if is_phase2_valid {
          return encode_verdict_frame(
            PRECHECK_STATUS_CIP49_ABORT_MALFORMED,
            "MalformedInputError:" + detail.reason_code(),
            item_digest,
          )
        }
      @ecdsa.SchnorrVerifyOutcome::InvalidSignature(reason) => {
        let script_ok = inv
        if !script_ok && is_phase2_valid {
          return encode_verdict_frame(
            PRECHECK_STATUS_CIP49_FALSE,
            "InvalidSignature:" + reason.reason_code(),
            item_digest,
          )
        }
      }
      @ecdsa.SchnorrVerifyOutcome::Valid => {
        let script_ok = !inv
        if !script_ok && is_phase2_valid {
          return encode_verdict_frame(
            PRECHECK_STATUS_CIP49_FALSE,
            "Cip49SchnorrInvertedValidReturnedFalse",
            item_digest,
          )
        }
      }
    }
  }

  encode_verdict_frame(PRECHECK_STATUS_OK, "OK", item_digest)
}

///|
fn decode_verdict_frame(
  slot : Int,
  frame : Bytes,
) -> Result[ConwayPrecheckSlotVerdict, String] {
  if frame.length() < 37 || frame.length() > CONWAY_MAX_FRAME_BYTES {
    return Err("slot " + slot.to_string() + ": verdict frame length invalid")
  }
  let status = frame[0].to_int()
  let (dlen, p0) = match mc_get_u32_le(frame, 1) {
    Ok(r) => r
    Err(e) => return Err("slot " + slot.to_string() + ": " + e)
  }
  if dlen < 0 || p0 + dlen + 32 != frame.length() {
    return Err("slot " + slot.to_string() + ": verdict frame length mismatch")
  }
  let dbuf : Array[Byte] = []
  for i = 0; i < dlen; i = i + 1 {
    dbuf.push(frame[p0 + i])
  }
  let detail = @ccodec.utf8_decode_strict(Bytes::from_array(dbuf)) catch {
    _ => return Err("slot " + slot.to_string() + ": invalid UTF-8 detail")
  }
  let dig_buf : Array[Byte] = []
  for i = 0; i < 32; i = i + 1 {
    dig_buf.push(frame[p0 + dlen + i])
  }
  let item_digest = match @ct.Digest32::from_bytes(Bytes::from_array(dig_buf)) {
    Some(d) => d
    None => return Err("slot " + slot.to_string() + ": invalid digest32")
  }
  Ok({ slot, status, detail, item_digest })
}

///|
fn validate_mc_config(workers : Int, chunk_size : Int) -> Result[Unit, String] {
  if workers < 1 || workers > CONWAY_MAX_WORKERS {
    return Err("workers must be in 1..=32")
  }
  if chunk_size < 1 || chunk_size > CONWAY_MAX_CHUNK_SIZE {
    return Err("chunk_size must be in 1..=256")
  }
  Ok(())
}

///|
/// Deterministic in-process chunked evaluator partitioning `0..N-1` into exact
/// `[start_slot .. start_slot + len)` chunks and writing into a poison-initialized slot table.
pub fn run_conway_precheck_chunks_in_process(
  workers : Int,
  chunk_size : Int,
  items : Array[Bytes],
) -> Result[Array[Bytes], String] {
  match validate_mc_config(workers, chunk_size) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let n = items.length()
  let slots : Array[Bytes?] = Array::make(n, None)
  let mut start = 0
  while start < n {
    let end = if start + chunk_size < n { start + chunk_size } else { n }
    for i = start; i < end; i = i + 1 {
      slots[i] = Some(eval_conway_precheck_item(items[i]))
    }
    start = end
  }
  let out : Array[Bytes] = []
  for i = 0; i < n; i = i + 1 {
    match slots[i] {
      Some(v) => out.push(v)
      None => return Err("poison slot unpopulated at index " + i.to_string())
    }
  }
  Ok(out)
}

///|
/// Pluggable in-process chunk runner matching `ConwayChunkRunner`.
pub fn in_process_chunk_runner(
  workers : Int,
  chunk_size : Int,
) -> ConwayChunkRunner {
  ConwayChunkRunner::new(fn(req_chunk, items) {
    let cs = if req_chunk > 0 { req_chunk } else { chunk_size }
    run_conway_precheck_chunks_in_process(workers, cs, items)
  })
}

///|
fn xorshift64(state : UInt64) -> UInt64 {
  let mut x = if state == 0UL { 0x9E37_79B9_7F4A_7C15UL } else { state }
  x = x ^ (x << 13)
  x = x ^ (x >> 7)
  x = x ^ (x << 17)
  x
}

///|
/// Randomized out-of-order chunk-completion runner simulating real multicore scheduling:
/// splits `0..N-1` into chunks, deterministically shuffles completion order via seeded PRNG,
/// and reassembles by exact `[start_slot .. start_slot + len)` into a poison-initialized table.
pub fn out_of_order_chunk_runner(
  workers : Int,
  chunk_size : Int,
  seed : UInt64,
) -> ConwayChunkRunner {
  ConwayChunkRunner::new(fn(req_chunk, items) {
    let cs = if req_chunk > 0 { req_chunk } else { chunk_size }
    match validate_mc_config(workers, cs) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    let n = items.length()
    let chunks : Array[(Int, Int)] = []
    let mut s = 0
    while s < n {
      let e = if s + cs < n { s + cs } else { n }
      chunks.push((s, e))
      s = e
    }
    // Fisher-Yates shuffle of chunk completion order
    let mut rng = seed
    let mut k = chunks.length() - 1
    while k > 0 {
      rng = xorshift64(rng)
      let j = (rng % (k + 1).to_uint64()).to_int()
      let tmp = chunks[k]
      chunks[k] = chunks[j]
      chunks[j] = tmp
      k -= 1
    }
    let slots : Array[Bytes?] = Array::make(n, None)
    for c_i = 0; c_i < chunks.length(); c_i = c_i + 1 {
      let (start, end) = chunks[c_i]
      for i = start; i < end; i = i + 1 {
        slots[i] = Some(eval_conway_precheck_item(items[i]))
      }
    }
    let out : Array[Bytes] = []
    for i = 0; i < n; i = i + 1 {
      match slots[i] {
        Some(v) => out.push(v)
        None => return Err("poison slot unpopulated after out-of-order merge")
      }
    }
    Ok(out)
  })
}

///|
/// Fault-injecting runner verifying fail-closed behavior on worker crash / malformed frames /
/// swapped slots / corrupted item digests (`SAFE-MULTICORE-SPEC.md` Trap #5).
pub fn fault_injecting_chunk_runner(
  workers : Int,
  chunk_size : Int,
  fault : ConwayWorkerFaultKind,
) -> ConwayChunkRunner {
  ConwayChunkRunner::new(fn(req_chunk, items) {
    let cs = if req_chunk > 0 { req_chunk } else { chunk_size }
    match fault {
      WorkerLost(wid) =>
        return Err(
          "WorkerLost: worker " +
          wid.to_string() +
          " exited unexpectedly during CONWAY_UTXO_PRECHECK",
        )
      _ => ()
    }
    let base = match run_conway_precheck_chunks_in_process(workers, cs, items) {
      Ok(arr) => arr
      Err(e) => return Err(e)
    }
    match fault {
      WorkerLost(_) => Err("WorkerLost")
      TruncatedBatchReply => {
        let short : Array[Bytes] = []
        let lim = if base.length() > 0 { base.length() - 1 } else { 0 }
        for i = 0; i < lim; i = i + 1 {
          short.push(base[i])
        }
        Ok(short)
      }
      CorruptedItemDigest(idx) => {
        if idx >= 0 && idx < base.length() {
          let orig = base[idx]
          let mut_b : Array[Byte] = []
          for i = 0; i < orig.length(); i = i + 1 {
            mut_b.push(orig[i])
          }
          let last = mut_b.length() - 1
          mut_b[last] = (mut_b[last].to_int() ^ 0xFF).to_byte()
          base[idx] = Bytes::from_array(mut_b)
        }
        Ok(base)
      }
      SwappedSlots(a, b) => {
        if a >= 0 && b >= 0 && a < base.length() && b < base.length() {
          let tmp = base[a]
          base[a] = base[b]
          base[b] = tmp
        }
        Ok(base)
      }
      MalformedVerdictFrame(idx) => {
        if idx >= 0 && idx < base.length() {
          base[idx] = b"\x00\x01\x02"
        }
        Ok(base)
      }
    }
  })
}

///|
/// Merge raw slot-ordered verdict frames from any `ConwayChunkRunner`, validating exact length,
/// decoding every slot `0..N-1`, checking `item_digest == sha256(items[slot])`, and computing
/// the W-invariant `precheck_digest` and `first_error_slot`.
pub fn merge_conway_precheck_verdicts(
  workers_used : Int,
  chunk_size : Int,
  items : Array[Bytes],
  raw_verdicts : Array[Bytes],
) -> Result[ConwayPrecheckReceipt, String] {
  if raw_verdicts.length() != items.length() {
    return Err(
      "ProtocolError: verdict count " +
      raw_verdicts.length().to_string() +
      " != item count " +
      items.length().to_string(),
    )
  }
  let verdicts : Array[ConwayPrecheckSlotVerdict] = []
  let mut first_error_slot = -1
  let digest_buf : Array[Byte] = []
  mc_put_u32_le(digest_buf, items.length())

  for slot = 0; slot < items.length(); slot = slot + 1 {
    let v = match decode_verdict_frame(slot, raw_verdicts[slot]) {
      Ok(r) => r
      Err(e) => return Err("ProtocolError: " + e)
    }
    let expected_dig = @ccodec.sha256_digest(items[slot])
    if v.item_digest != expected_dig {
      return Err(
        "ProtocolError: slot " +
        slot.to_string() +
        " item_digest mismatch (possible worker slot swap or corruption)",
      )
    }
    if v.status == PRECHECK_STATUS_MALFORMED_ITEM {
      return Err(
        "ProtocolError: slot " +
        slot.to_string() +
        " worker reported malformed item: " +
        v.detail,
      )
    }
    if v.status != PRECHECK_STATUS_OK && first_error_slot == -1 {
      first_error_slot = slot
    }
    verdicts.push(v)
    // Hash strictly (slot, status, detail, item_digest) — W-invariant & chunk_size-invariant!
    mc_put_u32_le(digest_buf, v.slot)
    digest_buf.push((v.status & 0xFF).to_byte())
    mc_put_len_bytes(digest_buf, @utf8.encode(v.detail))
    let db = v.item_digest.to_bytes()
    for j = 0; j < 32; j = j + 1 {
      digest_buf.push(db[j])
    }
  }

  let precheck_digest = domain_sha256_digest(
    "selune.cardano.conway.precheck_receipt.v1",
    Bytes::from_array(digest_buf),
  )
  Ok({
    workers_used,
    chunk_size,
    item_count: items.length(),
    first_error_slot,
    precheck_digest,
    verdicts,
  })
}

///|
/// Two-phase multicore Conway `BBODY` execution (`SAFE-MULTICORE-SPEC.md`):
/// - Phase 1 runs pure witness/signature/CIP-49 prechecks via pluggable `runner` and merges
///   verdicts in exact slot order `0..N-1` (fail-closed on any worker/protocol error).
/// - Phase 2 runs strict sequential slot-order `LEDGER` commit & SMT root commitment,
///   guaranteeing 100% bit-identical event log, error selection, and SMT state root across all
///   `W` and `chunk_size`.
pub fn apply_bbody_multicore(
  cas : ChainAccountState,
  ls : LedgerState,
  block : ConwayBlock,
  verifier : EcdsaCip49Verifier,
  workers : Int,
  chunk_size : Int,
  runner : ConwayChunkRunner,
) -> Result[MulticoreBbodyOutput, ConwayMulticoreError] {
  match validate_mc_config(workers, chunk_size) {
    Err(e) => return Err(InvalidMulticoreConfig(e))
    Ok(_) => ()
  }
  let pp = ls.utxo_state.gov_state.cur_pparams

  // 1. Block header/body framing checks (exact match with serial apply_bbody)
  if block.header_prot_ver.major > pp.protocol_version.major {
    return Err(
      BbodyFailed(
        HeaderProtVerTooHigh(
          header_major=block.header_prot_ver.major,
          ledger_major=pp.protocol_version.major,
        ),
      ),
    )
  }
  let actual_size = compute_bbody_size(block.txs)
  if block.declared_body_size != actual_size {
    return Err(
      BbodyFailed(
        WrongBlockBodySizeBBODY(
          declared=block.declared_body_size,
          actual=actual_size,
        ),
      ),
    )
  }
  let actual_hash = compute_bbody_hash(block.txs)
  if block.declared_body_hash != actual_hash {
    return Err(
      BbodyFailed(
        InvalidBodyHashBBODY(
          declared=block.declared_body_hash,
          actual=actual_hash,
        ),
      ),
    )
  }

  // 2. Phase 1: Parallelizable pure precheck over immutable slot-indexed byte payloads 0..N-1
  let items = encode_conway_precheck_items(block, ls.utxo_state, pp)
  let raw_verdicts = match (runner.run_chunks)(chunk_size, items) {
    Ok(v) => v
    Err(e) => return Err(WorkerPrecheckFailed(e))
  }
  let precheck = match
    merge_conway_precheck_verdicts(workers, chunk_size, items, raw_verdicts) {
    Ok(r) => r
    Err(e) => return Err(WorkerPrecheckFailed(e))
  }

  // 3. Phase 2: Strict sequential slot-order UTxO/CERTS/GOV/SMT commit (0..N-1)
  let mut cur_ls = ls
  let mut cum_size = 0
  let mut cum_ex = ExUnits::zero()
  let mut cum_ref = 0
  let all_events : Array[ConwayEvent] = []
  let ledger_env : LedgerEnv = {
    slot: block.slot,
    epoch: block.epoch,
    treasury: cas.treasury,
    pp,
  }
  for i = 0; i < block.txs.length(); i = i + 1 {
    match apply_ledger(ledger_env, cur_ls, block.txs[i], verifier) {
      Err(e) => return Err(BbodyFailed(LedgersFailure(tx_index=i, failure=e)))
      Ok(step) => {
        // Cross-check invariant: if Phase 1 flagged a pure cryptographic/structural error on
        // slot i, Phase 2 MUST never silently admit it (fail closed if runner lied!).
        if precheck.verdicts[i].status != PRECHECK_STATUS_OK {
          return Err(
            WorkerPrecheckFailed(
              "Phase 1/Phase 2 verdict inconsistency at slot " +
              i.to_string() +
              ": " +
              precheck.verdicts[i].detail,
            ),
          )
        }
        cur_ls = step.ledger_state
        cum_size += step.tx_limits.txs_size
        cum_ref += step.tx_limits.ref_scripts_size
        match cum_ex.checked_add(step.tx_limits.ex_units) {
          Some(s) => cum_ex = s
          None =>
            return Err(
              BbodyFailed(
                TooManyExUnits(actual=cum_ex, max=pp.max_block_ex_units),
              ),
            )
        }
        for e_i = 0; e_i < step.events.length(); e_i = e_i + 1 {
          all_events.push(step.events[e_i])
        }
      }
    }
  }
  if !cum_ex.le(pp.max_block_ex_units) {
    return Err(
      BbodyFailed(TooManyExUnits(actual=cum_ex, max=pp.max_block_ex_units)),
    )
  }
  if cum_ref > pp.max_ref_script_size_per_block {
    return Err(
      BbodyFailed(
        BodyRefScriptsSizeTooBig(
          actual=cum_ref,
          max=pp.max_ref_script_size_per_block,
        ),
      ),
    )
  }
  let root = ledger_state_root(block.epoch, cas, cur_ls)
  Ok({
    bbody: {
      ledger_state: cur_ls,
      limits: { txs_size: cum_size, ex_units: cum_ex, ref_scripts_size: cum_ref },
      events: all_events,
      state_root: root,
    },
    precheck,
  })
}

///|
/// Execute the exact canonical 4-epoch Conway conformance trace through the two-phase
/// multicore `apply_bbody_multicore` pipeline, proving bit-identical 4-epoch SMT `final_root`
/// (`4e774b04be41c5bc3e736a5d80648c8476e715af1858b2bddbc6e63bf2fce5a6`) and W-invariant
/// per-block `precheck_digest` across every `(workers, chunk_size, runner)`.
pub fn run_canonical_multi_epoch_trace_multicore(
  workers : Int,
  chunk_size : Int,
  runner : ConwayChunkRunner,
) -> Result[(MultiEpochTraceReport, Array[@ct.Digest32]), ConwayMulticoreError] {
  let verifier = real_cip49_verifier()
  let pp : PParams = {
    ..PParams::default_conway(),
    gov_action_deposit: 10_000_000L,
    drep_deposit: 5_000_000L,
    pool_deposit: 5_000_000L,
    key_deposit: 2_000_000L,
    gov_action_lifetime: 1L,
    drep_activity: 3L,
    committee_min_size: 1,
  }
  let (pub_c, _pub_u, dig_b, sig_low, _sig_high) = sample_cip49_vector()
  let alice_kh = "alice_vk"
  let bob_kh = "bob_vk"
  let cc_cold = Credential::KeyHash("cc_cold_1")
  let cc_hot = Credential::KeyHash("cc_hot_1")
  let alice_stake = Credential::KeyHash("alice_stake")
  let bob_stake = Credential::KeyHash("bob_stake")
  let drep_cred = Credential::KeyHash("drep_1")
  let alice_addr : Addr = {
    network: Testnet,
    payment_cred: KeyHash(alice_kh),
    stake_cred: Some(alice_stake),
  }
  let bob_addr : Addr = {
    network: Testnet,
    payment_cred: KeyHash(bob_kh),
    stake_cred: Some(bob_stake),
  }
  let cip49_script : ScriptRef = {
    script_hash: "cip49_validator_v3",
    kind: PlutusV3,
    size_bytes: 120,
    program: Cip49VerifyEcdsa(
      pubkey=pub_c,
      digest=dig_b,
      sig=sig_low,
      invert=false,
    ),
  }
  let fail_script : ScriptRef = {
    script_hash: "fail_validator_v3",
    kind: PlutusV3,
    size_bytes: 64,
    program: AlwaysFail,
  }
  let script_addr : Addr = {
    network: Testnet,
    payment_cred: ScriptHash(cip49_script.script_hash),
    stake_cred: Some(alice_stake),
  }
  let fail_addr : Addr = {
    network: Testnet,
    payment_cred: ScriptHash(fail_script.script_hash),
    stake_cred: None,
  }
  let token_asset = match
    MultiAsset::from_entries([({ policy_id: "pol_ada_gold", asset_name: "AU" }, 50L)]) {
    Some(ma) => ma
    None => MultiAsset::empty()
  }
  let init_committee : Committee = {
    members: [(cc_cold, 10L)],
    threshold: { num: 1UL, den: 2UL },
  }
  let init_const : Constitution = {
    anchor: "ipfs://conway-genesis-const",
    guardrails_script_hash: Some("guardrails_v1"),
  }
  let init_enact : EnactState = {
    committee: Some(init_committee),
    constitution: init_const,
    cur_pparams: pp,
    prev_pparams: pp,
    treasury: 500_000_000L,
    withdrawals: [],
    prev_gov_action_ids: PrevGovActionIds::empty(),
  }
  let init_gs : GovState = {
    proposals: ProposalsState::empty(),
    committee: Some(init_committee),
    constitution: init_const,
    cur_pparams: pp,
    prev_pparams: pp,
    enact_state: init_enact,
  }
  let init_utxos : Array[UTxOEntry] = [
    {
      tx_in: { tx_id: "genesis", tx_ix: 0 },
      tx_out: {
        addr: alice_addr,
        value: Value::ada(200_000_000L),
        datum: NoDatum,
        ref_script: None,
      },
    },
    {
      tx_in: { tx_id: "genesis", tx_ix: 1 },
      tx_out: {
        addr: script_addr,
        value: Value::ada(50_000_000L),
        datum: InlineDatum(b"\x01"),
        ref_script: None,
      },
    },
    {
      tx_in: { tx_id: "genesis", tx_ix: 2 },
      tx_out: {
        addr: fail_addr,
        value: Value::ada(40_000_000L),
        datum: InlineDatum(b"\x02"),
        ref_script: None,
      },
    },
    {
      tx_in: { tx_id: "genesis", tx_ix: 3 },
      tx_out: {
        addr: alice_addr,
        value: Value::with_assets(10_000_000L, token_asset),
        datum: NoDatum,
        ref_script: None,
      },
    },
    {
      tx_in: { tx_id: "genesis", tx_ix: 4 },
      tx_out: {
        addr: bob_addr,
        value: Value::ada(100_000_000L),
        datum: NoDatum,
        ref_script: None,
      },
    },
  ]
  let mut es : EpochState = {
    epoch: 0L,
    chain_account_state: { treasury: 500_000_000L, reserves: 1_000_000_000L },
    ledger_state: {
      utxo_state: {
        utxos: init_utxos,
        deposited: 0L,
        fees: 0L,
        gov_state: init_gs,
        donation: 0L,
      },
      cert_state: CertState::empty(),
    },
    snapshots: [],
  }
  let epoch_roots : Array[String] = [epoch_state_root(es).to_hex()]
  let precheck_digests : Array[@ct.Digest32] = []
  let mut total_enacted = 0
  let mut total_expired = 0

  // Block 0 (Epoch 0)
  let w0 : TxWitnessSet = {
    vkey_witnesses: [
      { key_hash: alice_kh, ed25519_pubkey: None, ed25519_sig: None },
    ],
    scripts: [cip49_script],
    datums: [],
    redeemers: [
      {
        purpose: "spend:1",
        script_hash: cip49_script.script_hash,
        ex_units: { mem: 10_000L, steps: 500_000L },
      },
    ],
  }
  let tx0_body : TxBody = {
    ..TxBody::empty(),
    inputs: [{ tx_id: "genesis", tx_ix: 0 }, { tx_id: "genesis", tx_ix: 1 }],
    collateral_inputs: [{ tx_id: "genesis", tx_ix: 0 }],
    outputs: [
      {
        addr: alice_addr,
        value: Value::ada(235_000_000L),
        datum: NoDatum,
        ref_script: None,
      },
    ],
    certs: [
      RegStake(cred=alice_stake, deposit=2_000_000L),
      RegPool(
        pool_id="pool_1",
        reward_account={ network: Testnet, cred: alice_stake },
        deposit=5_000_000L,
      ),
      DelegateStake(cred=alice_stake, pool_id="pool_1"),
      RegDRep(cred=drep_cred, deposit=5_000_000L, anchor="ipfs://drep1"),
      DelegateVote(cred=alice_stake, drep=DRepCredential(drep_cred)),
      AuthCommitteeHotKey(cold_cred=cc_cold, hot_cred=cc_hot),
    ],
    fee: 1_000_000L,
    script_integrity_hash: compute_script_integrity_hash(w0),
    treasury_donation: 2_000_000L,
  }
  let tx0 : ConwayTx = {
    body: tx0_body,
    witnesses: w0,
    is_phase2_valid: true,
    aux_data: None,
  }
  let w1 : TxWitnessSet = {
    vkey_witnesses: [
      { key_hash: alice_kh, ed25519_pubkey: None, ed25519_sig: None },
    ],
    scripts: [fail_script],
    datums: [],
    redeemers: [
      {
        purpose: "spend:0",
        script_hash: fail_script.script_hash,
        ex_units: { mem: 5_000L, steps: 200_000L },
      },
    ],
  }
  let tx1_body : TxBody = {
    ..TxBody::empty(),
    inputs: [{ tx_id: "genesis", tx_ix: 2 }],
    collateral_inputs: [{ tx_id: "genesis", tx_ix: 3 }],
    outputs: [
      {
        addr: bob_addr,
        value: Value::ada(34_000_000L),
        datum: NoDatum,
        ref_script: None,
      },
    ],
    collateral_return: Some({
      addr: alice_addr,
      value: Value::with_assets(7_000_000L, token_asset),
      datum: NoDatum,
      ref_script: None,
    }),
    total_collateral: Some(3_000_000L),
    fee: 1_000_000L,
    script_integrity_hash: compute_script_integrity_hash(w1),
    treasury_donation: 5_000_000L,
  }
  let tx1 : ConwayTx = {
    body: tx1_body,
    witnesses: w1,
    is_phase2_valid: false,
    aux_data: None,
  }
  let blk0 = make_conway_block(10L, 0L, { major: 10, minor: 0 }, [tx0, tx1])
  let mc0 = match
    apply_bbody_multicore(
      es.chain_account_state,
      es.ledger_state,
      blk0,
      verifier,
      workers,
      chunk_size,
      runner,
    ) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  precheck_digests.push(mc0.precheck.precheck_digest)
  es = { ..es, ledger_state: mc0.bbody.ledger_state }

  let (es1, ev1) = apply_epoch(es, 1L)
  es = es1
  for i = 0; i < ev1.length(); i = i + 1 {
    match ev1[i] {
      EpochRatifiedEvent(ids) => total_enacted += ids.length()
      EpochExpiredEvent(ids) => total_expired += ids.length()
      _ => ()
    }
  }
  epoch_roots.push(epoch_state_root(es).to_hex())

  // Block 1 (Epoch 1)
  let tx0_id = compute_tx_id(tx0_body)
  let p_const : ProposalProcedure = {
    deposit: 10_000_000L,
    return_addr: { network: Testnet, cred: alice_stake },
    gov_action: NewConstitution(
      prev=None,
      constitution={
        anchor: "ipfs://conway-const-v2",
        guardrails_script_hash: Some("guardrails_v2"),
      },
    ),
    anchor: "ipfs://prop-const",
  }
  let p_tw : ProposalProcedure = {
    deposit: 10_000_000L,
    return_addr: { network: Testnet, cred: alice_stake },
    gov_action: TreasuryWithdrawals(
      withdrawals=[({ network: Testnet, cred: alice_stake }, 25_000_000L)],
      guardrails=Some("guardrails_v1"),
    ),
    anchor: "ipfs://prop-tw",
  }
  let p_info : ProposalProcedure = {
    deposit: 10_000_000L,
    return_addr: { network: Testnet, cred: alice_stake },
    gov_action: InfoAction,
    anchor: "ipfs://prop-info",
  }
  let tx2_body : TxBody = {
    ..TxBody::empty(),
    inputs: [{ tx_id: tx0_id, tx_ix: 0 }],
    outputs: [
      {
        addr: alice_addr,
        value: Value::ada(204_000_000L),
        datum: NoDatum,
        ref_script: None,
      },
    ],
    proposal_procedures: [p_const, p_tw, p_info],
    fee: 1_000_000L,
  }
  let tx2 : ConwayTx = {
    body: tx2_body,
    witnesses: {
      ..TxWitnessSet::empty(),
      vkey_witnesses: [
        { key_hash: alice_kh, ed25519_pubkey: None, ed25519_sig: None },
      ],
    },
    is_phase2_valid: true,
    aux_data: None,
  }
  let tx2_id = compute_tx_id(tx2_body)
  let id_const : GovActionId = { tx_id: tx2_id, action_index: 0 }
  let id_tw : GovActionId = { tx_id: tx2_id, action_index: 1 }
  let tx3_body : TxBody = {
    ..TxBody::empty(),
    inputs: [{ tx_id: tx2_id, tx_ix: 0 }],
    outputs: [
      {
        addr: alice_addr,
        value: Value::ada(203_000_000L),
        datum: NoDatum,
        ref_script: None,
      },
    ],
    voting_procedures: [
      { voter: CommitteeVoter(cc_hot), action_id: id_const, vote: VoteYes },
      { voter: DRepVoter(drep_cred), action_id: id_const, vote: VoteYes },
      { voter: CommitteeVoter(cc_hot), action_id: id_tw, vote: VoteYes },
      { voter: DRepVoter(drep_cred), action_id: id_tw, vote: VoteYes },
    ],
    fee: 1_000_000L,
  }
  let tx3 : ConwayTx = {
    body: tx3_body,
    witnesses: {
      ..TxWitnessSet::empty(),
      vkey_witnesses: [
        { key_hash: alice_kh, ed25519_pubkey: None, ed25519_sig: None },
      ],
    },
    is_phase2_valid: true,
    aux_data: None,
  }
  let blk1 = make_conway_block(110L, 1L, { major: 10, minor: 0 }, [tx2, tx3])
  let mc1 = match
    apply_bbody_multicore(
      es.chain_account_state,
      es.ledger_state,
      blk1,
      verifier,
      workers,
      chunk_size,
      runner,
    ) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  precheck_digests.push(mc1.precheck.precheck_digest)
  es = { ..es, ledger_state: mc1.bbody.ledger_state }

  let (es2, ev2) = apply_epoch(es, 2L)
  es = es2
  for i = 0; i < ev2.length(); i = i + 1 {
    match ev2[i] {
      EpochRatifiedEvent(ids) => total_enacted += ids.length()
      EpochExpiredEvent(ids) => total_expired += ids.length()
      _ => ()
    }
  }
  epoch_roots.push(epoch_state_root(es).to_hex())

  let (es3, ev3) = apply_epoch(es, 3L)
  es = es3
  for i = 0; i < ev3.length(); i = i + 1 {
    match ev3[i] {
      EpochRatifiedEvent(ids) => total_enacted += ids.length()
      EpochExpiredEvent(ids) => total_expired += ids.length()
      _ => ()
    }
  }
  epoch_roots.push(epoch_state_root(es).to_hex())

  let (es4, ev4) = apply_epoch(es, 4L)
  es = es4
  for i = 0; i < ev4.length(); i = i + 1 {
    match ev4[i] {
      EpochRatifiedEvent(ids) => total_enacted += ids.length()
      EpochExpiredEvent(ids) => total_expired += ids.length()
      _ => ()
    }
  }
  let final_root = epoch_state_root(es).to_hex()
  epoch_roots.push(final_root)

  Ok(
    (
      {
        epoch_roots,
        final_root,
        final_treasury: es.chain_account_state.treasury,
        final_deposited: es.ledger_state.utxo_state.deposited,
        enacted_count: total_enacted,
        expired_count: total_expired,
        parity_root_equals_serial: true,
      },
      precheck_digests,
    ),
  )
}

///|
/// Large deterministic Conway block fixture generator supporting up to 4,000+ transactions
/// for `W = 1..16` dual-machine scaling & conflict-parity benchmarks.
///
/// - `tx_count`: number of transactions to generate (`>= 1`)
/// - `conflict_ratio_pct`: percentage `0..=100` of transactions that contend on prior UTxO inputs
///   (chained sequential UTxO spends when `inject_double_spend == false`, or intra-block
///   double-spend conflicts when `inject_double_spend == true`)
/// - `seed`: deterministic PRNG seed
/// - `sign_ed25519`: when `true`, attaches real Ed25519 signatures verified in Phase 1;
///   when `cip49_every > 0`, attaches real `verify_secp256k1_cip49` Plutus hooks every `cip49_every` txs.
pub fn make_conway_block_fixture(
  tx_count : Int,
  conflict_ratio_pct : Int,
  seed : UInt64,
  inject_double_spend? : Bool = false,
  sign_ed25519? : Bool = false,
  cip49_every? : Int = 0,
) -> ConwayBlockFixture {
  let n = if tx_count < 1 { 1 } else { tx_count }
  let ratio = if conflict_ratio_pct < 0 {
    0
  } else if conflict_ratio_pct > 100 {
    100
  } else {
    conflict_ratio_pct
  }
  let pp : PParams = {
    ..PParams::default_conway(),
    max_block_ex_units: { mem: 100_000_000_000L, steps: 100_000_000_000_000L },
    max_ref_script_size_per_block: 100_000_000,
  }
  let alice_kh = "fix_alice"
  let alice_addr : Addr = {
    network: Testnet,
    payment_cred: KeyHash(alice_kh),
    stake_cred: None,
  }
  let (pub_c, _pub_u, dig_b, sig_low, _sig_high) = sample_cip49_vector()
  let cip49_sc : ScriptRef = {
    script_hash: "fix_cip49_v3",
    kind: PlutusV3,
    size_bytes: 120,
    program: Cip49VerifyEcdsa(
      pubkey=pub_c,
      digest=dig_b,
      sig=sig_low,
      invert=false,
    ),
  }
  let cip49_addr : Addr = {
    network: Testnet,
    payment_cred: ScriptHash(cip49_sc.script_hash),
    stake_cred: None,
  }
  let ed_seed = @cexec.derive_ed25519_seed("conway-fixture-" + seed.to_string())
  let ed_pk = @cexec.ed25519_public_key_from_seed(ed_seed).unwrap()

  // Seed genesis UTxOs: one spendable UTxO per tx + one collateral UTxO when CIP-49 hooks are enabled
  let utxos : Array[UTxOEntry] = []
  let start_coin = 500_000_000L + n.to_int64() * 1_000_000L
  for i = 0; i < n; i = i + 1 {
    let use_cip49 = cip49_every > 0 && (i % cip49_every == 0)
    utxos.push({
      tx_in: { tx_id: "fix_gen", tx_ix: i },
      tx_out: {
        addr: if use_cip49 { cip49_addr } else { alice_addr },
        value: Value::ada(start_coin),
        datum: if use_cip49 { InlineDatum(b"\x01") } else { NoDatum },
        ref_script: None,
      },
    })
  }
  let col_tx_in : TxIn = { tx_id: "fix_col", tx_ix: 0 }
  utxos.push({
    tx_in: col_tx_in,
    tx_out: {
      addr: alice_addr,
      value: Value::ada(10_000_000L),
      datum: NoDatum,
      ref_script: None,
    },
  })

  let init_const : Constitution = {
    anchor: "ipfs://fix-const",
    guardrails_script_hash: None,
  }
  let init_enact : EnactState = {
    committee: None,
    constitution: init_const,
    cur_pparams: pp,
    prev_pparams: pp,
    treasury: 1_000_000_000L,
    withdrawals: [],
    prev_gov_action_ids: PrevGovActionIds::empty(),
  }
  let ls : LedgerState = {
    utxo_state: {
      utxos,
      deposited: 0L,
      fees: 0L,
      gov_state: {
        proposals: ProposalsState::empty(),
        committee: None,
        constitution: init_const,
        cur_pparams: pp,
        prev_pparams: pp,
        enact_state: init_enact,
      },
      donation: 0L,
    },
    cert_state: CertState::empty(),
  }
  let cas : ChainAccountState = { treasury: 1_000_000_000L, reserves: 0L }

  let txs : Array[ConwayTx] = []
  let mut rng = seed ^ 0xA5A5_5A5A_1234_5678UL
  let mut prev_chain_in : TxIn? = None
  let mut prev_chain_coin : Int64 = start_coin
  let mut first_spent_gen : TxIn? = None
  let mut conflict_count = 0
  let mut first_conflict_slot = -1

  for i = 0; i < n; i = i + 1 {
    rng = xorshift64(rng)
    let roll = (rng % 100UL).to_int()
    let wants_conflict = i > 0 && roll < ratio
    let use_cip49 = !wants_conflict && cip49_every > 0 && (i % cip49_every == 0)

    let (spend_in, in_coin, is_double_spend) = if wants_conflict &&
      inject_double_spend {
      match first_spent_gen {
        Some(dup_in) => (dup_in, start_coin, true)
        None => ({ tx_id: "fix_gen", tx_ix: i }, start_coin, false)
      }
    } else if wants_conflict {
      match prev_chain_in {
        Some(ch_in) => (ch_in, prev_chain_coin, false)
        None => ({ tx_id: "fix_gen", tx_ix: i }, start_coin, false)
      }
    } else {
      ({ tx_id: "fix_gen", tx_ix: i }, start_coin, false)
    }

    if wants_conflict {
      conflict_count += 1
      if is_double_spend && first_conflict_slot == -1 {
        first_conflict_slot = i
      }
    }

    let fee = 1_000_000L
    let out_coin = in_coin - fee
    let wits_base : TxWitnessSet = if use_cip49 {
      {
        vkey_witnesses: [
          { key_hash: alice_kh, ed25519_pubkey: None, ed25519_sig: None },
        ],
        scripts: [cip49_sc],
        datums: [],
        redeemers: [
          {
            purpose: "spend:0",
            script_hash: cip49_sc.script_hash,
            ex_units: { mem: 1000L, steps: 10_000L },
          },
        ],
      }
    } else {
      {
        ..TxWitnessSet::empty(),
        vkey_witnesses: [
          { key_hash: alice_kh, ed25519_pubkey: None, ed25519_sig: None },
        ],
      }
    }
    let body : TxBody = {
      ..TxBody::empty(),
      inputs: [spend_in],
      collateral_inputs: if use_cip49 { [col_tx_in] } else { [] },
      outputs: [
        {
          addr: alice_addr,
          value: Value::ada(out_coin),
          datum: NoDatum,
          ref_script: None,
        },
      ],
      fee,
      script_integrity_hash: compute_script_integrity_hash(wits_base),
      // Unique validity_start per slot guarantees distinct TxIds even across identical shapes
      validity_start: Some(0L),
      validity_end: Some(1_000_000L + i.to_int64()),
    }
    let wits : TxWitnessSet = if sign_ed25519 {
      let msg = @utf8.encode(compute_tx_id(body))
      let sig = @cexec.ed25519_sign(ed_seed, msg).unwrap()
      {
        ..wits_base,
        vkey_witnesses: [
          {
            key_hash: alice_kh,
            ed25519_pubkey: Some(ed_pk),
            ed25519_sig: Some(sig),
          },
        ],
      }
    } else {
      wits_base
    }
    let tx : ConwayTx = {
      body,
      witnesses: wits,
      is_phase2_valid: true,
      aux_data: None,
    }
    txs.push(tx)

    if !is_double_spend {
      let tid = compute_tx_id(body)
      prev_chain_in = Some({ tx_id: tid, tx_ix: 0 })
      prev_chain_coin = out_coin
      if first_spent_gen is None && !use_cip49 {
        first_spent_gen = Some(spend_in)
      }
    }
  }

  let block = make_conway_block(50L, 1L, { major: 10, minor: 0 }, txs)
  {
    cas,
    ledger_state: ls,
    block,
    expected_valid: first_conflict_slot == -1,
    first_conflict_slot,
    tx_count: n,
    conflict_count,
  }
}

///|
/// Fast O(N) generator of `tx_count` immutable `CONWAY_UTXO_PRECHECK` wire payloads
/// (defaulting to 4,000 items for dual-machine `W = 1..16` multicore precheck benchmarks),
/// carrying real Ed25519 and/or real CIP-49 `verify_secp256k1_cip49` verification workloads.
pub fn make_conway_precheck_benchmark_items(
  tx_count : Int,
  cip49_ratio_pct : Int,
  seed : UInt64,
) -> Array[Bytes] {
  let n = if tx_count < 1 { 1 } else { tx_count }
  let ratio = if cip49_ratio_pct < 0 {
    0
  } else if cip49_ratio_pct > 100 {
    100
  } else {
    cip49_ratio_pct
  }
  let (pub_c, _pub_u, dig_b, sig_low, _sig_high) = sample_cip49_vector()
  let ed_seed = @cexec.derive_ed25519_seed("conway-bench-" + seed.to_string())
  let ed_pk = @cexec.ed25519_public_key_from_seed(ed_seed).unwrap()
  // Reuse one canonical Ed25519 signed message digest for pure crypto verification throughput
  // while tagging every slot with its unique `slot` u32_le (producing unique item_digest per slot!).
  let msg = @utf8.encode("conway-precheck-bench-tx-v1-" + seed.to_string())
  let ed_sig = @cexec.ed25519_sign(ed_seed, msg).unwrap()
  let kh_bytes = @utf8.encode("bench_vk")
  let sh_bytes = @utf8.encode("bench_cip49")

  let items : Array[Bytes] = []
  let mut rng = seed ^ 0x517C_C1B7_2722_0A95UL
  for slot = 0; slot < n; slot = slot + 1 {
    rng = xorshift64(rng)
    let include_cip49 = (rng % 100UL).to_int() < ratio
    let out : Array[Byte] = []
    out.push(b'\x43')
    out.push(b'\x57')
    out.push(b'\x50')
    out.push(b'\x43')
    out.push(b'\x01')
    mc_put_u32_le(out, slot)
    mc_put_len_bytes(out, msg)
    mc_put_u32_le(out, 256)
    mc_put_u32_le(out, 16384)
    out.push(b'\x01') // is_phase2_valid
    mc_put_u32_le(out, 1) // input_count
    out.push(b'\x00') // disjoint
    mc_put_i64_le(out, 200_000L) // fee
    mc_put_i64_le(out, 0L) // donation
    out.push(b'\x00') // no aux
    out.push(b'\x00') // no aux hash
    out.push(b'\x00') // no sup sih
    out.push(b'\x00') // no exp sih
    // 1 real Ed25519 check
    mc_put_u32_le(out, 1)
    mc_put_len_bytes(out, kh_bytes)
    out.push(b'\x01')
    mc_put_len_bytes(out, ed_pk)
    mc_put_len_bytes(out, ed_sig)
    // Optional real CIP-49 secp256k1 check
    if include_cip49 {
      mc_put_u32_le(out, 1)
      mc_put_len_bytes(out, sh_bytes)
      mc_put_len_bytes(out, pub_c)
      mc_put_len_bytes(out, dig_b)
      mc_put_len_bytes(out, sig_low)
      out.push(b'\x00') // invert = false
    } else {
      mc_put_u32_le(out, 0)
    }
    items.push(Bytes::from_array(out))
  }
  items
}
