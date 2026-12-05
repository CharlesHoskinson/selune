///|
/// Strict deterministic CBOR framing (RFC 8949 Section 4.2) and domain-separated
/// SHA-256 digests (`TxId`, `ScriptIntegrityHash`, `AuxDataHash`, `BbodyHash`)
/// built on `libs/crypto_codec` (`CLG-001`).

///|
#derive(Eq, Debug)
pub(all) enum CborValue {
  CUInt(UInt64)
  CNInt(UInt64)
  CBytes(Bytes)
  CText(String)
  CArray(Array[CborValue])
  CMap(Array[(CborValue, CborValue)])
  CBool(Bool)
  CNull
}

///|
#derive(Eq, Debug)
pub(all) enum CborError {
  UnexpectedEof(Int)
  NonMinimalInteger(Int)
  IndefiniteLengthForbidden(Int)
  UnsupportedMajorOrSimple(Int, Int)
  TrailingBytes(Int)
  DepthLimitExceeded(Int)
  InvalidUtf8(Int)
  UnsortedOrDuplicateMapKey(Int)
}

///|
fn push_cbor_head(out : Array[Byte], major : Int, val : UInt64) -> Unit {
  let maj = (major << 5) & 0xE0
  if val < 24UL {
    out.push((maj | val.to_int()).to_byte())
  } else if val <= 0xFFUL {
    out.push((maj | 24).to_byte())
    out.push(val.to_int().to_byte())
  } else if val <= 0xFFFFUL {
    out.push((maj | 25).to_byte())
    out.push(((val >> 8) & 0xFFUL).to_int().to_byte())
    out.push((val & 0xFFUL).to_int().to_byte())
  } else if val <= 0xFFFF_FFFFUL {
    out.push((maj | 26).to_byte())
    out.push(((val >> 24) & 0xFFUL).to_int().to_byte())
    out.push(((val >> 16) & 0xFFUL).to_int().to_byte())
    out.push(((val >> 8) & 0xFFUL).to_int().to_byte())
    out.push((val & 0xFFUL).to_int().to_byte())
  } else {
    out.push((maj | 27).to_byte())
    let be = @ccodec.encode_u64_be(val)
    for i = 0; i < 8; i = i + 1 {
      out.push(be[i])
    }
  }
}

///|
fn encode_cbor_into(v : CborValue, out : Array[Byte]) -> Unit {
  match v {
    CUInt(n) => push_cbor_head(out, 0, n)
    CNInt(n) => push_cbor_head(out, 1, n)
    CBytes(bs) => {
      push_cbor_head(out, 2, bs.length().to_uint64())
      for i = 0; i < bs.length(); i = i + 1 {
        out.push(bs[i])
      }
    }
    CText(s) => {
      let utf8 = @utf8.encode(s)
      push_cbor_head(out, 3, utf8.length().to_uint64())
      for i = 0; i < utf8.length(); i = i + 1 {
        out.push(utf8[i])
      }
    }
    CArray(items) => {
      push_cbor_head(out, 4, items.length().to_uint64())
      for i = 0; i < items.length(); i = i + 1 {
        encode_cbor_into(items[i], out)
      }
    }
    CMap(pairs) => {
      // RFC 8949 deterministic bytewise lexicographic key order
      let encoded_pairs : Array[(Bytes, Bytes)] = []
      for i = 0; i < pairs.length(); i = i + 1 {
        let kb : Array[Byte] = []
        encode_cbor_into(pairs[i].0, kb)
        let vb : Array[Byte] = []
        encode_cbor_into(pairs[i].1, vb)
        encoded_pairs.push((Bytes::from_array(kb), Bytes::from_array(vb)))
      }
      for i = 1; i < encoded_pairs.length(); i = i + 1 {
        let cur = encoded_pairs[i]
        let mut j = i - 1
        while j >= 0 && compare_bytes_lex(encoded_pairs[j].0, cur.0) > 0 {
          encoded_pairs[j + 1] = encoded_pairs[j]
          j -= 1
        }
        encoded_pairs[j + 1] = cur
      }
      push_cbor_head(out, 5, encoded_pairs.length().to_uint64())
      for i = 0; i < encoded_pairs.length(); i = i + 1 {
        let (kb, vb) = encoded_pairs[i]
        for k = 0; k < kb.length(); k = k + 1 {
          out.push(kb[k])
        }
        for k = 0; k < vb.length(); k = k + 1 {
          out.push(vb[k])
        }
      }
    }
    CBool(b) => out.push(if b { b'\xF5' } else { b'\xF4' })
    CNull => out.push(b'\xF6')
  }
}

