///|
/// ALG-010: Contextual replacement, real-to-ideal simulator relations, and
/// two-world relational privacy-transfer claim validation with separate
/// functional conformance and verifier-bound theorem-statement + goal-contract
/// cryptographic proof verification (`SOL-V030-03`, `RB-27`).

///|
#derive(Eq, Debug)
pub(all) enum AdvantageBound {
  ExactEquivalence
  StatisticalBound(Int64, Int64)
  ComputationalBound(String, String)
}

///|
pub fn AdvantageBound::canonical_string(self : AdvantageBound) -> String {
  match self {
    ExactEquivalence => "exact"
    StatisticalBound(num, den) =>
      "stat:" + num.to_string() + "/" + den.to_string()
    ComputationalBound(assump, expr) => "comp:" + assump + ":" + expr
  }
}

///|
#derive(Eq, Debug)
pub(all) struct FunctionalEvidence {
  evidence_id : String
  trace_digest : @ct.Digest32
  fragment_name : String
  passed : Bool
}

///|
pub fn FunctionalEvidence::digest(self : FunctionalEvidence) -> @ct.Digest32 {
  let enc = CanonicalEncoder::new("functional-evidence")
  enc.field("evidence_id", self.evidence_id)
  enc.field("trace_digest", self.trace_digest.to_hex())
  enc.field("fragment", self.fragment_name)
  enc.bool_field("passed", self.passed)
  enc.digest()
}

///|
#derive(Eq, Debug)
pub(all) enum IdealPrivacyPremise {
  Missing
  RegradedIdealPrivacy(String, String, AdvantageBound)
  ClosureConditionProof(String, String, String)
}

///|
pub fn IdealPrivacyPremise::canonical_string(
  self : IdealPrivacyPremise,
) -> String {
  let enc = CanonicalEncoder::new("ideal-privacy-premise")
  match self {
    Missing => enc.field("kind", "missing")
    RegradedIdealPrivacy(pid, obs_class, bound) => {
      enc.field("kind", "regraded")
      enc.field("proof_id", pid)
      enc.field("obs_class", obs_class)
      enc.field("bound", bound.canonical_string())
    }
    ClosureConditionProof(pid, sim_id, obs_class) => {
      enc.field("kind", "closure")
      enc.field("proof_id", pid)
      enc.field("sim_id", sim_id)
      enc.field("obs_class", obs_class)
    }
  }
  enc.to_string()
}

///|
fn target_arch_label(t : @ct.TargetArch) -> String {
  match t {
    @ct.TargetArch::Native => "native"
    @ct.TargetArch::Wasm => "wasm"
    @ct.TargetArch::WasmGc => "wasm-gc"
    @ct.TargetArch::Js => "js"
  }
}

///|
fn proof_prelude_label(p : @ct.ProofPrelude) -> String {
  match p {
    @ct.ProofPrelude::DefaultUnbounded => "default-unbounded"
    @ct.ProofPrelude::MachineInt => "machine-int"
  }
}

///|
fn proof_verdict_label(v : @ct.ProofGoalVerdict) -> String {
  match v {
    @ct.ProofGoalVerdict::Proved => "proved"
    @ct.ProofGoalVerdict::Timeout => "timeout"
    @ct.ProofGoalVerdict::Unknown => "unknown"
    @ct.ProofGoalVerdict::Unsupported => "unsupported"
    @ct.ProofGoalVerdict::Disproved => "disproved"
    @ct.ProofGoalVerdict::ToolError => "tool-error"
  }
}

