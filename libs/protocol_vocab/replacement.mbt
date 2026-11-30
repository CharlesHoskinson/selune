///|
/// ALG-010: Contextual replacement, real-to-ideal simulator relations, and
/// two-world relational privacy-transfer claim validation with separate
/// functional conformance and cryptographic proof evidence.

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
#derive(Eq, Debug)
pub(all) struct CryptographicProofEvidence {
  proof_id : String
  assumptions : Array[String]
  bound : AdvantageBound
  receipt : @ct.ProofReceipt?
  required_prelude : @ct.ProofPrelude?
  expected_candidate_digest : String?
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
#derive(Eq, Debug)
pub(all) enum IdealPrivacyPremise {
  Missing
  RegradedIdealPrivacy(String, String, AdvantageBound)
  ClosureConditionProof(String, String, String)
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
/// Canonical digest over the exact set of admitted context IDs and effect-composition laws
/// so changing contexts or laws invalidates stale replacement evidence (`ALG-010`).
pub fn compute_context_law_digest(
  admitted_context_ids : Array[String],
  composition_laws : Array[String],
) -> @ct.Digest32 {
  let enc = CanonicalEncoder::new("context-law-set")
  enc.list_field("contexts", sort_strings(admitted_context_ids))
  enc.list_field("laws", sort_strings(composition_laws))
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
pub fn ReplacementClaim::digest(self : ReplacementClaim) -> @ct.Digest32 {
  let enc = CanonicalEncoder::new("replacement-claim")
  enc.field("claim_id", self.claim_id)
  enc.field("kind", self.claim_kind.label())
  enc.field("interp_id", self.interpretation_id)
  enc.field("interp_digest", self.interpretation_digest.to_hex())
  enc.field("obs_id", self.observation_policy_id)
  enc.field("obs_digest", self.observation_policy_digest.to_hex())
  enc.field("ctx_law_digest", self.context_law_digest.to_hex())
  enc.list_field("assumptions", sort_strings(self.assumptions))
  enc.field("bound", self.bound.canonical_string())
  enc.digest()
}

///|
#derive(Eq, Debug)
pub(all) enum ClaimRejectionReason {
  MissingBinding(String)
  StaleEvidenceRecheckRequired(String)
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
fn validate_claim_structure(
  claim : ReplacementClaim,
  current_interp_id : String,
  current_interp_digest : @ct.Digest32,
  current_obs_policy_digest : @ct.Digest32,
  current_context_ids : Array[String],
  current_composition_laws : Array[String],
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
  // Check separate cryptographic proof evidence whenever required or attached
  match claim.crypto_evidence {
    Some(ce) => {
      if ce.proof_id.length() == 0 {
        return Some(
          MissingCryptographicEvidence("cryptographic proof_id is empty"),
        )
      }
      match (ce.receipt, ce.required_prelude, ce.expected_candidate_digest) {
        (Some(rcpt), Some(prelude), Some(cand)) =>
          if !rcpt.is_strictly_proved(prelude, cand) {
            return Some(
              InvalidProofReceipt(
                "attached ProofReceipt failed strict verification gate",
              ),
            )
          }
        _ => ()
      }
    }
    None =>
      match claim.claim_kind {
        SecureEmulation | PrivacyTransfer =>
          return Some(
            MissingCryptographicEvidence(
              "functional conformance alone does not satisfy cryptographic emulation or privacy transfer; separate cryptographic proof evidence is required",
            ),
          )
        ContextualReplacement => ()
      }
  }

  // Enforce real-to-ideal simulator and ideal-world privacy premises
  match claim.claim_kind {
    ContextualReplacement => None
    SecureEmulation =>
      match claim.simulator {
        None =>
          Some(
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
            Some(
              MissingSimulatorRelation(
                "simulator relation is incomplete or unestablished",
              ),
            )
          } else {
            None
          }
      }
    PrivacyTransfer =>
      match claim.simulator {
        None =>
          Some(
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
          // Same resource-boundary simulator must apply before either challenge context is chosen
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
              Some(
                MissingIdealPrivacyPremise(
                  "PrivacyTransfer requires an ideal-world privacy premise after regrading or a closure-condition proof",
                ),
              )
            RegradedIdealPrivacy(pid, obs_class, _) =>
              if pid.length() == 0 || obs_class != sim.regraded_observer_class {
                Some(
                  MissingIdealPrivacyPremise(
                    "regraded ideal privacy observer class does not match simulator regrading",
                  ),
                )
              } else {
                None
              }
            ClosureConditionProof(pid, closed_sim_id, obs_class) =>
              if pid.length() == 0 ||
                closed_sim_id != sim.simulator_id ||
                obs_class != sim.regraded_observer_class {
                Some(
                  MissingIdealPrivacyPremise(
                    "closure condition proof does not bind to the stated simulator and observer class",
                  ),
                )
              } else {
                None
              }
          }
        }
      }
  }
}

///|
/// Validate a contextual replacement or security claim against a base observation context
/// and every admitted context, enforcing `ALG-010` bindings, recheck-on-change, distinguishing
/// context rejection, simulator relations, and ideal-privacy transfer premises.
pub fn verify_replacement_claim(
  claim : ReplacementClaim,
  current_interp_id : String,
  current_interp_digest : @ct.Digest32,
  current_obs_policy_digest : @ct.Digest32,
  base_context : AdmittedContext,
  admitted_contexts : Array[AdmittedContext],
  current_composition_laws : Array[String],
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
