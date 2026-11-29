///|
/// Pure MoonBit Informal Trace Format (ITF) parser and step-by-step Quint trace
/// conformance engine, aligned with mizchi/quint-connect-moonbit and
/// spec/commit_queue.qnt (see spec/SCHEMA-CONTRACT.md).

///|
pub(all) struct ItfState {
  index : Int
  action : String
  nondet_picks : Json
  value : Json
}

///|
pub(all) struct ItfTrace {
  states : Array[ItfState]
}

///|
#derive(Eq, Debug)
pub(all) struct ReplaySummary {
  states_checked : Int
}

///|
#derive(Eq, Debug)
pub(all) struct ReplaySuiteSummary {
  traces_checked : Int
  states_checked : Int
}

///|
pub(all) struct TraceConfig {
  state_path : Array[String]
  nondet_path : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) enum ConnectError {
  TraceDecode(String)
  DriverRejected(Int, String, String)
  StateDiverged(Int, String, String, String)
}

///|
#derive(Eq, Debug)
pub(all) enum SuiteError {
  EmptySuite
  TraceFailed(Int, ConnectError)
}

///|
pub fn default_trace_config() -> TraceConfig {
  { state_path: [], nondet_path: [] }
}

///|
fn[T] trace_decode(msg : String) -> Result[T, ConnectError] {
  Err(TraceDecode(msg))
}

///|
fn decode_index(state : Map[String, Json], fallback : Int) -> Int {
  match state.get("#meta") {
    Some(Object(meta)) =>
      match meta.get("index") {
        Some(Number(index, ..)) => index.to_int()
        _ => fallback
      }
    _ => fallback
  }
}

///|
fn value_at_path(
  value : Json,
  path : Array[String],
) -> Result[Json, ConnectError] {
  let mut current = value
  for segment in path {
    guard current is Object(fields) else {
      return trace_decode(
        "cannot read \{segment} from non-object path segment",
      )
    }
    current = match fields.get(segment) {
      Some(next) => next
      None => return trace_decode("missing segment \{segment} in JSON path")
    }
  }
  Ok(current)
}

///|
fn unwrap_option_variant(value : Json) -> Json? {
  match value {
    Object(variant) =>
      match variant.get("tag") {
        Some(String("Some")) => variant.get("value")
        Some(String("None")) => None
        _ => Some(value)
      }
    _ => Some(value)
  }
}

///|
fn normalize_nondet(value : Json) -> Result[Json, ConnectError] {
  guard value is Object(fields) else {
    return trace_decode("nondeterministic picks must be an object")
  }
  let normalized : Map[String, Json] = Map([])
  for name, candidate in fields {
    match unwrap_option_variant(candidate) {
      Some(inner) => normalized[name] = inner
      None => ()
    }
  }
  Ok(Json::object(normalized))
}

///|
pub fn optional_nondet(picks : Json, name : String) -> Result[Json?, String] {
  guard picks is Object(fields) else {
    return Err("nondeterministic picks must be an object")
  }
  Ok(fields.get(name))
}

///|
pub fn required_nondet(picks : Json, name : String) -> Result[Json, String] {
  match optional_nondet(picks, name) {
    Ok(Some(value)) => Ok(value)
    Ok(None) => Err("missing required nondet pick \{name}")
    Err(reason) => Err(reason)
  }
}

///|
/// Decode ITF integer (`{ "#bigint": "..." }`) into BigInt without precision loss.
pub fn decode_itf_bigint(value : Json) -> Result[@bigint.BigInt, String] {
  guard value is Object(fields) && fields.get("#bigint") is Some(String(text)) else {
    return Err("expected ITF #bigint string")
  }
  if text.is_empty() {
    return Err("empty ITF #bigint")
  }
  let first = if text[0] == '-' { 1 } else { 0 }
  if first == text.length() {
    return Err("invalid ITF #bigint \{text}")
  }
  for i = first; i < text.length(); i = i + 1 {
    let ch = text[i]
    if ch < '0' || ch > '9' {
      return Err("invalid ITF #bigint \{text}")
    }
  }
  let parsed = @string.parse_bigint(text) catch {
    _ => return Err("invalid ITF #bigint \{text}")
  }
  Ok(parsed)
}

///|
/// Narrow ITF `#bigint` into MoonBit 32-bit Int with bounds check.
pub fn decode_itf_int(value : Json) -> Result[Int, String] {
  let bi = match decode_itf_bigint(value) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if bi.compare_int(@int.MIN_VALUE) < 0 || bi.compare_int(@int.MAX_VALUE) > 0 {
    Err("ITF integer \{bi} outside 32-bit Int range")
  } else {
    Ok(bi.to_int())
  }
}