///|
pub fn proof_receipt_digest(rcpt : @ct.ProofReceipt) -> @ct.Digest32 {
  let enc = CanonicalEncoder::new("proof-receipt")
  enc.field("pkg", rcpt.package_name)
  enc.field("target", target_arch_label(rcpt.target))
  enc.field("prelude", proof_prelude_label(rcpt.prelude))
  enc.field("toolchain", rcpt.toolchain_version)
  enc.field("solver", rcpt.solver_version)
  enc.field("whyml", rcpt.whyml_digest)
  enc.field("candidate", rcpt.candidate_digest)
  enc.list_field("deps", sort_strings(rcpt.dependencies))
  enc.int_field("goal_count", rcpt.goals.length())
  for g in rcpt.goals {
    enc.field("g_sym", g.symbol)
    enc.field("g_id", g.goal_id)
    enc.field("g_span", g.source_span)
    enc.field("g_verdict", proof_verdict_label(g.verdict))
    enc.list_field("g_assump", sort_strings(g.assumptions))
  }
  enc.digest()
}

///|
/// Deterministic 64-hex SHA-256 digest binding a proof goal's normalized contract
/// directly to the normalized claim statement digest (`SOL-V030-03`).
pub fn compute_goal_contract_digest(
  statement_digest : String,
  goal_id : String,
  symbol : String,
  normalized_contract : String,
) -> String {
  let enc = CanonicalEncoder::new("goal-contract")
  enc.field("statement_digest", statement_digest)
  enc.field("goal_id", goal_id)
  enc.field("symbol", symbol)
  enc.field("contract", normalized_contract)
  enc.digest().to_hex()
}

///|
/// Verifier-supplied independent proof verification policy (`SOL-V030-03`, `RB-27`).
/// Pins prelude, candidate digest, WhyML digest, normalized theorem statement digest,
/// required goal IDs, and exact `(goal_id, expected_contract_digest)` bindings.
#derive(Eq, Debug)
pub(all) struct VerifierProofPolicy {
  required_prelude : @ct.ProofPrelude
  expected_candidate_digest : String
  expected_whyml_digest : String
  expected_statement_digest : String
  expected_goal_ids : Array[String]
  expected_goal_contracts : Array[(String, String)]
}

///|
/// Cryptographic proof evidence bound explicitly to the normalized theorem statement digest,
/// assumptions, advantage bound, simulator ID, privacy premise, per-goal contract digests,
/// and a verifiable `@ct.ProofReceipt` (`SOL-V030-03`, `RB-27`).
#derive(Eq, Debug)
pub(all) struct CryptographicProofEvidence {
  proof_id : String
  statement_digest : String
  assumptions : Array[String]
  bound : AdvantageBound
  simulator_id : String?
  privacy_premise : IdealPrivacyPremise?
  goal_contracts : Array[(String, String)]
  receipt : @ct.ProofReceipt?
}

///|
fn canonical_goal_contracts_list(
  pairs : Array[(String, String)],
) -> Array[String] {
  let keys : Array[String] = []
  let by_key : Map[String, String] = Map([])
  for pair in pairs {
    if !by_key.contains(pair.0) {
      keys.push(pair.0)
    }
    by_key.set(pair.0, pair.1)
  }
  let out : Array[String] = []
  for k in sort_strings(keys) {
    match by_key.get(k) {
      Some(v) => out.push(k + "=" + v)
      None => ()
    }
  }
  out
}

///|
pub fn CryptographicProofEvidence::digest(
  self : CryptographicProofEvidence,
) -> @ct.Digest32 {
  let enc = CanonicalEncoder::new("crypto-proof-evidence")
  enc.field("proof_id", self.proof_id)
  enc.field("statement_digest", self.statement_digest)
  enc.list_field("assumptions", sort_strings(self.assumptions))
  enc.field("bound", self.bound.canonical_string())
  enc.field(
    "simulator_id",
    match self.simulator_id {
      Some(s) => s
      None => ""
    },
  )
  enc.field(
    "privacy_premise",
    match self.privacy_premise {
      Some(p) => p.canonical_string()
      None => ""
    },
  )
  enc.list_field("goal_contracts", canonical_goal_contracts_list(self.goal_contracts))
  enc.field(
    "receipt_digest",
    match self.receipt {
      Some(r) => proof_receipt_digest(r).to_hex()
      None => "none"
    },
  )
  enc.digest()
}

