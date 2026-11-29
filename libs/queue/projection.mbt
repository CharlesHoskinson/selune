///|
/// Exact 1:1 Quint conformance projection matching `spec/commit_queue.qnt` and
/// `spec/SCHEMA-CONTRACT.md` (14 top-level state vars, 11 frozen protocol actions).

///|
/// Projected per-candidate state matching `Candidate` in `spec/commit_queue.qnt`.
#derive(Eq, Debug)
pub(all) struct QuintCandidateProjection {
  status : CandStatus
  base_rev : Int
  read_set : Map[Int, Int]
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
/// Projected immutable commit audit record matching `CommitRecord` in `spec/commit_queue.qnt`
/// (P0-11 Option A: single batch tip revision + per-member provenance).
#derive(Eq, Debug)
pub(all) struct QuintCommitRecordProjection {
  cand_id : Int
  rev : Int
  closure_digest : Int
  evidence_valid : Bool
  evidence_closure : Int
  read_set : Map[Int, Int]
  head_versions_at_commit : Map[Int, Int]
  prefix_spec_outcome : SpecOutcome
  whole_program_passed : Bool
  batch_tip_passed : Bool
  alone_valid : Bool
}

///|
/// Exact 1:1 observable state projection of `CommitQueue` onto `spec/commit_queue.qnt`'s
/// 14 frozen state variables (`spec/SCHEMA-CONTRACT.md` Sec 2).
#derive(Eq, Debug)
pub(all) struct QueueStateProjection {
  head_rev : Int
  history : Array[Int]
  prev_history_len : Int
  head_versions : Map[Int, Int]
  rev_whole_program_ok : Map[Int, Bool]
  candidates : Map[Int, QuintCandidateProjection]
  queue : Array[Int]
  spec_results : Map[Int, SpecOutcome]
  leases : Map[Int, Int]
  accepted_commits : Array[QuintCommitRecordProjection]
  committed_set : Array[Int]
  committed_cand_ids : Array[Int]
  cancelled_cands : Array[Int]
  superseded_revs : Array[Int]
}

///|
/// Frozen 11 protocol actions from `spec/SCHEMA-CONTRACT.md` Sec 3 for direct
/// Quint ITF trace conformance and 1,000,000-schedule DST replay.
#derive(Eq, Debug)
pub(all) enum QueueAction {
  StepPropose(Int, Int, Bool, Bool)
  StepProposeRevert(Int, Int, Int)
  StepAcquireLease(Int, Int)
  StepReleaseLease(Int, Int)
  StepValidate(Int)
  StepEnqueue(Int)
  StepReplay(Int, Bool)
  StepEvalSpecBatch(Int, Bool)
  StepPublishBatch(Int)
  StepBisectBatch(Int)
  StepCancel(Int)
}

///|
/// Canonical injective closure digest matching `computeClosureDigest` in `spec/commit_queue.qnt`.
pub fn compute_quint_closure_digest(
  cand_id : Int,
  base_rev : Int,
  gen : Int,
  read_set : Map[Int, Int],
  write_defs : Array[Int],
) -> Int {
  let r1 = match read_set.get(1) {
    Some(v) => v
    None => 0
  }
  let r2 = match read_set.get(2) {
    Some(v) => v
    None => 0
  }
  let w1 = if array_contains_int(write_defs, 1) { 2 } else { 0 }
  let w2 = if array_contains_int(write_defs, 2) { 1 } else { 0 }
  cand_id * 1000000 + base_rev * 10000 + gen * 1000 + r1 * 100 + r2 * 10 + w1 + w2
}

///|
/// Read defs for Quint bounded `shape` encoding (`1..4`).
pub fn quint_shape_read_defs(shape : Int) -> Array[Int] {
  if shape == 1 {
    [1]
  } else if shape == 2 {
    [2]
  } else {
    [1, 2]
  }
}

///|
/// Write defs for Quint bounded `shape` encoding (`1..4`).
pub fn quint_shape_write_defs(shape : Int) -> Array[Int] {
  if shape == 1 || shape == 3 {
    [1]
  } else {
    [2]
  }
}

///|
pub fn quint_cand_key(cand_id : Int) -> String {
  "cand:\{cand_id}"
}

///|
pub fn quint_def_key(def_id : Int) -> String {
  "def:\{def_id}"
}

///|
pub fn quint_hotspot_key(hotspot_id : Int) -> String {
  "hotspot:\{hotspot_id}"
}

///|
pub fn quint_rev_key(rev : Int) -> String {
  "rev:\{rev}"
}

///|
fn array_contains_int(xs : Array[Int], target : Int) -> Bool {
  for x in xs {
    if x == target {
      return true
    }
  }
  false
}

///|
fn array_contains_str(xs : Array[String], target : String) -> Bool {
  for x in xs {
    if x == target {
      return true
    }
  }
  false
}

///|
fn sort_unique_ints(xs : Array[Int]) -> Array[Int] {
  let out : Array[Int] = []
  for x in xs {
    if !array_contains_int(out, x) {
      out.push(x)
    }
  }
  for i in 1..<out.length() {
    let key = out[i]
    let mut j = i
    for ;; {
      if j <= 0 || out[j - 1] <= key {
        break
      }
      out[j] = out[j - 1]
      j = j - 1
    }
    out[j] = key
  }
  out
}

///|
fn clone_int_map(src : Map[Int, Int]) -> Map[Int, Int] {
  let out : Map[Int, Int] = Map([])
  src.each((k, v) => out[k] = v)
  out
}

///|
fn clone_bool_map(src : Map[Int, Bool]) -> Map[Int, Bool] {
  let out : Map[Int, Bool] = Map([])
  src.each((k, v) => out[k] = v)
  out
}

///|
fn clone_str_map(src : Map[String, String]) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  src.each((k, v) => out[k] = v)
  out
}