///|
pub fn decode_itf_bool(value : Json) -> Result[Bool, String] {
  match value {
    True => Ok(true)
    False => Ok(false)
    _ => Err("expected JSON boolean")
  }
}

///|
pub fn decode_itf_int_list(value : Json) -> Result[Array[Int], String] {
  guard value is Array(items) else { return Err("expected ITF list array") }
  let out : Array[Int] = []
  for item in items {
    match decode_itf_int(item) {
      Ok(v) => out.push(v)
      Err(e) => return Err(e)
    }
  }
  Ok(out)
}

///|
/// Decode ITF set (`{ "#set": [...] }`) of ints into a sorted deduplicated Array[Int].
pub fn decode_itf_int_set(value : Json) -> Result[Array[Int], String] {
  guard value is Object(obj) && obj.get("#set") is Some(Array(items)) else {
    return Err("expected ITF #set object")
  }
  let out : Array[Int] = []
  for item in items {
    match decode_itf_int(item) {
      Ok(v) => out.push(v)
      Err(e) => return Err(e)
    }
  }
  out.sort()
  Ok(out)
}

///|
/// Decode ITF map (`{ "#map": [[k, v], ...] }`) into key-value JSON pairs.
pub fn decode_itf_map_entries(
  value : Json,
) -> Result[Array[(Json, Json)], String] {
  guard value is Object(obj) && obj.get("#map") is Some(Array(entries)) else {
    return Err("expected ITF #map object")
  }
  let out : Array[(Json, Json)] = []
  for entry in entries {
    guard entry is Array(pair) && pair.length() == 2 else {
      return Err("ITF #map entry must be a 2-element array")
    }
    out.push((pair[0], pair[1]))
  }
  Ok(out)
}

///|
pub fn decode_itf_variant_tag(value : Json) -> Result[String, String] {
  guard value is Object(obj) && obj.get("tag") is Some(String(tag)) else {
    return Err("expected ITF variant object with string tag")
  }
  Ok(tag)
}

///|
fn decode_itf_state(
  value : Json,
  fallback_index : Int,
  config : TraceConfig,
) -> Result[ItfState, ConnectError] {
  guard value is Object(state) else {
    return trace_decode("states[\{fallback_index}] must be an object")
  }
  let (action, nondet_picks) = if config.nondet_path.is_empty() {
    let action = match state.get("mbt::actionTaken") {
      Some(String(a)) => a
      _ =>
        return trace_decode(
          "states[\{fallback_index}] is missing mbt::actionTaken",
        )
    }
    let picks_raw = match state.get("mbt::nondetPicks") {
      Some(p) => p
      None =>
        return trace_decode(
          "states[\{fallback_index}] is missing mbt::nondetPicks",
        )
    }
    let picks = match normalize_nondet(picks_raw) {
      Ok(p) => p
      Err(e) => return Err(e)
    }
    (action, picks)
  } else {
    let encoded = match value_at_path(value, config.nondet_path) {
      Ok(Object(e)) => e
      Ok(_) =>
        return trace_decode("configured nondet_path must contain variant object")
      Err(e) => return Err(e)
    }
    let action = match encoded.get("tag") {
      Some(String(a)) => a
      _ => return trace_decode("custom nondet variant missing string tag")
    }
    let picks = match encoded.get("value") {
      Some(Object(tup)) if tup.get("#tup") is Some(Array(items)) &&
        items.is_empty() => Json::object({})
      Some(v) =>
        match normalize_nondet(v) {
          Ok(p) => p
          Err(e) => return Err(e)
        }
      None => return trace_decode("custom nondet variant missing value")
    }
    (action, picks)
  }
  if action.is_empty() {
    return trace_decode("states[\{fallback_index}] has empty action")
  }
  let projected = if config.state_path.is_empty() {
    let fields : Map[String, Json] = Map([])
    for k, v in state {
      if k != "#meta" && k != "mbt::actionTaken" && k != "mbt::nondetPicks" {
        fields[k] = v
      }
    }
    Json::object(fields)
  } else {
    match value_at_path(value, config.state_path) {
      Ok(p) => p
      Err(e) => return Err(e)
    }
  }
  Ok({
    index: decode_index(state, fallback_index),
    action,
    nondet_picks,
    value: projected,
  })
}

///|
pub fn parse_itf(text : String) -> Result[ItfTrace, ConnectError] {
  parse_itf_with_config(text, default_trace_config())
}