///|
/// Stated adversary and resource-boundary simulator relation (`ALG-010`).
/// For two-world privacy transfer, `world0_simulator_id` and `world1_simulator_id`
/// must match `simulator_id` so the same simulator is fixed before choosing either challenge.
#derive(Eq, Debug)
pub(all) struct SimulatorRelation {
  simulator_id : String
  resource_boundary : String
  adversary_interface : String
  ideal_interface : String
  regraded_observer_class : String
  world0_simulator_id : String
  world1_simulator_id : String
  established : Bool
}

///|
pub fn SimulatorRelation::canonical_string(self : SimulatorRelation) -> String {
  let enc = CanonicalEncoder::new("simulator-relation")
  enc.field("sim_id", self.simulator_id)
  enc.field("boundary", self.resource_boundary)
  enc.field("adv", self.adversary_interface)
  enc.field("ideal", self.ideal_interface)
  enc.field("regraded", self.regraded_observer_class)
  enc.field("w0", self.world0_simulator_id)
  enc.field("w1", self.world1_simulator_id)
  enc.bool_field("est", self.established)
  enc.to_string()
}

///|
#derive(Eq, Debug)
pub(all) enum ClaimKind {
  ContextualReplacement
  SecureEmulation
  PrivacyTransfer
}

///|
pub fn ClaimKind::label(self : ClaimKind) -> String {
  match self {
    ContextualReplacement => "ContextualReplacement"
    SecureEmulation => "SecureEmulation"
    PrivacyTransfer => "PrivacyTransfer"
  }
}

///|
/// An executable admitted context that evaluates named system variants (e.g. "real", "ideal")
/// to produce their full joint observation history distributions (`ALG-009`, `ALG-010`).
pub struct AdmittedContext {
  context_id : String
  env_grade : String
  composition_laws_used : Array[String]
  evaluate : (String) -> HistoryDistribution
}

///|
pub fn AdmittedContext::new(
  context_id : String,
  env_grade : String,
  composition_laws_used : Array[String],
  evaluate : (String) -> HistoryDistribution,
) -> AdmittedContext {
  {
    context_id,
    env_grade,
    composition_laws_used: composition_laws_used.copy(),
    evaluate,
  }
}

///|
fn unique_sorted_strings(items : Array[String]) -> Array[String] {
  let uniq : Array[String] = []
  for item in items {
    if !uniq.contains(item) {
      uniq.push(item)
    }
  }
  sort_strings(uniq)
}

///|
fn has_duplicate_strings(items : Array[String]) -> Bool {
  for i = 0; i < items.length(); i = i + 1 {
    for j = i + 1; j < items.length(); j = j + 1 {
      if items[i] == items[j] {
        return true
      }
    }
  }
  false
}

///|
/// Canonical digest over the exact set of admitted context IDs and effect-composition laws
/// so changing contexts or laws invalidates stale replacement evidence (`ALG-010`).
pub fn compute_context_law_digest(
  admitted_context_ids : Array[String],
  composition_laws : Array[String],
) -> @ct.Digest32 {
  let enc = CanonicalEncoder::new("context-law-set")
  enc.list_field("contexts", unique_sorted_strings(admitted_context_ids))
  enc.list_field("laws", unique_sorted_strings(composition_laws))
  enc.digest()
}

///|
#derive(Eq, Debug)
pub(all) struct ReplacementClaim {
  claim_id : String
  claim_kind : ClaimKind
  interpretation_id : String
  interpretation_digest : @ct.Digest32
  observation_policy_id : String
  observation_policy_digest : @ct.Digest32
  admitted_context_ids : Array[String]
  composition_laws : Array[String]
  context_law_digest : @ct.Digest32
  assumptions : Array[String]
  bound : AdvantageBound
  simulator : SimulatorRelation?
  ideal_privacy : IdealPrivacyPremise
  functional_evidence : FunctionalEvidence?
  crypto_evidence : CryptographicProofEvidence?
}