///|
pub fn compare_bytes_lex(a : Bytes, b : Bytes) -> Int {
  let la = a.length()
  let lb = b.length()
  let n = if la < lb { la } else { lb }
  for i = 0; i < n; i = i + 1 {
    let ba = a[i].to_int()
    let bb = b[i].to_int()
    if ba < bb {
      return -1
    }
    if ba > bb {
      return 1
    }
  }
  if la < lb {
    -1
  } else if la > lb {
    1
  } else {
    0
  }
}

///|
/// Encode a `CborValue` to canonical RFC 8949 deterministic CBOR bytes.
pub fn encode_cbor(v : CborValue) -> Bytes {
  let out : Array[Byte] = []
  encode_cbor_into(v, out)
  Bytes::from_array(out)
}

///|
fn read_cbor_arg(
  data : Bytes,
  pos : Int,
  addl : Int,
) -> Result[(UInt64, Int), CborError] {
  if addl < 24 {
    Ok((addl.to_uint64(), pos))
  } else if addl == 24 {
    if pos + 1 > data.length() {
      return Err(UnexpectedEof(pos))
    }
    let v = data[pos].to_uint64()
    if v < 24UL {
      return Err(NonMinimalInteger(pos - 1))
    }
    Ok((v, pos + 1))
  } else if addl == 25 {
    if pos + 2 > data.length() {
      return Err(UnexpectedEof(pos))
    }
    let v = (data[pos].to_uint64() << 8) | data[pos + 1].to_uint64()
    if v <= 0xFFUL {
      return Err(NonMinimalInteger(pos - 1))
    }
    Ok((v, pos + 2))
  } else if addl == 26 {
    if pos + 4 > data.length() {
      return Err(UnexpectedEof(pos))
    }
    let v = (data[pos].to_uint64() << 24) |
      (data[pos + 1].to_uint64() << 16) |
      (data[pos + 2].to_uint64() << 8) |
      data[pos + 3].to_uint64()
    if v <= 0xFFFFUL {
      return Err(NonMinimalInteger(pos - 1))
    }
    Ok((v, pos + 4))
  } else if addl == 27 {
    if pos + 8 > data.length() {
      return Err(UnexpectedEof(pos))
    }
    let mut v : UInt64 = 0UL
    for i = 0; i < 8; i = i + 1 {
      v = (v << 8) | data[pos + i].to_uint64()
    }
    if v <= 0xFFFF_FFFFUL {
      return Err(NonMinimalInteger(pos - 1))
    }
    Ok((v, pos + 8))
  } else if addl == 31 {
    Err(IndefiniteLengthForbidden(pos - 1))
  } else {
    Err(UnsupportedMajorOrSimple(pos - 1, addl))
  }
}