///|
pub fn parse_itf_with_config(
  text : String,
  config : TraceConfig,
) -> Result[ItfTrace, ConnectError] {
  let doc = @json.parse(text) catch {
    err => return trace_decode("invalid JSON: \{err}")
  }
  guard doc is Object(root) else {
    return trace_decode("ITF root must be an object")
  }
  guard root.get("states") is Some(Array(states)) else {
    return trace_decode("ITF root missing states")
  }
  if states.is_empty() {
    return trace_decode("ITF trace has zero states")
  }
  let decoded : Array[ItfState] = []
  for idx, st in states {
    match decode_itf_state(st, idx, config) {
      Ok(s) => decoded.push(s)
      Err(e) => return Err(e)
    }
  }
  Ok({ states: decoded })
}

///|
/// Step-by-step conformance replay kernel.
pub fn[D, S : Eq + @debug.Debug] replay(
  trace : ItfTrace,
  initial_driver : D,
  apply : (D, String, Json) -> Result[D, String],
  project : (D) -> S,
  expected : (Json) -> Result[S, String],
) -> Result[ReplaySummary, ConnectError] {
  let mut driver = initial_driver
  for st in trace.states {
    driver = match apply(driver, st.action, st.nondet_picks) {
      Ok(next) => next
      Err(reason) => return Err(DriverRejected(st.index, st.action, reason))
    }
    let exp = match expected(st.value) {
      Ok(v) => v
      Err(reason) => return trace_decode("states[\{st.index}]: \{reason}")
    }
    let act = project(driver)
    if act != exp {
      return Err(
        StateDiverged(
          st.index,
          st.action,
          @debug.to_string(exp),
          @debug.to_string(act),
        ),
      )
    }
  }
  Ok({ states_checked: trace.states.length() })
}

///|
pub fn[D, S : Eq + @debug.Debug] replay_suite(
  traces : Array[ItfTrace],
  new_driver : () -> D,
  apply : (D, String, Json) -> Result[D, String],
  project : (D) -> S,
  expected : (Json) -> Result[S, String],
) -> Result[ReplaySuiteSummary, SuiteError] {
  if traces.is_empty() {
    return Err(EmptySuite)
  }
  let mut states_checked = 0
  for idx, tr in traces {
    match replay(tr, new_driver(), apply, project, expected) {
      Ok(summary) => states_checked = states_checked + summary.states_checked
      Err(err) => return Err(TraceFailed(idx, err))
    }
  }
  Ok({ traces_checked: traces.length(), states_checked })
}

///|
// =========================================================================
// Canonical Observable Snapshot for spec/commit_queue.qnt (1:1 Alignment)
// =========================================================================

///|
#derive(Eq, Debug)
pub(all) struct CandSnapshot {
  cand_id : Int
  status : String
  base_rev : Int
  read_d1 : Int
  read_d2 : Int
  write_defs : Array[Int]
  needs_lease : Array[Int]
  generation : Int
  closure_digest : Int
  evidence_valid : Bool
  evidence_closure : Int
  alone_valid : Bool
  is_revert : Bool
  revert_target_rev : Int
}