///|
/// Deterministic 64-hex normalized theorem-statement digest joining the claim's
/// interpretation, evaluated admitted contexts, observation policy, composition laws,
/// assumptions, advantage bound, simulator relation, ideal privacy premise, and security
/// notion (`SOL-V030-03`).
pub fn canonical_claim_statement_digest(
  claim : ReplacementClaim,
  evaluated_contexts : Array[String],
  observation_policy_digest : String,
) -> String {
  let enc = CanonicalEncoder::new("claim-statement-v1")
  enc.field("claim_id", claim.claim_id)
  enc.field("security_notion", claim.claim_kind.label())
  enc.field("interp_id", claim.interpretation_id)
  enc.field("interp_digest", claim.interpretation_digest.to_hex())
  enc.field("obs_policy_id", claim.observation_policy_id)
  enc.field("obs_policy_digest", observation_policy_digest)
  enc.list_field("evaluated_contexts", unique_sorted_strings(evaluated_contexts))
  enc.list_field("composition_laws", unique_sorted_strings(claim.composition_laws))
  enc.list_field("assumptions", unique_sorted_strings(claim.assumptions))
  enc.field("bound", claim.bound.canonical_string())
  enc.field(
    "simulator",
    match claim.simulator {
      Some(s) => s.canonical_string()
      None => "none"
    },
  )
  enc.field("privacy_premise", claim.ideal_privacy.canonical_string())
  enc.digest().to_hex()
}

///|
/// Canonical claim digest binding interpretation, observation policy, exact admitted context & law
/// sets, assumptions, bound, simulator relation, ideal privacy premise, and attached functional
/// and cryptographic evidence digests (`SOL-V030-03`, `RB-27`).
pub fn ReplacementClaim::digest(self : ReplacementClaim) -> @ct.Digest32 {
  let enc = CanonicalEncoder::new("replacement-claim")
  enc.field("claim_id", self.claim_id)
  enc.field("kind", self.claim_kind.label())
  enc.field("interp_id", self.interpretation_id)
  enc.field("interp_digest", self.interpretation_digest.to_hex())
  enc.field("obs_id", self.observation_policy_id)
  enc.field("obs_digest", self.observation_policy_digest.to_hex())
  enc.list_field("admitted_ctx", unique_sorted_strings(self.admitted_context_ids))
  enc.list_field("comp_laws", unique_sorted_strings(self.composition_laws))
  enc.field("ctx_law_digest", self.context_law_digest.to_hex())
  enc.list_field("assumptions", unique_sorted_strings(self.assumptions))
  enc.field("bound", self.bound.canonical_string())
  enc.field(
    "simulator",
    match self.simulator {
      Some(s) => s.canonical_string()
      None => "none"
    },
  )
  enc.field("ideal_privacy", self.ideal_privacy.canonical_string())
  enc.field(
    "functional_evidence",
    match self.functional_evidence {
      Some(fe) => fe.digest().to_hex()
      None => "none"
    },
  )
  enc.field(
    "crypto_evidence",
    match self.crypto_evidence {
      Some(ce) => ce.digest().to_hex()
      None => "none"
    },
  )
  enc.digest()
}

///|
#derive(Eq, Debug)
pub(all) enum ClaimRejectionReason {
  MissingBinding(String)
  StaleEvidenceRecheckRequired(String)
  IncompleteContextCoverage(String)
  EvidenceBindingMismatch(String)
  StatementBindingMismatch(String)
  GoalContractMismatch(String, String, String)
  BaseObservationDiverged(HistoryComparisonVerdict)
  DistinguishedByAdmittedContext(String, HistoryComparisonVerdict)
  MissingSimulatorRelation(String)
  ChallengeDependentSimulator(String)
  MissingIdealPrivacyPremise(String)
  MissingCryptographicEvidence(String)
  InvalidProofReceipt(String)
  FunctionalConformanceFailed(String)
}

///|
#derive(Eq, Debug)
pub(all) enum ReplacementVerdict {
  ClaimAccepted(@ct.Digest32)
  ClaimRejected(ClaimRejectionReason)
}