///|
fn decode_cbor_at(
  data : Bytes,
  pos : Int,
  depth : Int,
) -> Result[(CborValue, Int), CborError] {
  if depth > 64 {
    return Err(DepthLimitExceeded(pos))
  }
  if pos >= data.length() {
    return Err(UnexpectedEof(pos))
  }
  let head = data[pos].to_int()
  let major = (head >> 5) & 0x07
  let addl = head & 0x1F
  let next_pos = pos + 1
  if major == 0 {
    match read_cbor_arg(data, next_pos, addl) {
      Ok((n, p)) => Ok((CUInt(n), p))
      Err(e) => Err(e)
    }
  } else if major == 1 {
    match read_cbor_arg(data, next_pos, addl) {
      Ok((n, p)) => Ok((CNInt(n), p))
      Err(e) => Err(e)
    }
  } else if major == 2 {
    match read_cbor_arg(data, next_pos, addl) {
      Err(e) => Err(e)
      Ok((len_u64, p)) => {
        if len_u64 > (data.length() - p).to_uint64() {
          return Err(UnexpectedEof(p))
        }
        let n = len_u64.to_int()
        let buf : Array[Byte] = []
        for i = 0; i < n; i = i + 1 {
          buf.push(data[p + i])
        }
        Ok((CBytes(Bytes::from_array(buf)), p + n))
      }
    }
  } else if major == 3 {
    match read_cbor_arg(data, next_pos, addl) {
      Err(e) => Err(e)
      Ok((len_u64, p)) => {
        if len_u64 > (data.length() - p).to_uint64() {
          return Err(UnexpectedEof(p))
        }
        let n = len_u64.to_int()
        let buf : Array[Byte] = []
        for i = 0; i < n; i = i + 1 {
          buf.push(data[p + i])
        }
        let slice = Bytes::from_array(buf)
        let s = @ccodec.utf8_decode_strict(slice) catch {
          _ => return Err(InvalidUtf8(p))
        }
        Ok((CText(s), p + n))
      }
    }
  } else if major == 4 {
    match read_cbor_arg(data, next_pos, addl) {
      Err(e) => Err(e)
      Ok((len_u64, p0)) => {
        if len_u64 > 65536UL {
          return Err(UnexpectedEof(p0))
        }
        let n = len_u64.to_int()
        let items : Array[CborValue] = []
        let mut p = p0
        for _i = 0; _i < n; _i = _i + 1 {
          match decode_cbor_at(data, p, depth + 1) {
            Ok((item, p_next)) => {
              items.push(item)
              p = p_next
            }
            Err(e) => return Err(e)
          }
        }
        Ok((CArray(items), p))
      }
    }
  } else if major == 5 {
    match read_cbor_arg(data, next_pos, addl) {
      Err(e) => Err(e)
      Ok((len_u64, p0)) => {
        if len_u64 > 65536UL {
          return Err(UnexpectedEof(p0))
        }
        let n = len_u64.to_int()
        let pairs : Array[(CborValue, CborValue)] = []
        let mut p = p0
        let mut prev_key_bytes : Bytes? = None
        for _i = 0; _i < n; _i = _i + 1 {
          let key_start = p
          match decode_cbor_at(data, p, depth + 1) {
            Err(e) => return Err(e)
            Ok((k, p_after_k)) => {
              let kb_arr : Array[Byte] = []
              for b_i = key_start; b_i < p_after_k; b_i = b_i + 1 {
                kb_arr.push(data[b_i])
              }
              let kb = Bytes::from_array(kb_arr)
              match prev_key_bytes {
                Some(prev) =>
                  if compare_bytes_lex(prev, kb) >= 0 {
                    return Err(UnsortedOrDuplicateMapKey(key_start))
                  }
                None => ()
              }
              prev_key_bytes = Some(kb)
              match decode_cbor_at(data, p_after_k, depth + 1) {
                Err(e) => return Err(e)
                Ok((v, p_after_v)) => {
                  pairs.push((k, v))
                  p = p_after_v
                }
              }
            }
          }
        }
        Ok((CMap(pairs), p))
      }
    }
  } else if major == 7 {
    if addl == 20 {
      Ok((CBool(false), next_pos))
    } else if addl == 21 {
      Ok((CBool(true), next_pos))
    } else if addl == 22 {
      Ok((CNull, next_pos))
    } else {
      Err(UnsupportedMajorOrSimple(pos, head))
    }
  } else {
    Err(UnsupportedMajorOrSimple(pos, head))
  }
}

