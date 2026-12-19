///|
/// Silverfire Q13 hill-climb candidate policy gate (`Q13-18`, `Q13-19`, `Q13-20`,
/// `Q13-42`) wired directly to dual-prelude proved kernel
/// `@pproofs.q13_policy_hill_climb_admissible`.

///|
#derive(Eq, Debug)
pub(all) struct HillClimbPolicyDecision {
  allowed : Bool
  return_to_stage2 : Bool
  verdict_regressed : Bool
  level_regressed : Bool
  added_axiom : Bool
  security_gate_failed : Bool
  contract_digest_changed : Bool
  violations : Array[String]
}

///|
fn q13_policy_evidence_rank(e : AuditEvidence) -> Int32 {
  match e {
    Proved => 9
    Passed => 8
    Unknown => 3
    Timeout => 2
    Unsupported => 2
    Cancelled => 2
    ToolError => 1
    Failed => 0
    Disproved => 0
    Counterexample => 0
  }
}

///|
/// Q13-18, Q13-19, Q13-20, Q13-42: Evaluate a hill-climb candidate in Stage 4a,
/// 4b, or 6 against incumbent obligation verdicts, L0..L3 evidence levels (`0..3`),
/// incumbent axiom set, security gate outcomes, and sealed Stage 2 contract digests.
pub fn evaluate_q13_hill_climb_policy(
  incumbent_verdicts~ : Array[(String, AuditEvidence)],
  candidate_verdicts~ : Array[(String, AuditEvidence)],
  incumbent_levels~ : Array[(String, Int32)],
  candidate_levels~ : Array[(String, Int32)],
  incumbent_axioms~ : Array[String],
  candidate_axioms~ : Array[String],
  security_gates~ : Array[(String, AuditEvidence)],
  sealed_contract_digests~ : Array[(String, String)],
  candidate_contract_digests~ : Array[(String, String)],
) -> HillClimbPolicyDecision {
  let violations : Array[String] = []
  let cand_v_map : Map[String, AuditEvidence] = Map([])
  for pair in candidate_verdicts {
    cand_v_map[pair.0] = pair.1
  }
  let mut verdict_regressed = false
  for pair in incumbent_verdicts {
    let (row, inc_v) = pair
    match cand_v_map.get(row) {
      None => {
        verdict_regressed = true
        violations.push("Q13-18 missing verdict for obligation " + row)
      }
      Some(cand_v) =>
        if q13_policy_evidence_rank(cand_v) < q13_policy_evidence_rank(inc_v) {
          verdict_regressed = true
          violations.push("Q13-18 verdict regression on " + row)
        }
    }
  }
  let cand_l_map : Map[String, Int32] = Map([])
  for pair in candidate_levels {
    cand_l_map[pair.0] = pair.1
  }
  let mut level_regressed = false
  for pair in incumbent_levels {
    let (row, inc_l) = pair
    match cand_l_map.get(row) {
      None => {
        level_regressed = true
        violations.push("Q13-18 missing evidence level for obligation " + row)
      }
      Some(cand_l) =>
        if cand_l < inc_l {
          level_regressed = true
          violations.push("Q13-18 evidence level regression on " + row)
        }
    }
  }
  let mut added_axiom = false
  for ax in candidate_axioms {
    if !incumbent_axioms.contains(ax) {
      added_axiom = true
      violations.push("Q13-19 candidate added new axiom: " + ax)
    }
  }
  let mut security_failed = false
  for pair in security_gates {
    let (gname, st) = pair
    if !is_green(st) {
      security_failed = true
      violations.push("Q13-20 candidate failed security gate: " + gname)
    }
  }
  let cand_d_map : Map[String, String] = Map([])
  for pair in candidate_contract_digests {
    cand_d_map[pair.0] = pair.1
  }
  let mut digest_changed = false
  for pair in sealed_contract_digests {
    let (cid, expected) = pair
    match cand_d_map.get(cid) {
      Some(actual) =>
        if actual != expected {
          digest_changed = true
          violations.push("Q13-42 contract digest changed: " + cid)
        }
      None => {
        digest_changed = true
        violations.push("Q13-42 missing sealed contract digest: " + cid)
      }
    }
  }
  let allowed = @pproofs.q13_policy_hill_climb_admissible(
    verdict_regressed, level_regressed, added_axiom, security_failed, digest_changed,
  )
  {
    allowed,
    return_to_stage2: digest_changed,
    verdict_regressed,
    level_regressed,
    added_axiom,
    security_gate_failed: security_failed,
    contract_digest_changed: digest_changed,
    violations,
  }
}