///|
fn lookup_contract_pair(
  pairs : Array[(String, String)],
  goal_id : String,
) -> String? {
  for p in pairs {
    if p.0 == goal_id {
      return Some(p.1)
    }
  }
  None
}

///|
fn validate_crypto_evidence(
  claim : ReplacementClaim,
  ce : CryptographicProofEvidence,
  evaluated_context_ids : Array[String],
  current_obs_policy_digest : @ct.Digest32,
  proof_policy : VerifierProofPolicy?,
) -> ClaimRejectionReason? {
  if ce.proof_id.length() == 0 {
    return Some(MissingCryptographicEvidence("cryptographic proof_id is empty"))
  }
  // Bind assumptions and bound strictly against the claim
  if unique_sorted_strings(ce.assumptions) !=
    unique_sorted_strings(claim.assumptions) {
    return Some(
      EvidenceBindingMismatch(
        "cryptographic evidence assumptions do not match claim assumptions",
      ),
    )
  }
  if ce.bound != claim.bound {
    return Some(
      EvidenceBindingMismatch(
        "cryptographic evidence bound does not match claim bound",
      ),
    )
  }
  // Bind simulator_id and privacy_premise when claim relies on simulation / privacy transfer
  match claim.claim_kind {
    SecureEmulation | PrivacyTransfer =>
      match claim.simulator {
        Some(sim) =>
          if ce.simulator_id != Some(sim.simulator_id) {
            return Some(
              EvidenceBindingMismatch(
                "cryptographic evidence simulator_id does not match claim simulator",
              ),
            )
          }
        None => ()
      }
    ContextualReplacement => ()
  }
  if claim.claim_kind == PrivacyTransfer {
    if ce.privacy_premise != Some(claim.ideal_privacy) {
      return Some(
        EvidenceBindingMismatch(
          "cryptographic evidence privacy_premise does not match claim ideal_privacy",
        ),
      )
    }
  }
  // Strict proof receipt check: NO unchecked bypass branch when any field is missing!
  let rcpt = match ce.receipt {
    Some(r) => r
    None =>
      return Some(
        MissingCryptographicEvidence(
          "cryptographic evidence MUST include a verifiable ProofReceipt",
        ),
      )
  }
  let pol = match proof_policy {
    Some(p) => p
    None =>
      return Some(
        InvalidProofReceipt(
          "verifier proof policy (prelude, candidate, whyml, statement digest, expected goal contracts) is required",
        ),
      )
  }
  if pol.expected_candidate_digest.length() == 0 ||
    pol.expected_whyml_digest.length() == 0 ||
    !is_valid_sha256_hex(pol.expected_statement_digest) ||
    pol.expected_goal_ids.is_empty() ||
    pol.expected_goal_contracts.is_empty() {
    return Some(
      InvalidProofReceipt(
        "verifier proof policy must supply non-empty candidate/whyml digests, valid 64-hex statement digest, and non-empty goal contracts",
      ),
    )
  }
  // Verify exact 1-to-1 goal ID alignment between expected_goal_ids and expected_goal_contracts
  let pol_contract_ids = pol.expected_goal_contracts.map(fn(p) { p.0 })
  if has_duplicate_strings(pol.expected_goal_ids) ||
    has_duplicate_strings(pol_contract_ids) ||
    unique_sorted_strings(pol.expected_goal_ids) !=
    unique_sorted_strings(pol_contract_ids) {
    return Some(
      InvalidProofReceipt(
        "verifier proof policy expected_goal_ids and expected_goal_contracts must match 1-to-1 without duplicates",
      ),
    )
  }
  for pair in pol.expected_goal_contracts {
    if pair.0.length() == 0 || !is_valid_sha256_hex(pair.1) {
      return Some(
        InvalidProofReceipt(
          "verifier proof policy expected goal contract digest must be valid 64-hex for " +
          pair.0,
        ),
      )
    }
  }

  // SOL-V030-03: Verifier-owned normalized theorem statement binding!
  let live_stmt_digest = canonical_claim_statement_digest(
    claim,
    evaluated_context_ids,
    current_obs_policy_digest.to_hex(),
  )
  if live_stmt_digest != pol.expected_statement_digest {
    return Some(
      StatementBindingMismatch(
        "normalized claim statement digest disagrees with verifier-pinned expected_statement_digest",
      ),
    )
  }
  if !is_valid_sha256_hex(ce.statement_digest) ||
    ce.statement_digest != pol.expected_statement_digest {
    return Some(
      StatementBindingMismatch(
        "cryptographic evidence statement_digest disagrees with verifier-pinned expected_statement_digest",
      ),
    )
  }

  // Receipt WhyML provenance & strict goal-set verification
  if rcpt.whyml_digest != pol.expected_whyml_digest {
    return Some(
      InvalidProofReceipt(
        "ProofReceipt whyml_digest disagrees with verifier policy",
      ),
    )
  }
  if !rcpt.is_strictly_proved_for_goals(
      pol.required_prelude,
      pol.expected_candidate_digest,
      pol.expected_goal_ids,
    ) {
    return Some(
      InvalidProofReceipt(
        "ProofReceipt failed strict goal-set verification gate",
      ),
    )
  }
  // Explicit defense-in-depth verdict check on EVERY goal record (including extra siblings!)
  for g in rcpt.goals {
    if g.verdict != @ct.ProofGoalVerdict::Proved || !g.assumptions.is_empty() {
      return Some(
        InvalidProofReceipt(
          "ProofReceipt contains non-Proved or assumption-bearing goal: " +
          g.goal_id,
        ),
      )
    }
  }

  // SOL-V030-03: Exact per-goal contract digest verification against verifier policy & receipt goals
  let ev_contract_ids = ce.goal_contracts.map(fn(p) { p.0 })
  if has_duplicate_strings(ev_contract_ids) {
    return Some(
      InvalidProofReceipt("duplicate goal_id in cryptographic evidence goal_contracts"),
    )
  }
  for req_pair in pol.expected_goal_contracts {
    let (req_gid, expected_cd) = req_pair
    let mut receipt_goal_ok = false
    for g in rcpt.goals {
      if g.goal_id == req_gid &&
        g.verdict == @ct.ProofGoalVerdict::Proved &&
        g.assumptions.is_empty() {
        receipt_goal_ok = true
        break
      }
    }
    if !receipt_goal_ok {
      return Some(
        InvalidProofReceipt(
          "expected goal missing or unproved in receipt: " + req_gid,
        ),
      )
    }
    match lookup_contract_pair(ce.goal_contracts, req_gid) {
      Some(actual_cd) =>
        if !is_valid_sha256_hex(actual_cd) || actual_cd != expected_cd {
          return Some(GoalContractMismatch(req_gid, expected_cd, actual_cd))
        }
      None => return Some(GoalContractMismatch(req_gid, expected_cd, "missing"))
    }
  }
  None
}