///|
/// Strictly decode canonical deterministic CBOR bytes, rejecting non-minimal lengths,
/// indefinite lengths, unsorted/duplicate map keys, and any trailing bytes (`CLG-001`).
pub fn decode_cbor_exact(data : Bytes) -> Result[CborValue, CborError] {
  match decode_cbor_at(data, 0, 0) {
    Err(e) => Err(e)
    Ok((val, end_pos)) =>
      if end_pos != data.length() {
        Err(TrailingBytes(end_pos))
      } else {
        Ok(val)
      }
  }
}

///|
fn cbor_i64(v : Int64) -> CborValue {
  if v >= 0L {
    CUInt(v.reinterpret_as_uint64())
  } else if v == -9223372036854775808L {
    CNInt(0x7FFF_FFFF_FFFF_FFFFUL)
  } else {
    CNInt((-1L - v).reinterpret_as_uint64())
  }
}

///|
fn cbor_network(n : Network) -> CborValue {
  match n {
    Testnet => CUInt(0UL)
    Mainnet => CUInt(1UL)
  }
}

///|
fn cbor_cred(c : Credential) -> CborValue {
  match c {
    KeyHash(h) => CArray([CUInt(0UL), CText(h)])
    ScriptHash(h) => CArray([CUInt(1UL), CText(h)])
  }
}

///|
fn cbor_account_addr(a : AccountAddr) -> CborValue {
  CArray([cbor_network(a.network), cbor_cred(a.cred)])
}

///|
fn cbor_tx_in(i : TxIn) -> CborValue {
  CArray([CText(i.tx_id), CUInt(i.tx_ix.to_uint64())])
}

///|
fn cbor_value(v : Value) -> CborValue {
  if v.assets.is_empty() {
    cbor_i64(v.coin)
  } else {
    let ma : Array[CborValue] = []
    for i = 0; i < v.assets.entries.length(); i = i + 1 {
      let (k, q) = v.assets.entries[i]
      ma.push(CArray([CText(k.policy_id), CText(k.asset_name), cbor_i64(q)]))
    }
    CArray([cbor_i64(v.coin), CArray(ma)])
  }
}

///|
fn cbor_datum(d : DatumOption) -> CborValue {
  match d {
    NoDatum => CNull
    DatumHash(h) => CArray([CUInt(0UL), CText(h)])
    InlineDatum(b) => CArray([CUInt(1UL), CBytes(b)])
  }
}

///|
fn cbor_tx_out(o : TxOut) -> CborValue {
  let stake = match o.addr.stake_cred {
    Some(c) => cbor_cred(c)
    None => CNull
  }
  let rscript = match o.ref_script {
    Some(s) => CArray([CText(s.script_hash), CUInt(s.size_bytes.to_uint64())])
    None => CNull
  }
  CArray([
    CArray([cbor_network(o.addr.network), cbor_cred(o.addr.payment_cred), stake]),
    cbor_value(o.value),
    cbor_datum(o.datum),
    rscript,
  ])
}

///|
fn cbor_drep(d : DRep) -> CborValue {
  match d {
    DRepCredential(c) => CArray([CUInt(0UL), cbor_cred(c)])
    DRepAlwaysAbstain => CArray([CUInt(1UL)])
    DRepAlwaysNoConfidence => CArray([CUInt(2UL)])
  }
}