///|
#derive(Eq, Debug)
pub(all) struct CommitRecordSnapshot {
  cand_id : Int
  rev : Int
  closure_digest : Int
  evidence_valid : Bool
  evidence_closure : Int
  read_d1 : Int
  read_d2 : Int
  head_d1 : Int
  head_d2 : Int
  whole_program_passed : Bool
  prefix_spec_outcome : String
  batch_tip_passed : Bool
  alone_valid : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct CommitQueueSnapshot {
  head_rev : Int
  history : Array[Int]
  prev_history_len : Int
  head_d1 : Int
  head_d2 : Int
  rev_wp_ok : Array[(Int, Bool)]
  candidates : Array[CandSnapshot]
  queue : Array[Int]
  spec_1 : String
  spec_2 : String
  spec_3 : String
  lease_h1 : Int
  accepted_commits : Array[CommitRecordSnapshot]
  committed_set : Array[Int]
  committed_cand_ids : Array[Int]
  cancelled_cands : Array[Int]
  superseded_revs : Array[Int]
}

///|
fn decode_def_pair_map(value : Json) -> Result[(Int, Int), String] {
  let entries = match decode_itf_map_entries(value) {
    Ok(e) => e
    Err(err) => return Err(err)
  }
  let mut d1 = 0
  let mut d2 = 0
  for entry in entries {
    let (k_json, v_json) = entry
    let k = match decode_itf_int(k_json) {
      Ok(x) => x
      Err(err) => return Err(err)
    }
    let v = match decode_itf_int(v_json) {
      Ok(x) => x
      Err(err) => return Err(err)
    }
    if k == 1 {
      d1 = v
    } else if k == 2 {
      d2 = v
    }
  }
  Ok((d1, d2))
}

///|
fn req_field(obj : Map[String, Json], name : String) -> Result[Json, String] {
  match obj.get(name) {
    Some(v) => Ok(v)
    None => Err("missing field \{name}")
  }
}

///|
fn decode_candidate_snapshot(
  cand_id : Int,
  value : Json,
) -> Result[CandSnapshot, String] {
  guard value is Object(obj) else {
    return Err("candidate \{cand_id} must be an object")
  }
  let status = match req_field(obj, "status") {
    Ok(v) =>
      match decode_itf_variant_tag(v) {
        Ok(t) => t
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let base_rev = match req_field(obj, "baseRev") {
    Ok(v) =>
      match decode_itf_int(v) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let (read_d1, read_d2) = match req_field(obj, "readSet") {
    Ok(v) =>
      match decode_def_pair_map(v) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let write_defs = match req_field(obj, "writeDefs") {
    Ok(v) =>
      match decode_itf_int_set(v) {
        Ok(xs) => xs
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let needs_lease = match req_field(obj, "needsLease") {
    Ok(v) =>
      match decode_itf_int_set(v) {
        Ok(xs) => xs
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let generation = match req_field(obj, "generation") {
    Ok(v) =>
      match decode_itf_int(v) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let closure_digest = match req_field(obj, "closureDigest") {
    Ok(v) =>
      match decode_itf_int(v) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let evidence_valid = match req_field(obj, "evidenceValid") {
    Ok(v) =>
      match decode_itf_bool(v) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let evidence_closure = match req_field(obj, "evidenceClosure") {
    Ok(v) =>
      match decode_itf_int(v) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let alone_valid = match req_field(obj, "aloneValid") {
    Ok(v) =>
      match decode_itf_bool(v) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let is_revert = match req_field(obj, "isRevert") {
    Ok(v) =>
      match decode_itf_bool(v) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let revert_target_rev = match req_field(obj, "revertTargetRev") {
    Ok(v) =>
      match decode_itf_int(v) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  Ok({
    cand_id,
    status,
    base_rev,
    read_d1,
    read_d2,
    write_defs,
    needs_lease,
    generation,
    closure_digest,
    evidence_valid,
    evidence_closure,
    alone_valid,
    is_revert,
    revert_target_rev,
  })
}

///|
fn decode_commit_record_snapshot(
  value : Json,
) -> Result[CommitRecordSnapshot, String] {
  guard value is Object(obj) else {
    return Err("CommitRecord must be an object")
  }
  let cand_id = match req_field(obj, "candId") {
    Ok(v) =>
      match decode_itf_int(v) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let rev = match req_field(obj, "rev") {
    Ok(v) =>
      match decode_itf_int(v) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let closure_digest = match req_field(obj, "closureDigest") {
    Ok(v) =>
      match decode_itf_int(v) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let evidence_valid = match req_field(obj, "evidenceValid") {
    Ok(v) =>
      match decode_itf_bool(v) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let evidence_closure = match req_field(obj, "evidenceClosure") {
    Ok(v) =>
      match decode_itf_int(v) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let (read_d1, read_d2) = match req_field(obj, "readSet") {
    Ok(v) =>
      match decode_def_pair_map(v) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let (head_d1, head_d2) = match req_field(obj, "headVersionsAtCommit") {
    Ok(v) =>
      match decode_def_pair_map(v) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let whole_program_passed = match req_field(obj, "wholeProgramPassed") {
    Ok(v) =>
      match decode_itf_bool(v) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let prefix_spec_outcome = match req_field(obj, "prefixSpecOutcome") {
    Ok(v) =>
      match decode_itf_variant_tag(v) {
        Ok(t) => t
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let batch_tip_passed = match req_field(obj, "batchTipPassed") {
    Ok(v) =>
      match decode_itf_bool(v) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let alone_valid = match req_field(obj, "aloneValid") {
    Ok(v) =>
      match decode_itf_bool(v) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  Ok({
    cand_id,
    rev,
    closure_digest,
    evidence_valid,
    evidence_closure,
    read_d1,
    read_d2,
    head_d1,
    head_d2,
    whole_program_passed,
    prefix_spec_outcome,
    batch_tip_passed,
    alone_valid,
  })
}

///|
/// Decode an ITF state from `spec/commit_queue.qnt` into `CommitQueueSnapshot`.
pub fn decode_commit_queue_snapshot(
  value : Json,
) -> Result[CommitQueueSnapshot, String] {
  guard value is Object(obj) else {
    return Err("commit_queue state must be an object")
  }
  let head_rev = match req_field(obj, "headRev") {
    Ok(v) =>
      match decode_itf_int(v) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let history = match req_field(obj, "history") {
    Ok(v) =>
      match decode_itf_int_list(v) {
        Ok(xs) => xs
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let prev_history_len = match req_field(obj, "prevHistoryLen") {
    Ok(v) =>
      match decode_itf_int(v) {
        Ok(x) => x
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let (head_d1, head_d2) = match req_field(obj, "headVersions") {
    Ok(v) =>
      match decode_def_pair_map(v) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let rev_wp_ok : Array[(Int, Bool)] = []
  match req_field(obj, "revWholeProgramOk") {
    Ok(v) =>
      match decode_itf_map_entries(v) {
        Ok(entries) => {
          for entry in entries {
            let (kj, vj) = entry
            let k = match decode_itf_int(kj) {
              Ok(x) => x
              Err(e) => return Err(e)
            }
            let ok = match decode_itf_bool(vj) {
              Ok(b) => b
              Err(e) => return Err(e)
            }
            rev_wp_ok.push((k, ok))
          }
          rev_wp_ok.sort_by((a, b) => a.0.compare(b.0))
        }
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let candidates : Array[CandSnapshot] = []
  match req_field(obj, "candidates") {
    Ok(v) =>
      match decode_itf_map_entries(v) {
        Ok(entries) => {
          for entry in entries {
            let (kj, vj) = entry
            let cid = match decode_itf_int(kj) {
              Ok(x) => x
              Err(e) => return Err(e)
            }
            match decode_candidate_snapshot(cid, vj) {
              Ok(cs) => candidates.push(cs)
              Err(e) => return Err(e)
            }
          }
          candidates.sort_by((a, b) => a.cand_id.compare(b.cand_id))
        }
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let queue = match req_field(obj, "queue") {
    Ok(v) =>
      match decode_itf_int_list(v) {
        Ok(xs) => xs
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let mut spec_1 = "SpecPending"
  let mut spec_2 = "SpecPending"
  let mut spec_3 = "SpecPending"
  match req_field(obj, "specResults") {
    Ok(v) =>
      match decode_itf_map_entries(v) {
        Ok(entries) =>
          for entry in entries {
            let (kj, vj) = entry
            let d = match decode_itf_int(kj) {
              Ok(x) => x
              Err(e) => return Err(e)
            }
            let tag = match decode_itf_variant_tag(vj) {
              Ok(t) => t
              Err(e) => return Err(e)
            }
            if d == 1 {
              spec_1 = tag
            } else if d == 2 {
              spec_2 = tag
            } else if d == 3 {
              spec_3 = tag
            }
          }
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let mut lease_h1 = 0
  match req_field(obj, "leases") {
    Ok(v) =>
      match decode_itf_map_entries(v) {
        Ok(entries) =>
          for entry in entries {
            let (kj, vj) = entry
            let h = match decode_itf_int(kj) {
              Ok(x) => x
              Err(e) => return Err(e)
            }
            let holder = match decode_itf_int(vj) {
              Ok(x) => x
              Err(e) => return Err(e)
            }
            if h == 1 {
              lease_h1 = holder
            }
          }
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let accepted_commits : Array[CommitRecordSnapshot] = []
  match req_field(obj, "acceptedCommits") {
    Ok(Array(items)) =>
      for item in items {
        match decode_commit_record_snapshot(item) {
          Ok(rec) => accepted_commits.push(rec)
          Err(e) => return Err(e)
        }
      }
    Ok(_) => return Err("acceptedCommits must be a JSON array")
    Err(e) => return Err(e)
  }
  let committed_set = match req_field(obj, "committedSet") {
    Ok(v) =>
      match decode_itf_int_set(v) {
        Ok(xs) => xs
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let committed_cand_ids = match req_field(obj, "committedCandIds") {
    Ok(v) =>
      match decode_itf_int_set(v) {
        Ok(xs) => xs
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let cancelled_cands = match req_field(obj, "cancelledCands") {
    Ok(v) =>
      match decode_itf_int_set(v) {
        Ok(xs) => xs
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  let superseded_revs = match req_field(obj, "supersededRevs") {
    Ok(v) =>
      match decode_itf_int_set(v) {
        Ok(xs) => xs
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  Ok({
    head_rev,
    history,
    prev_history_len,
    head_d1,
    head_d2,
    rev_wp_ok,
    candidates,
    queue,
    spec_1,
    spec_2,
    spec_3,
    lease_h1,
    accepted_commits,
    committed_set,
    committed_cand_ids,
    cancelled_cands,
    superseded_revs,
  })
}