///|
fn validate_claim_structure(
  claim : ReplacementClaim,
  current_interp_id : String,
  current_interp_digest : @ct.Digest32,
  current_obs_policy_digest : @ct.Digest32,
  current_context_ids : Array[String],
  current_composition_laws : Array[String],
  proof_policy : VerifierProofPolicy?,
) -> ClaimRejectionReason? {
  if claim.claim_id.length() == 0 ||
    claim.interpretation_id.length() == 0 ||
    claim.observation_policy_id.length() == 0 ||
    claim.admitted_context_ids.is_empty() {
    return Some(
      MissingBinding(
        "claim must bind named interpretation, observation policy, and admitted contexts",
      ),
    )
  }
  if has_duplicate_strings(claim.admitted_context_ids) ||
    has_duplicate_strings(current_context_ids) {
    return Some(
      IncompleteContextCoverage("duplicate context IDs are not permitted"),
    )
  }
  // Exact set equality between declared admitted_context_ids and evaluated current_context_ids
  let declared_ctx_set = unique_sorted_strings(claim.admitted_context_ids)
  let evaluated_ctx_set = unique_sorted_strings(current_context_ids)
  for cid in declared_ctx_set {
    if !evaluated_ctx_set.contains(cid) {
      return Some(
        IncompleteContextCoverage(
          "declared admitted context was not evaluated: " + cid,
        ),
      )
    }
  }
  for cid in evaluated_ctx_set {
    if !declared_ctx_set.contains(cid) {
      return Some(
        IncompleteContextCoverage(
          "evaluated context is outside claim's declared admitted_context_ids: " +
          cid,
        ),
      )
    }
  }
  // Exact set equality between declared composition_laws and live composition laws
  let declared_law_set = unique_sorted_strings(claim.composition_laws)
  let live_law_set = unique_sorted_strings(current_composition_laws)
  if declared_law_set != live_law_set {
    return Some(
      StaleEvidenceRecheckRequired(
        "composition laws changed relative to claim's declared composition_laws",
      ),
    )
  }
  if claim.interpretation_id != current_interp_id ||
    claim.interpretation_digest != current_interp_digest {
    return Some(
      StaleEvidenceRecheckRequired(
        "interpretation binding changed; recheck required",
      ),
    )
  }
  if claim.observation_policy_digest != current_obs_policy_digest {
    return Some(
      StaleEvidenceRecheckRequired(
        "observation policy digest changed; recheck required",
      ),
    )
  }
  let live_ctx_law_digest = compute_context_law_digest(
    current_context_ids,
    current_composition_laws,
  )
  if claim.context_law_digest != live_ctx_law_digest {
    return Some(
      StaleEvidenceRecheckRequired(
        "admitted contexts or effect-composition laws changed; recheck required",
      ),
    )
  }
  match claim.functional_evidence {
    Some(fe) =>
      if !fe.passed || fe.evidence_id.length() == 0 {
        return Some(
          FunctionalConformanceFailed(
            "recorded functional conformance evidence did not pass",
          ),
        )
      }
    None => ()
  }

  // Enforce real-to-ideal simulator and ideal-world privacy premises BEFORE crypto binding checks
  match claim.claim_kind {
    ContextualReplacement => ()
    SecureEmulation =>
      match claim.simulator {
        None =>
          return Some(
            MissingSimulatorRelation(
              "SecureEmulation requires a stated adversary and simulator relation",
            ),
          )
        Some(sim) =>
          if !sim.established ||
            sim.simulator_id.length() == 0 ||
            sim.adversary_interface.length() == 0 ||
            sim.ideal_interface.length() == 0 ||
            sim.resource_boundary.length() == 0 {
            return Some(
              MissingSimulatorRelation(
                "simulator relation is incomplete or unestablished",
              ),
            )
          }
      }
    PrivacyTransfer =>
      match claim.simulator {
        None =>
          return Some(
            MissingSimulatorRelation(
              "PrivacyTransfer requires a resource-boundary simulator relation",
            ),
          )
        Some(sim) => {
          if !sim.established ||
            sim.simulator_id.length() == 0 ||
            sim.adversary_interface.length() == 0 ||
            sim.ideal_interface.length() == 0 ||
            sim.resource_boundary.length() == 0 ||
            sim.regraded_observer_class.length() == 0 {
            return Some(
              MissingSimulatorRelation(
                "simulator relation for PrivacyTransfer is incomplete or unestablished",
              ),
            )
          }
          if sim.world0_simulator_id != sim.simulator_id ||
            sim.world1_simulator_id != sim.simulator_id {
            return Some(
              ChallengeDependentSimulator(
                "PrivacyTransfer requires one fixed resource-boundary simulator across both challenge worlds",
              ),
            )
          }
          match claim.ideal_privacy {
            Missing =>
              return Some(
                MissingIdealPrivacyPremise(
                  "PrivacyTransfer requires an ideal-world privacy premise after regrading or a closure-condition proof",
                ),
              )
            RegradedIdealPrivacy(pid, obs_class, _) =>
              if pid.length() == 0 || obs_class != sim.regraded_observer_class {
                return Some(
                  MissingIdealPrivacyPremise(
                    "regraded ideal privacy observer class does not match simulator regrading",
                  ),
                )
              }
            ClosureConditionProof(pid, closed_sim_id, obs_class) =>
              if pid.length() == 0 ||
                closed_sim_id != sim.simulator_id ||
                obs_class != sim.regraded_observer_class {
                return Some(
                  MissingIdealPrivacyPremise(
                    "closure condition proof does not bind to the stated simulator and observer class",
                  ),
                )
              }
          }
        }
      }
  }

  // Strictly validate cryptographic proof evidence (mandatory for SecureEmulation & PrivacyTransfer;
  // whenever attached on ContextualReplacement, also strictly verified with zero unchecked bypass!)
  match claim.crypto_evidence {
    Some(ce) =>
      validate_crypto_evidence(
        claim,
        ce,
        current_context_ids,
        current_obs_policy_digest,
        proof_policy,
      )
    None =>
      match claim.claim_kind {
        SecureEmulation | PrivacyTransfer =>
          Some(
            MissingCryptographicEvidence(
              "functional conformance alone does not satisfy cryptographic emulation or privacy transfer; verified cryptographic proof evidence is required",
            ),
          )
        ContextualReplacement => None
      }
  }
}