///|
fn cbor_cert(c : TxCert) -> CborValue {
  match c {
    RegStake(cred~, deposit~) =>
      CArray([CUInt(0UL), cbor_cred(cred), cbor_i64(deposit)])
    UnRegStake(cred~, refund~) =>
      CArray([CUInt(1UL), cbor_cred(cred), cbor_i64(refund)])
    DelegateStake(cred~, pool_id~) =>
      CArray([CUInt(2UL), cbor_cred(cred), CText(pool_id)])
    DelegateVote(cred~, drep~) =>
      CArray([CUInt(3UL), cbor_cred(cred), cbor_drep(drep)])
    RegPool(pool_id~, reward_account~, deposit~) =>
      CArray([
        CUInt(4UL),
        CText(pool_id),
        cbor_account_addr(reward_account),
        cbor_i64(deposit),
      ])
    RetirePool(pool_id~, retire_epoch~) =>
      CArray([CUInt(5UL), CText(pool_id), cbor_i64(retire_epoch)])
    RegDRep(cred~, deposit~, anchor~) =>
      CArray([CUInt(6UL), cbor_cred(cred), cbor_i64(deposit), CText(anchor)])
    UnRegDRep(cred~, refund~) =>
      CArray([CUInt(7UL), cbor_cred(cred), cbor_i64(refund)])
    UpdateDRep(cred~, anchor~) =>
      CArray([CUInt(8UL), cbor_cred(cred), CText(anchor)])
    AuthCommitteeHotKey(cold_cred~, hot_cred~) =>
      CArray([CUInt(9UL), cbor_cred(cold_cred), cbor_cred(hot_cred)])
    ResignCommitteeColdKey(cold_cred~, anchor~) =>
      CArray([CUInt(10UL), cbor_cred(cold_cred), CText(anchor)])
  }
}

///|
fn cbor_opt_gov_id(id : GovActionId?) -> CborValue {
  match id {
    None => CNull
    Some(g) => CArray([CText(g.tx_id), CUInt(g.action_index.to_uint64())])
  }
}

///|
fn cbor_opt_str(s : String?) -> CborValue {
  match s {
    None => CNull
    Some(x) => CText(x)
  }
}

///|
fn cbor_opt_i64(v : Int64?) -> CborValue {
  match v {
    None => CNull
    Some(x) => cbor_i64(x)
  }
}

///|
fn cbor_gov_action(a : GovAction) -> CborValue {
  match a {
    ParameterChange(prev~, update~, guardrails~) =>
      CArray([
        CUInt(0UL),
        cbor_opt_gov_id(prev),
        cbor_opt_i64(update.min_fee_a),
        cbor_opt_i64(update.min_fee_b),
        cbor_opt_i64(update.key_deposit),
        cbor_opt_i64(update.drep_deposit),
        cbor_opt_i64(update.gov_action_deposit),
        CBool(update.security_relevant),
        cbor_opt_str(guardrails),
      ])
    HardForkInitiation(prev~, prot_ver~) =>
      CArray([
        CUInt(1UL),
        cbor_opt_gov_id(prev),
        CUInt(prot_ver.major.to_uint64()),
        CUInt(prot_ver.minor.to_uint64()),
      ])
    TreasuryWithdrawals(withdrawals~, guardrails~) => {
      let ws : Array[CborValue] = []
      for i = 0; i < withdrawals.length(); i = i + 1 {
        ws.push(CArray([cbor_account_addr(withdrawals[i].0), cbor_i64(withdrawals[i].1)]))
      }
      CArray([CUInt(2UL), CArray(ws), cbor_opt_str(guardrails)])
    }
    NoConfidence(prev~) => CArray([CUInt(3UL), cbor_opt_gov_id(prev)])
    UpdateCommittee(prev~, removed~, added~, threshold~) => {
      let rem : Array[CborValue] = []
      for i = 0; i < removed.length(); i = i + 1 {
        rem.push(cbor_cred(removed[i]))
      }
      let add : Array[CborValue] = []
      for i = 0; i < added.length(); i = i + 1 {
        add.push(CArray([cbor_cred(added[i].0), cbor_i64(added[i].1)]))
      }
      CArray([
        CUInt(4UL),
        cbor_opt_gov_id(prev),
        CArray(rem),
        CArray(add),
        CUInt(threshold.num),
        CUInt(threshold.den),
      ])
    }
    NewConstitution(prev~, constitution~) =>
      CArray([
        CUInt(5UL),
        cbor_opt_gov_id(prev),
        CText(constitution.anchor),
        cbor_opt_str(constitution.guardrails_script_hash),
      ])
    InfoAction => CArray([CUInt(6UL)])
  }
}

///|
fn cbor_voter(v : Voter) -> CborValue {
  match v {
    CommitteeVoter(c) => CArray([CUInt(0UL), cbor_cred(c)])
    DRepVoter(c) => CArray([CUInt(1UL), cbor_cred(c)])
    StakePoolVoter(p) => CArray([CUInt(2UL), CText(p)])
  }
}