///|
/// Validate a contextual replacement or security claim against a base observation context
/// and every admitted context, enforcing `ALG-010`, `SOL-V030-03`, and `RB-27`:
/// - exact context & composition-law coverage,
/// - verifier-owned normalized theorem statement & per-goal contract binding,
/// - verifier-supplied prelude/candidate/whyml/goal-set proof verification with zero unchecked bypass,
/// - strict assumption/bound/simulator/privacy-premise binding,
/// - distinguishing-context rejection over full joint observation distributions.
pub fn verify_replacement_claim(
  claim : ReplacementClaim,
  current_interp_id : String,
  current_interp_digest : @ct.Digest32,
  current_obs_policy_digest : @ct.Digest32,
  base_context : AdmittedContext,
  admitted_contexts : Array[AdmittedContext],
  current_composition_laws : Array[String],
  proof_policy? : VerifierProofPolicy? = None,
  real_label? : String = "real",
  ideal_label? : String = "ideal",
) -> ReplacementVerdict {
  let ctx_ids = admitted_contexts.map(fn(c) { c.context_id })
  match
    validate_claim_structure(
      claim,
      current_interp_id,
      current_interp_digest,
      current_obs_policy_digest,
      ctx_ids,
      current_composition_laws,
      proof_policy,
    ) {
    Some(err) => return ClaimRejected(err)
    None => ()
  }

  // Verify every context's required effect-composition laws are currently authorized
  for ctx in admitted_contexts {
    for law in ctx.composition_laws_used {
      if !current_composition_laws.contains(law) {
        return ClaimRejected(
          StaleEvidenceRecheckRequired(
            "context " + ctx.context_id + " relies on missing law " + law,
          ),
        )
      }
    }
  }

  // 1. Check base observation context
  let base_real = (base_context.evaluate)(real_label)
  let base_ideal = (base_context.evaluate)(ideal_label)
  let base_cmp = compare_history_distributions(base_real, base_ideal)
  match base_cmp {
    JointlyEquivalent => ()
    other => return ClaimRejected(BaseObservationDiverged(other))
  }

  // 2. Check every admitted context (catches replacements that agree on base yet diverge in context)
  for ctx in admitted_contexts {
    let ctx_real = (ctx.evaluate)(real_label)
    let ctx_ideal = (ctx.evaluate)(ideal_label)
    let cmp = compare_history_distributions(ctx_real, ctx_ideal)
    match cmp {
      JointlyEquivalent => ()
      other =>
        return ClaimRejected(
          DistinguishedByAdmittedContext(ctx.context_id, other),
        )
    }
  }

  ClaimAccepted(claim.digest())
}