///|
fn cbor_vote(v : Vote) -> CborValue {
  match v {
    VoteNo => CUInt(0UL)
    VoteYes => CUInt(1UL)
    Abstain => CUInt(2UL)
  }
}

///|
/// Canonical CBOR encoding of a Conway `TxBody` (`CLG-001`).
pub fn encode_tx_body_cbor(body : TxBody) -> Bytes {
  let ins : Array[CborValue] = []
  for i = 0; i < body.inputs.length(); i = i + 1 {
    ins.push(cbor_tx_in(body.inputs[i]))
  }
  let cins : Array[CborValue] = []
  for i = 0; i < body.collateral_inputs.length(); i = i + 1 {
    cins.push(cbor_tx_in(body.collateral_inputs[i]))
  }
  let rins : Array[CborValue] = []
  for i = 0; i < body.reference_inputs.length(); i = i + 1 {
    rins.push(cbor_tx_in(body.reference_inputs[i]))
  }
  let outs : Array[CborValue] = []
  for i = 0; i < body.outputs.length(); i = i + 1 {
    outs.push(cbor_tx_out(body.outputs[i]))
  }
  let certs : Array[CborValue] = []
  for i = 0; i < body.certs.length(); i = i + 1 {
    certs.push(cbor_cert(body.certs[i]))
  }
  let wdrls : Array[CborValue] = []
  for i = 0; i < body.withdrawals.length(); i = i + 1 {
    wdrls.push(CArray([cbor_account_addr(body.withdrawals[i].0), cbor_i64(body.withdrawals[i].1)]))
  }
  let reqs : Array[CborValue] = []
  for i = 0; i < body.req_signer_hashes.length(); i = i + 1 {
    reqs.push(CText(body.req_signer_hashes[i]))
  }
  let votes : Array[CborValue] = []
  for i = 0; i < body.voting_procedures.length(); i = i + 1 {
    let vp = body.voting_procedures[i]
    votes.push(
      CArray([
        cbor_voter(vp.voter),
        CText(vp.action_id.tx_id),
        CUInt(vp.action_id.action_index.to_uint64()),
        cbor_vote(vp.vote),
      ]),
    )
  }
  let props : Array[CborValue] = []
  for i = 0; i < body.proposal_procedures.length(); i = i + 1 {
    let p = body.proposal_procedures[i]
    props.push(
      CArray([
        cbor_i64(p.deposit),
        cbor_account_addr(p.return_addr),
        cbor_gov_action(p.gov_action),
        CText(p.anchor),
      ]),
    )
  }
  let mint_entries : Array[CborValue] = []
  for i = 0; i < body.mint.entries.length(); i = i + 1 {
    let (k, q) = body.mint.entries[i]
    mint_entries.push(CArray([CText(k.policy_id), CText(k.asset_name), cbor_i64(q)]))
  }
  let pairs : Array[(CborValue, CborValue)] = [
    (CUInt(0UL), CArray(ins)),
    (CUInt(1UL), CArray(outs)),
    (CUInt(2UL), cbor_i64(body.fee)),
    (CUInt(3UL), cbor_opt_i64(body.validity_end)),
    (CUInt(4UL), CArray(certs)),
    (CUInt(5UL), CArray(wdrls)),
    (CUInt(7UL), cbor_opt_str(body.aux_data_hash)),
    (CUInt(8UL), cbor_opt_i64(body.validity_start)),
    (CUInt(9UL), CArray(mint_entries)),
    (CUInt(11UL), cbor_opt_str(body.script_integrity_hash)),
    (CUInt(13UL), CArray(cins)),
    (CUInt(14UL), CArray(reqs)),
    (
      CUInt(15UL),
      match body.network_id {
        None => CNull
        Some(n) => cbor_network(n)
      },
    ),
    (
      CUInt(16UL),
      match body.collateral_return {
        None => CNull
        Some(co) => cbor_tx_out(co)
      },
    ),
    (CUInt(17UL), cbor_opt_i64(body.total_collateral)),
    (CUInt(18UL), CArray(rins)),
    (CUInt(19UL), CArray(votes)),
    (CUInt(20UL), CArray(props)),
    (CUInt(21UL), cbor_opt_i64(body.current_treasury_value)),
    (CUInt(22UL), cbor_i64(body.treasury_donation)),
  ]
  encode_cbor(CMap(pairs))
}

///|
/// Domain-separated SHA-256 digest via `libs/crypto_codec` (`CLG-001`).
pub fn domain_sha256_digest(domain : String, payload : Bytes) -> @ct.Digest32 {
  let dom_bytes = @utf8.encode(domain)
  let buf : Array[Byte] = []
  for i = 0; i < dom_bytes.length(); i = i + 1 {
    buf.push(dom_bytes[i])
  }
  buf.push(b'\x00')
  let len_be = @ccodec.encode_u64_be(payload.length().to_uint64())
  for i = 0; i < 8; i = i + 1 {
    buf.push(len_be[i])
  }
  for i = 0; i < payload.length(); i = i + 1 {
    buf.push(payload[i])
  }
  @ccodec.sha256_digest(Bytes::from_array(buf))
}

///|
/// Deterministic Conway `TxId` (hex SHA-256 over canonical CBOR `TxBody`).
pub fn compute_tx_id(body : TxBody) -> String {
  let cbor = encode_tx_body_cbor(body)
  domain_sha256_digest("selune.cardano.conway.tx_id.v1", cbor).to_hex()
}

///|
/// Deterministic auxiliary data hash.
pub fn compute_aux_data_hash(aux : Bytes) -> String {
  domain_sha256_digest("selune.cardano.conway.aux_data.v1", aux).to_hex()
}

///|
/// Deterministic script integrity hash binding redeemers, datums, and cost-model language view (`CLG-006`).
pub fn compute_script_integrity_hash(
  witnesses : TxWitnessSet,
  lang_view_tag? : String = "PlutusV3-Conway-v1",
) -> String? {
  if witnesses.redeemers.length() == 0 && witnesses.datums.length() == 0 {
    return None
  }
  let reds : Array[CborValue] = []
  for i = 0; i < witnesses.redeemers.length(); i = i + 1 {
    let r = witnesses.redeemers[i]
    reds.push(
      CArray([
        CText(r.purpose),
        CText(r.script_hash),
        cbor_i64(r.ex_units.mem),
        cbor_i64(r.ex_units.steps),
      ]),
    )
  }
  let dats : Array[CborValue] = []
  for i = 0; i < witnesses.datums.length(); i = i + 1 {
    dats.push(CArray([CText(witnesses.datums[i].0), CBytes(witnesses.datums[i].1)]))
  }
  let enc = encode_cbor(CArray([CArray(reds), CArray(dats), CText(lang_view_tag)]))
  Some(domain_sha256_digest("selune.cardano.conway.script_integrity.v1", enc).to_hex())
}

///|
/// Compute `ScriptIntegrityHash` directly from active `PParams` cost models for `used_languages` (`8.6`, `8-15`).
pub fn compute_script_integrity_hash_for_pparams(
  witnesses : TxWitnessSet,
  pp : PParams,
  used_languages : Array[PlutusLanguage],
) -> Result[String?, String] {
  if witnesses.redeemers.length() == 0 && witnesses.datums.length() == 0 {
    return Ok(None)
  }
  match pp.language_view_tag(used_languages) {
    Err(e) => Err(e)
    Ok(tag) => Ok(compute_script_integrity_hash(witnesses, lang_view_tag=tag))
  }
}

///|
/// Canonical CBOR encoding of a full `ConwayTx` (body + witness summary + phase2 flag + aux).
/// For `UplcCekScript` witnesses, commits the actual admitted language tag and FLAT script bytes
/// directly into the serialized transaction so `tx_serialized_size`, fees, and `bbody_hash`
/// meter the real executed program bytes (`8.6`).
pub fn encode_tx_cbor(tx : ConwayTx) -> Bytes {
  let body_bytes = encode_tx_body_cbor(tx.body)
  let vk_list : Array[CborValue] = []
  for i = 0; i < tx.witnesses.vkey_witnesses.length(); i = i + 1 {
    let w = tx.witnesses.vkey_witnesses[i]
    vk_list.push(CText(w.key_hash))
  }
  let sc_list : Array[CborValue] = []
  for i = 0; i < tx.witnesses.scripts.length(); i = i + 1 {
    let s = tx.witnesses.scripts[i]
    match s.program {
      UplcCekScript(language~, flat_bytes~) =>
        sc_list.push(
          CArray([
            CText(s.script_hash),
            CUInt(language.tag_byte().to_uint64()),
            CBytes(flat_bytes),
          ]),
        )
      _ =>
        sc_list.push(
          CArray([CText(s.script_hash), CUInt(s.size_bytes.to_uint64())]),
        )
    }
  }
  let red_list : Array[CborValue] = []
  for i = 0; i < tx.witnesses.redeemers.length(); i = i + 1 {
    let r = tx.witnesses.redeemers[i]
    red_list.push(
      CArray([
        CText(r.purpose),
        CText(r.script_hash),
        cbor_i64(r.ex_units.mem),
        cbor_i64(r.ex_units.steps),
      ]),
    )
  }
  let aux_val = match tx.aux_data {
    Some(b) => CBytes(b)
    None => CNull
  }
  encode_cbor(
    CArray([
      CBytes(body_bytes),
      CArray([CArray(vk_list), CArray(sc_list), CArray(red_list)]),
      CBool(tx.is_phase2_valid),
      aux_val,
    ]),
  )
}

///|
/// Serialized byte length of a `ConwayTx` used by `MaxTxSizeUTxO`, `FeeTooSmallUTxO`, and `WrongBlockBodySizeBBODY`.
pub fn tx_serialized_size(tx : ConwayTx) -> Int {
  encode_tx_cbor(tx).length()
}

///|
/// Serialized byte length of a single `TxOut` used by `BabbageOutputTooSmallUTxO` and `OutputTooBigUTxO`.
pub fn tx_out_serialized_size(out : TxOut) -> Int {
  let base = encode_cbor(cbor_tx_out(out)).length()
  let script_extra = match out.ref_script {
    Some(s) => s.size_bytes
    None => 0
  }
  base + script_extra
}

///|
/// Era-independent block body byte size (`sum` of canonical CBOR transaction sizes).
pub fn compute_bbody_size(txs : Array[ConwayTx]) -> Int {
  let mut total = 0
  for i = 0; i < txs.length(); i = i + 1 {
    total += tx_serialized_size(txs[i])
  }
  total
}

///|
/// Era-independent block body hash over canonical CBOR transactions (`CLG-001`, `CLG-020`).
pub fn compute_bbody_hash(txs : Array[ConwayTx]) -> String {
  let items : Array[CborValue] = []
  for i = 0; i < txs.length(); i = i + 1 {
    items.push(CBytes(encode_tx_cbor(txs[i])))
  }
  let enc = encode_cbor(CArray(items))
  domain_sha256_digest("selune.cardano.conway.bbody.v1", enc).to_hex()
}

///|
/// Canonical `libs/crypto_codec::CanonicalValue` roundtrip check helper proving
/// Selune `crypto_codec` integration alongside deterministic CBOR.
pub fn tx_id_via_crypto_codec(body : TxBody) -> @ct.Digest32? {
  let cbor = encode_tx_body_cbor(body)
  let cv = @ccodec.CanonicalValue::Record([
    ("cbor", @ccodec.CanonicalValue::Bytes(cbor)),
    ("schema", @ccodec.CanonicalValue::Text("cardano.conway.tx_body.v1")),
  ])
  let digest = @ccodec.canonical_digest(cv) catch { _ => return None }
  Some(digest)
}
