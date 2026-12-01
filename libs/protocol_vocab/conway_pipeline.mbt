///|
/// Cardano Conway STS & CIP-1694 Governance checked protocol vocabulary bindings
/// (`CLG-001`..`CLG-024`, `ALG-001`..`ALG-008`, closing `H-04` / `CLG-023`).
///
/// Declares:
/// - Typed boundary ports & `UsePolicy` linear authorities for:
///   1. `Phase2Valid` transaction pipeline:
///      `decode_conway_tx ; snapshot_pre_certs_utxow ; apply_certs ; apply_gov ; verify_utxow_witnesses ; settle_utxo_fee_valid`
///   2. `Phase2Invalid` collateral settlement pipeline (capability-gated, zero cert/gov write slots):
///      `decode_phase2_invalid_tx ; check_validation_tag_invalid ; settle_collateral_only`
///   3. CIP-1694 epoch boundary pipeline:
///      `ratify_priority_fold ; enact_actions_and_prune ; epoch_refund_and_reconcile`
/// - Complete `CLG-001`..`CLG-024` clause binding table (`conway_clause_bindings`),
/// - Revision-bound EARS & Quint projections (`conway_ledger_session`, `conway_ledger_projection_context`),
/// - Rooted `ALG-008` trace conformance model (`conway_ledger_trace_model`).

///|
/// Supported Cardano Conway network profiles (`CLG-002`, `CLG-013`).
#derive(Eq, Debug)
pub(all) enum ConwayNetwork {
  Mainnet
  Preprod
  Preview
}

///|
pub fn ConwayNetwork::network_id(self : ConwayNetwork) -> String {
  match self {
    Mainnet => "mainnet"
    Preprod => "preprod"
    Preview => "preview"
  }
}

///|
pub fn ConwayNetwork::domain_tag(self : ConwayNetwork) -> String {
  "cardano.conway." + self.network_id()
}

///|
pub fn ConwayNetwork::default_profile_id(self : ConwayNetwork) -> String {
  "cardano.conway." + self.network_id() + ".sts"
}

///|
pub fn ConwayNetwork::crypto_suite(self : ConwayNetwork) -> @ct.CryptoSuite {
  match self {
    Mainnet => @ct.CryptoSuite::Sha256
    Preprod => @ct.CryptoSuite::Sha256
    Preview => @ct.CryptoSuite::Sha256
  }
}

///|
/// Phase-2 transaction validity execution mode (`CLG-005`, `CLG-019`).
#derive(Eq, Debug)
pub(all) enum ConwayPhase2Mode {
  Phase2Valid
  Phase2Invalid
}

///|
pub fn ConwayPhase2Mode::label(self : ConwayPhase2Mode) -> String {
  match self {
    Phase2Valid => "phase2_valid"
    Phase2Invalid => "phase2_invalid"
  }
}

///|
/// Explicit specification clause binding entry connecting `CLG-001`..`CLG-024`
/// to checked `libs/protocol_vocab` primitives and Conway STS stages (`CLG-023`).
#derive(Eq, Debug)
pub(all) struct ConwayClauseBinding {
  clause_id : String
  stage : String
  primitive_or_rule : String
  summary : String
}

///|
/// Complete normative binding table covering all 24 clauses `CLG-001`..`CLG-024` (`CLG-023`).
pub fn conway_clause_bindings() -> Array[ConwayClauseBinding] {
  [
    {
      clause_id: "CLG-001",
      stage: "CODEC",
      primitive_or_rule: "decode_conway_tx",
      summary: "Canonical CBOR decoding and domain-separated tx/body/script-integrity digests",
    },
    {
      clause_id: "CLG-002",
      stage: "UTXO",
      primitive_or_rule: "settle_utxo_fee_valid",
      summary: "UTxO spend/output predicates, pure reference input preservation, and Byron refusal",
    },
    {
      clause_id: "CLG-003",
      stage: "UTXO",
      primitive_or_rule: "snapshot_pre_certs_utxow",
      summary: "Checked Ada/multi-asset preservation, pre-CERTS stored-deposit refunds, and donation accrual",
    },
    {
      clause_id: "CLG-004",
      stage: "UTXO",
      primitive_or_rule: "settle_utxo_fee_valid",
      summary: "Deterministic Conway min-fee, ExUnits cap, and tiered reference-script size fee",
    },
    {
      clause_id: "CLG-005",
      stage: "UTXOS",
      primitive_or_rule: "settle_collateral_only",
      summary: "Phase-2 validity tag check and collateral-only settlement discarding staged state",
    },
    {
      clause_id: "CLG-006",
      stage: "UTXOW",
      primitive_or_rule: "verify_utxow_witnesses",
      summary: "VKey/script witness checks, datums, redeemers, metadata, and script integrity hash",
    },
    {
      clause_id: "CLG-007",
      stage: "UTXOS",
      primitive_or_rule: "verify_utxow_witnesses",
      summary: "Metered script-hook boundary and real CIP-49 secp256k1 ECDSA builtin error-vs-false split",
    },
    {
      clause_id: "CLG-008",
      stage: "CERTS",
      primitive_or_rule: "apply_certs",
      summary: "Left-to-right sequential certificate fold with atomic rollback on predicate failure",
    },
    {
      clause_id: "CLG-009",
      stage: "DELEG_POOL",
      primitive_or_rule: "apply_certs",
      summary: "Stake credential registration/deregistration, stored-deposit refund, and pool/DRep delegation",
    },
    {
      clause_id: "CLG-010",
      stage: "GOVCERT",
      primitive_or_rule: "apply_certs",
      summary: "DRep registration deposit, expiry initialization, update, and stored-deposit unregistration",
    },
    {
      clause_id: "CLG-011",
      stage: "GOVCERT",
      primitive_or_rule: "apply_certs",
      summary: "Constitutional Committee hot-key authorization and irreversible resignation",
    },
    {
      clause_id: "CLG-012",
      stage: "GOV",
      primitive_or_rule: "apply_gov",
      summary: "DRep dormant-epoch expiry bump on proposal submission and voting expiry extension",
    },
    {
      clause_id: "CLG-013",
      stage: "GOV",
      primitive_or_rule: "apply_gov",
      summary: "Proposal admission, deposit/network checks, per-purpose PrevGovActionId lineage, and bootstrap rules",
    },
    {
      clause_id: "CLG-014",
      stage: "GOV",
      primitive_or_rule: "apply_gov",
      summary: "Constitution guardrails script hash validation and voter role/election/expiry eligibility",
    },
    {
      clause_id: "CLG-015",
      stage: "RATIFY",
      primitive_or_rule: "ratify_priority_fold",
      summary: "Multi-body CC/SPO/DRep exact rational thresholds with zero-denominator guard",
    },
    {
      clause_id: "CLG-016",
      stage: "RATIFY",
      primitive_or_rule: "ratify_priority_fold",
      summary: "Priority fold preserving OMap insertion-order ties, delaying-action isolation, and expiry",
    },
    {
      clause_id: "CLG-017",
      stage: "ENACT",
      primitive_or_rule: "enact_actions_and_prune",
      summary: "Total enactment across all 7 CIP-1694 actions and competing sibling/descendant pruning",
    },
    {
      clause_id: "CLG-018",
      stage: "EPOCH",
      primitive_or_rule: "epoch_refund_and_reconcile",
      summary: "Epoch boundary order, once-per-proposal deposit refunds to account/treasury, and donation flush",
    },
    {
      clause_id: "CLG-019",
      stage: "LEDGER",
      primitive_or_rule: "snapshot_pre_certs_utxow",
      summary: "LEDGER composition ordering CERTS -> GOV with pre-CERTS certState threaded to UTXOW/UTXO",
    },
    {
      clause_id: "CLG-020",
      stage: "BBODY",
      primitive_or_rule: "settle_utxo_fee_valid",
      summary: "Block body byte-size, hash, ExUnits, reference-script cap, and header ProtVer enforcement",
    },
    {
      clause_id: "CLG-021",
      stage: "EXECUTION",
      primitive_or_rule: "build_conway_ledger_profile",
      summary: "Serial vs ParallelPrecheck vs SpeculativeParallel state-root parity across contending keys",
    },
    {
      clause_id: "CLG-022",
      stage: "CONFORMANCE",
      primitive_or_rule: "conway_ledger_trace_model",
      summary: "Four-target deterministic serialization, errors, state roots, and Imp oracle conformance",
    },
    {
      clause_id: "CLG-023",
      stage: "MODEL_VOCAB",
      primitive_or_rule: "conway_clause_bindings",
      summary: "Bounded Quint governance/epoch model, 8 negative mutants, protocol_vocab and MARS bindings",
    },
    {
      clause_id: "CLG-024",
      stage: "PROOFS",
      primitive_or_rule: "conway_ledger_projection_context",
      summary: "Dual-prelude moon prove arithmetic mirror kernels and unbounded Lean 4.35.0 Conway theorems",
    },
  ]
}

///|
pub fn lookup_conway_clause_binding(clause_id : String) -> ConwayClauseBinding? {
  for entry in conway_clause_bindings() {
    if entry.clause_id == clause_id {
      return Some(entry)
    }
  }
  None
}

///|
/// Full typed boundary port bundle for Cardano Conway STS & CIP-1694 governance.
#derive(Eq, Debug)
pub(all) struct ConwayLedgerPorts {
  network : ConwayNetwork
  profile_id : String
  context : String
  tx_envelope : Port
  decoded_tx : Port
  pre_certs_refund_snapshot : Port
  cert_state_token : Port
  post_certs_state : Port
  gov_state_token : Port
  post_gov_state : Port
  witness_verified : Port
  pure_ref_inputs : Port
  collateral_cap : Port
  collateral_verified : Port
  settled_tx_receipt : Port
  epoch_proposals : Port
  delaying_lock_slot : Port
  ratified_batch : Port
  enacted_state : Port
  epoch_receipt : Port
}

///|
fn resolve_conway_profile_id(
  network : ConwayNetwork,
  profile_id : String,
) -> String {
  if profile_id == "" {
    network.default_profile_id()
  } else {
    profile_id
  }
}

///|
/// Construct typed boundary ports for Conway transaction and epoch STS transitions.
pub fn conway_ledger_ports(
  network : ConwayNetwork,
  profile_id? : String = "",
) -> ConwayLedgerPorts {
  let pid = resolve_conway_profile_id(network, profile_id)
  let nid = network.network_id()
  let domain = network.domain_tag()
  let suite = network.crypto_suite()
  let context = "conway.sts." + nid + "." + pid
  {
    network,
    profile_id: pid,
    context,
    tx_envelope: {
      wire: Authority("ConwayTxEnvelope:" + nid),
      suite,
      domain,
      role: "ledger_ingress",
      context,
      use_policy: OneUse,
      authority_id: Some("conway-tx-envelope:" + nid),
    },
    decoded_tx: {
      wire: Opaque("DecodedConwayTx:" + nid),
      suite,
      domain,
      role: "ledger_sts",
      context,
      use_policy: OneUse,
      authority_id: Some("decoded-conway-tx:" + nid),
    },
    pre_certs_refund_snapshot: {
      wire: Authority("PreCertsRefundSnapshot:" + nid),
      suite,
      domain,
      role: "utxow_snapshot",
      context,
      use_policy: OneUse,
      authority_id: Some("pre-certs-refund-snapshot:" + nid),
    },
    cert_state_token: {
      wire: Authority("CertStateToken:" + nid),
      suite,
      domain,
      role: "certs_sts",
      context,
      use_policy: OneUse,
      authority_id: Some("cert-state:" + nid),
    },
    post_certs_state: {
      wire: Authority("PostCertsState:" + nid),
      suite,
      domain,
      role: "gov_sts",
      context,
      use_policy: OneUse,
      authority_id: Some("post-certs-state:" + nid),
    },
    gov_state_token: {
      wire: Authority("GovStateToken:" + nid),
      suite,
      domain,
      role: "gov_sts",
      context,
      use_policy: OneUse,
      authority_id: Some("gov-state:" + nid),
    },
    post_gov_state: {
      wire: Authority("PostGovState:" + nid),
      suite,
      domain,
      role: "utxo_sts",
      context,
      use_policy: OneUse,
      authority_id: Some("post-gov-state:" + nid),
    },
    witness_verified: {
      wire: Authority("UtxowVerified:" + nid),
      suite,
      domain,
      role: "utxo_sts",
      context,
      use_policy: OneUse,
      authority_id: Some("utxow-verified:" + nid),
    },
    pure_ref_inputs: {
      wire: Opaque("PureRefInputs:" + nid),
      suite,
      domain,
      role: "utxo_readonly",
      context,
      use_policy: Copyable,
      authority_id: None,
    },
    collateral_cap: {
      wire: Authority("CollateralSettleCap:" + nid),
      suite,
      domain,
      role: "utxos_collateral",
      context,
      use_policy: OneUse,
      authority_id: Some("collateral-settle-cap:" + nid),
    },
    collateral_verified: {
      wire: Authority("CollateralVerified:" + nid),
      suite,
      domain,
      role: "utxos_collateral",
      context,
      use_policy: OneUse,
      authority_id: Some("collateral-verified:" + nid),
    },
    settled_tx_receipt: {
      wire: Receipt,
      suite,
      domain,
      role: "ledger_commit",
      context,
      use_policy: Copyable,
      authority_id: None,
    },
    epoch_proposals: {
      wire: Authority("EpochProposalsOMap:" + nid),
      suite,
      domain,
      role: "ratify_sts",
      context,
      use_policy: OneUse,
      authority_id: Some("epoch-proposals-omap:" + nid),
    },
    delaying_lock_slot: {
      wire: Authority("SingleDelayingSlot:" + nid),
      suite,
      domain,
      role: "ratify_sts",
      context,
      use_policy: OneUse,
      authority_id: Some("single-delaying-slot:" + nid),
    },
    ratified_batch: {
      wire: Opaque("RatifiedBatch:" + nid),
      suite,
      domain,
      role: "enact_sts",
      context,
      use_policy: OneUse,
      authority_id: Some("ratified-batch:" + nid),
    },
    enacted_state: {
      wire: Authority("EnactedState:" + nid),
      suite,
      domain,
      role: "epoch_sts",
      context,
      use_policy: OneUse,
      authority_id: Some("enacted-state:" + nid),
    },
    epoch_receipt: {
      wire: Receipt,
      suite,
      domain,
      role: "epoch_commit",
      context,
      use_policy: Copyable,
      authority_id: None,
    },
  }
}

///|
/// Register Conway STS & CIP-1694 governance primitives and build a checked `ProtocolProfile`.
/// When `allow_phase2_invalid` is `false`, the collateral-settlement primitives are excluded from
/// `profile.allowed_primitives` so Phase-2 invalid settlement fails closed unless explicitly admitted.
pub fn build_conway_ledger_profile(
  network : ConwayNetwork,
  profile_id? : String = "",
  profile_revision? : String = "conway-prof-v0.3.0-1",
  registry_revision? : String = "conway-reg-v0.3.0-1",
  allow_phase2_invalid? : Bool = true,
) -> (ProtocolProfile, PrimitiveRegistry) raise VocabError {
  let pid = resolve_conway_profile_id(network, profile_id)
  let p = conway_ledger_ports(network, profile_id=pid)
  let reg = PrimitiveRegistry::new(registry_revision)

  // === Pipeline A: Phase2Valid Transaction STS (Pre-CERTS UTXOW -> CERTS -> GOV -> UTXO Fee Settle) ===
  reg.register({
    id: "decode_conway_tx",
    clause_id: "CLG-001",
    kind: Operation,
    inputs: [p.tx_envelope, p.cert_state_token, p.gov_state_token, p.pure_ref_inputs],
    outputs: [p.decoded_tx, p.cert_state_token, p.gov_state_token, p.pure_ref_inputs],
    effect_slots: [],
  })

  reg.register({
    id: "snapshot_pre_certs_utxow",
    clause_id: "CLG-003",
    kind: Operation,
    inputs: [p.decoded_tx, p.cert_state_token, p.gov_state_token, p.pure_ref_inputs],
    outputs: [
      p.decoded_tx,
      p.pre_certs_refund_snapshot,
      p.cert_state_token,
      p.gov_state_token,
      p.pure_ref_inputs,
    ],
    effect_slots: [ReadState("cert_state_deposits")],
  })

  reg.register({
    id: "apply_certs",
    clause_id: "CLG-008",
    kind: Operation,
    inputs: [
      p.decoded_tx,
      p.pre_certs_refund_snapshot,
      p.cert_state_token,
      p.gov_state_token,
      p.pure_ref_inputs,
    ],
    outputs: [
      p.decoded_tx,
      p.pre_certs_refund_snapshot,
      p.post_certs_state,
      p.gov_state_token,
      p.pure_ref_inputs,
    ],
    effect_slots: [WriteState("cert_state")],
  })

  reg.register({
    id: "apply_gov",
    clause_id: "CLG-013",
    kind: Operation,
    inputs: [
      p.decoded_tx,
      p.pre_certs_refund_snapshot,
      p.post_certs_state,
      p.gov_state_token,
      p.pure_ref_inputs,
    ],
    outputs: [
      p.decoded_tx,
      p.pre_certs_refund_snapshot,
      p.post_certs_state,
      p.post_gov_state,
      p.pure_ref_inputs,
    ],
    effect_slots: [WriteState("gov_state")],
  })

  reg.register({
    id: "verify_utxow_witnesses",
    clause_id: "CLG-006",
    kind: Operation,
    inputs: [
      p.decoded_tx,
      p.pre_certs_refund_snapshot,
      p.post_certs_state,
      p.post_gov_state,
      p.pure_ref_inputs,
    ],
    outputs: [
      p.witness_verified,
      p.pre_certs_refund_snapshot,
      p.post_certs_state,
      p.post_gov_state,
      p.pure_ref_inputs,
    ],
    effect_slots: [
      ReadState("utxo_ref_scripts"),
      ProviderAction("cip49_script_hook"),
    ],
  })

  reg.register({
    id: "settle_utxo_fee_valid",
    clause_id: "CLG-004",
    kind: Consume,
    inputs: [
      p.witness_verified,
      p.pre_certs_refund_snapshot,
      p.post_certs_state,
      p.post_gov_state,
      p.pure_ref_inputs,
    ],
    outputs: [p.settled_tx_receipt, p.pure_ref_inputs],
    effect_slots: [WriteState("utxo_state"), WriteState("fee_pot")],
  })

  // === Pipeline B: Phase2Invalid Collateral Settlement (zero cert/gov write slots!) ===
  reg.register({
    id: "decode_phase2_invalid_tx",
    clause_id: "CLG-001",
    kind: Operation,
    inputs: [p.tx_envelope, p.collateral_cap, p.pure_ref_inputs],
    outputs: [p.decoded_tx, p.collateral_cap, p.pure_ref_inputs],
    effect_slots: [],
  })

  reg.register({
    id: "check_validation_tag_invalid",
    clause_id: "CLG-005",
    kind: Consume,
    inputs: [p.decoded_tx, p.collateral_cap, p.pure_ref_inputs],
    outputs: [p.collateral_verified, p.pure_ref_inputs],
    effect_slots: [ProviderAction("cip49_script_hook")],
  })

  reg.register({
    id: "settle_collateral_only",
    clause_id: "CLG-005",
    kind: Consume,
    inputs: [p.collateral_verified, p.pure_ref_inputs],
    outputs: [p.settled_tx_receipt, p.pure_ref_inputs],
    effect_slots: [WriteState("utxo_collateral"), WriteState("fee_pot")],
  })

  // === Pipeline C: CIP-1694 Epoch Boundary (RATIFY -> ENACT -> EPOCH) ===
  reg.register({
    id: "ratify_priority_fold",
    clause_id: "CLG-015",
    kind: Consume,
    inputs: [p.epoch_proposals, p.delaying_lock_slot],
    outputs: [p.ratified_batch],
    effect_slots: [ReadState("stake_distribution"), ReadState("drep_activity")],
  })

  reg.register({
    id: "enact_actions_and_prune",
    clause_id: "CLG-017",
    kind: Consume,
    inputs: [p.ratified_batch],
    outputs: [p.enacted_state],
    effect_slots: [WriteState("enact_state"), WriteState("gov_proposals")],
  })

  reg.register({
    id: "epoch_refund_and_reconcile",
    clause_id: "CLG-018",
    kind: Consume,
    inputs: [p.enacted_state],
    outputs: [p.epoch_receipt],
    effect_slots: [WriteState("reward_accounts"), WriteState("treasury_pot")],
  })

  let allowed : Array[String] = [
    "decode_conway_tx",
    "snapshot_pre_certs_utxow",
    "apply_certs",
    "apply_gov",
    "verify_utxow_witnesses",
    "settle_utxo_fee_valid",
    "ratify_priority_fold",
    "enact_actions_and_prune",
    "epoch_refund_and_reconcile",
  ]
  if allow_phase2_invalid {
    allowed.push("decode_phase2_invalid_tx")
    allowed.push("check_validation_tag_invalid")
    allowed.push("settle_collateral_only")
  }

  let profile = ProtocolProfile::new(
    pid,
    profile_revision,
    allowed,
    [],
    [
      {
        law_id: "law.conway_pure_ref_reads_commute",
        left_kind: ReadState("utxo_ref_scripts"),
        right_kind: ReadState("utxo_ref_scripts"),
        allow_same_resource: true,
      },
      {
        law_id: "law.conway_cert_deposit_reads_commute",
        left_kind: ReadState("cert_state_deposits"),
        right_kind: ReadState("cert_state_deposits"),
        allow_same_resource: true,
      },
    ],
  )
  (profile, reg)
}

///|
/// Checked 6-step sequential `Phase2Valid` Conway transaction pipeline:
/// `decode_conway_tx ; snapshot_pre_certs_utxow ; apply_certs ; apply_gov ; verify_utxow_witnesses ; settle_utxo_fee_valid`.
pub fn conway_valid_tx_protocol_term(
  deposits_alias? : String = "cert_deposits_snap",
  cert_state_alias? : String = "cert_state",
  gov_state_alias? : String = "gov_state",
  ref_scripts_alias? : String = "utxo_ref_scripts",
  script_hook_alias? : String = "cip49_script_hook",
  utxo_state_alias? : String = "utxo_state",
  fee_pot_alias? : String = "fee_pot",
) -> ProtocolTerm {
  Seq(
    Step("decode_conway_tx", []),
    Seq(
      Step("snapshot_pre_certs_utxow", [deposits_alias]),
      Seq(
        Step("apply_certs", [cert_state_alias]),
        Seq(
          Step("apply_gov", [gov_state_alias]),
          Seq(
            Step("verify_utxow_witnesses", [ref_scripts_alias, script_hook_alias]),
            Step("settle_utxo_fee_valid", [utxo_state_alias, fee_pot_alias]),
          ),
        ),
      ),
    ),
  )
}

///|
/// Checked 3-step `Phase2Invalid` collateral settlement pipeline (`CLG-005`, `CLG-019`):
/// `decode_phase2_invalid_tx ; check_validation_tag_invalid ; settle_collateral_only`.
pub fn conway_phase2_invalid_protocol_term(
  script_hook_alias? : String = "cip49_script_hook",
  collateral_alias? : String = "utxo_collateral",
  fee_pot_alias? : String = "fee_pot",
) -> ProtocolTerm {
  Seq(
    Step("decode_phase2_invalid_tx", []),
    Seq(
      Step("check_validation_tag_invalid", [script_hook_alias]),
      Step("settle_collateral_only", [collateral_alias, fee_pot_alias]),
    ),
  )
}

///|
/// Checked 3-step CIP-1694 epoch boundary pipeline (`CLG-015`..`CLG-018`):
/// `ratify_priority_fold ; enact_actions_and_prune ; epoch_refund_and_reconcile`.
pub fn conway_epoch_protocol_term(
  stake_alias? : String = "stake_distribution",
  drep_alias? : String = "drep_activity",
  enact_alias? : String = "enact_state",
  proposals_alias? : String = "gov_proposals",
  rewards_alias? : String = "reward_accounts",
  treasury_alias? : String = "treasury_pot",
) -> ProtocolTerm {
  Seq(
    Step("ratify_priority_fold", [stake_alias, drep_alias]),
    Seq(
      Step("enact_actions_and_prune", [enact_alias, proposals_alias]),
      Step("epoch_refund_and_reconcile", [rewards_alias, treasury_alias]),
    ),
  )
}

///|
/// Build an `EffectProvider` binding Conway physical ledger state keys and metered
/// CIP-49 script-hook provider slots (`ALG-003`, `CLG-007`, `CLG-021`).
pub fn build_conway_effect_provider(
  provider_id : String,
  network : ConwayNetwork,
  epoch : Int64,
  tx_tag : String,
) -> EffectProvider raise VocabError {
  let prefix = "conway:" + network.network_id() + ":e" + epoch.to_string() + ":"
  let bindings : Array[(String, PhysicalResource)] = [
    ("cert_deposits_snap", StateKeyRes(prefix + "cert_deposits")),
    ("cert_state", StateKeyRes(prefix + "cert_state")),
    ("gov_state", StateKeyRes(prefix + "gov_state")),
    ("utxo_ref_scripts", StateKeyRes(prefix + "utxo_ref_scripts")),
    ("utxo_state", StateKeyRes(prefix + "utxo_state:" + tx_tag)),
    ("utxo_collateral", StateKeyRes(prefix + "utxo_collateral:" + tx_tag)),
    ("fee_pot", StateKeyRes(prefix + "fee_pot")),
    ("stake_distribution", StateKeyRes(prefix + "stake_dist")),
    ("drep_activity", StateKeyRes(prefix + "drep_activity")),
    ("enact_state", StateKeyRes(prefix + "enact_state")),
    ("gov_proposals", StateKeyRes(prefix + "gov_proposals")),
    ("reward_accounts", StateKeyRes(prefix + "reward_accounts")),
    ("treasury_pot", StateKeyRes(prefix + "treasury_pot")),
    ("cip49_script_hook", ProviderSlotRes(provider_id, "cip49_script_hook")),
  ]
  EffectProvider::new(provider_id, bindings)
}

///|
/// Build the bounded protocol session for Cardano Conway STS & CIP-1694 governance
/// preserving exact clause IDs across EARS and Quint projections (`ALG-004`, `ALG-005`, `CLG-023`).
pub fn conway_ledger_session(
  network? : ConwayNetwork = Mainnet,
  profile_id? : String = "",
  profile_revision? : String = "conway-prof-v0.3.0-1",
  registry_revision? : String = "conway-reg-v0.3.0-1",
  mode? : ConwayPhase2Mode = Phase2Valid,
) -> BoundedSession {
  let pid = resolve_conway_profile_id(network, profile_id)
  let mlabel = mode.label()
  {
    session_id: "conway-sts-" + network.network_id() + "-" + mlabel,
    profile_id: pid,
    profile_revision,
    registry_revision,
    roles: ["ledger", "certs_gov", "epoch_ratify"],
    initial_state: "idle",
    terminal_states: ["epoch_reconciled"],
    guards: [
      {
        guard_id: "conwayCanonicalDecode",
        clause_id: "CLG-001",
        predicate_expr: "contextValid and phase == \"idle\"",
        description: "Canonical CBOR decoding and domain-separated tx digest check",
      },
      {
        guard_id: "conwayPreCertsSnapshot",
        clause_id: "CLG-003",
        predicate_expr: "contextValid and packageBound and phase == \"decoded\"",
        description: "Snapshot pre-CERTS stored deposits before CERTS and GOV mutations",
      },
      {
        guard_id: "conwayCertsBeforeGov",
        clause_id: "CLG-019",
        predicate_expr: "contextValid and packageBound and phase == \"snapshotted\"",
        description: "Apply CERTS sequentially before GOV so post-cert DReps/CC/accounts are visible",
      },
      {
        guard_id: "conwayPhase2TagAndCollateral",
        clause_id: "CLG-005",
        predicate_expr: "contextValid and mode == \"" + mlabel + "\" and phase == \"gov_applied\"",
        description: "Enforce Phase-2 validity tag agreement and pure reference input preservation",
      },
      {
        guard_id: "conwayRatifyPriorityFold",
        clause_id: "CLG-016",
        predicate_expr: "contextValid and journalHasAccepted and phase == \"tx_settled\"",
        description: "Priority-ordered CIP-1694 ratification preserving insertion order, zero-denom guard, and <= 1 delaying action",
      },
      {
        guard_id: "conwayEpochReconcile",
        clause_id: "CLG-018",
        predicate_expr: "contextValid and journalHasAccepted and phase == \"enacted\"",
        description: "Once-per-proposal deposit refunds to registered return account or treasury and donation flush",
      },
    ],
    transitions: [
      {
        clause_id: "CLG-001",
        from_state: "idle",
        to_state: "decoded",
        actor_role: "ledger",
        recipient_roles: ["certs_gov"],
        event_name: "decode_conway_tx",
        guard_id: "conwayCanonicalDecode",
        allowed_effects: ["decode_canonical_cbor"],
        requirement_text: "When decoding a Conway transaction, the ledger SHALL enforce canonical CBOR and domain-separated digests.",
        crosses_boundary: true,
      },
      {
        clause_id: "CLG-003",
        from_state: "decoded",
        to_state: "snapshotted",
        actor_role: "ledger",
        recipient_roles: ["certs_gov"],
        event_name: "snapshot_pre_certs_utxow",
        guard_id: "conwayPreCertsSnapshot",
        allowed_effects: ["read_cert_deposits"],
        requirement_text: "When executing LEDGER, the ledger SHALL snapshot pre-CERTS stored deposits for UTXOW refunds before applying CERTS.",
        crosses_boundary: true,
      },
      {
        clause_id: "CLG-019",
        from_state: "snapshotted",
        to_state: "gov_applied",
        actor_role: "certs_gov",
        recipient_roles: ["ledger"],
        event_name: "apply_certs_then_gov",
        guard_id: "conwayCertsBeforeGov",
        allowed_effects: ["write_cert_state", "write_gov_state"],
        requirement_text: "When processing a Phase2Valid transaction, the ledger SHALL execute CERTS before GOV and discard both on Phase2Invalid.",
        crosses_boundary: true,
      },
      {
        clause_id: "CLG-005",
        from_state: "gov_applied",
        to_state: "tx_settled",
        actor_role: "ledger",
        recipient_roles: ["epoch_ratify"],
        event_name: "settle_utxo_or_collateral",
        guard_id: "conwayPhase2TagAndCollateral",
        allowed_effects: ["write_utxo_state", "write_fee_pot"],
        requirement_text: "When settling UTXO/UTXOS, the ledger SHALL preserve pure reference inputs and enforce ValidationTagMismatch.",
        crosses_boundary: true,
      },
      {
        clause_id: "CLG-016",
        from_state: "tx_settled",
        to_state: "enacted",
        actor_role: "epoch_ratify",
        recipient_roles: ["ledger"],
        event_name: "ratify_and_enact",
        guard_id: "conwayRatifyPriorityFold",
        allowed_effects: ["write_enact_state", "write_gov_proposals"],
        requirement_text: "When running RATIFY/ENACT, governance SHALL traverse exact priority order with insertion-order ties, zero-denom rejection, and at most one delaying action per epoch.",
        crosses_boundary: true,
      },
      {
        clause_id: "CLG-018",
        from_state: "enacted",
        to_state: "epoch_reconciled",
        actor_role: "epoch_ratify",
        recipient_roles: ["ledger", "certs_gov"],
        event_name: "epoch_refund_and_reconcile",
        guard_id: "conwayEpochReconcile",
        allowed_effects: ["write_reward_accounts", "write_treasury_pot"],
        requirement_text: "When closing an epoch, EPOCH SHALL refund every removed proposal deposit once to its return account or treasury and reconcile utxosDeposited == totalObligation.",
        crosses_boundary: true,
      },
    ],
    max_steps: 12,
  }
}

///|
/// Build a checked `(ProtocolProfile, PrimitiveRegistry, CheckedProtocol, ProjectionContext)`
/// for Conway STS pipelines (`Phase2Valid`, `Phase2Invalid`, or `Epoch`), cryptographically
/// binding EARS and Quint projections (`CLG-023`, `CLG-024`, `ALG-004`, `ALG-005`).
pub fn conway_ledger_projection_context(
  network? : ConwayNetwork = Mainnet,
  profile_id? : String = "",
  profile_revision? : String = "conway-prof-v0.3.0-1",
  registry_revision? : String = "conway-reg-v0.3.0-1",
  mode? : ConwayPhase2Mode = Phase2Valid,
) -> (ProtocolProfile, PrimitiveRegistry, CheckedProtocol, ProjectionContext) raise {
  let pid = resolve_conway_profile_id(network, profile_id)
  let (profile, reg) = build_conway_ledger_profile(
    network,
    profile_id=pid,
    profile_revision~,
    registry_revision~,
    allow_phase2_invalid=true,
  )
  let term = match mode {
    Phase2Valid => conway_valid_tx_protocol_term()
    Phase2Invalid => conway_phase2_invalid_protocol_term()
  }
  let checked = elaborate(
    "conway-sts-" + network.network_id() + "-" + mode.label(),
    term,
    profile,
    reg,
  )
  validate_terminal_use(checked, [])
  let ctx = ProjectionContext::from_checked(checked, profile, reg)
  (profile, reg, checked, ctx)
}

///|
/// Construct the genesis `StateView` for `ALG-008` rooted Conway STS trace conformance (`CLG-022`, `CLG-023`).
pub fn conway_trace_genesis_state(
  network : ConwayNetwork,
  initial_utxo_ada : Int64,
  initial_treasury : Int64,
  initial_deposits : Int64,
) -> StateView {
  let global_ada = initial_utxo_ada + initial_treasury + initial_deposits
  StateView::new(0L, 0L, initial_entries=[
    ("phase", VStr("idle")),
    ("network", VStr(network.network_id())),
    ("epoch", VInt(1L)),
    ("utxo_ada", VInt(initial_utxo_ada)),
    ("treasury", VInt(initial_treasury)),
    ("fees", VInt(0L)),
    ("deposits", VInt(initial_deposits)),
    ("donations", VInt(0L)),
    ("global_ada", VInt(global_ada)),
    ("pure_ref_present", VBool(true)),
    ("delaying_enacted_this_epoch", VInt(0L)),
    ("valid_tx_count", VInt(0L)),
    ("collateral_tx_count", VInt(0L)),
  ])
}

///|
/// Build an `ALG-008` rooted `TraceModel` for Cardano Conway STS transitions enforcing:
/// - `apply_valid_tx`: global Ada conservation + pure reference input preservation (`CLG-002`, `CLG-003`, `CLG-019`)
/// - `apply_phase2_invalid`: tag agreement (`isValid == false && scriptPass == false`) + collateral fee settlement without touching certs/gov/donations (`CLG-005`)
/// - `reject_tag_mismatch`: zero state change when `isValid` disagrees with script hook (`CLG-005`)
/// - `ratify_enact_epoch`: zero-denominator guard (`CLG-015`), delaying-action lock `<= 1` (`CLG-016`), and donation flush to treasury preserving `global_ada` (`CLG-018`).
pub fn conway_ledger_trace_model(
  network : ConwayNetwork,
  profile_id : String,
  model_revision : @ct.Digest32,
  authorized_roots : Array[@ct.Digest32],
) -> TraceModel {
  let expected_net = network.network_id()
  let rules : Array[String] = [
    "apply_valid_tx",
    "apply_phase2_invalid",
    "reject_tag_mismatch",
    "ratify_enact_epoch",
  ]

  let step_checker = fn(
    rule : String,
    input : SemValue,
    hint : String,
    cur : StateView,
  ) -> StepDecision {
    if state_str_field(cur, "network") != expected_net {
      return StepRefuted("state network disagrees with pinned Conway model")
    }
    if !state_bool_field(cur, "pure_ref_present") {
      return StepRefuted("pure reference input invariant already violated")
    }
    let utxo_ada = state_int_field(cur, "utxo_ada")
    let treasury = state_int_field(cur, "treasury")
    let fees = state_int_field(cur, "fees")
    let deposits = state_int_field(cur, "deposits")
    let donations = state_int_field(cur, "donations")
    let global_ada = state_int_field(cur, "global_ada")
    let epoch = state_int_field(cur, "epoch")
    let next = cur.with_entry("last_rule", VStr(rule))

    match rule {
      "apply_valid_tx" =>
        match input {
          VList([VInt(fee_amt), VInt(new_dep), VInt(donation_amt)]) => {
            if fee_amt < 0L || new_dep < 0L || donation_amt < 0L {
              return StepRefuted("negative Ada flow rejected")
            }
            let total_out = fee_amt + new_dep + donation_amt
            if total_out > utxo_ada {
              return StepRefuted("insufficient UTxO Ada for valid tx")
            }
            let next_utxo = utxo_ada - total_out
            let next_fees = fees + fee_amt
            let next_dep = deposits + new_dep
            let next_don = donations + donation_amt
            if next_utxo + treasury + next_fees + next_dep + next_don != global_ada {
              return StepRefuted("global Ada conservation violated")
            }
            let st2 = next
              .with_entry("phase", VStr("tx_settled"))
              .with_entry("utxo_ada", VInt(next_utxo))
              .with_entry("fees", VInt(next_fees))
              .with_entry("deposits", VInt(next_dep))
              .with_entry("donations", VInt(next_don))
              .with_entry("valid_tx_count", VInt(state_int_field(cur, "valid_tx_count") + 1L))
            ValidStep(st2, VInt(next_fees))
          }
          _ => StepRefuted("apply_valid_tx expects [fee, new_deposit, donation]")
        }
      "apply_phase2_invalid" =>
        match input {
          VList([VBool(is_valid_tag), VBool(script_pass), VInt(collat_fee)]) => {
            if is_valid_tag || script_pass {
              return StepRefuted("ValidationTagMismatch: Phase2Invalid requires isValid=false and scriptPass=false")
            }
            if collat_fee <= 0L || collat_fee > utxo_ada {
              return StepRefuted("invalid collateral settlement amount")
            }
            let next_utxo = utxo_ada - collat_fee
            let next_fees = fees + collat_fee
            let st2 = next
              .with_entry("phase", VStr("collateral_settled"))
              .with_entry("utxo_ada", VInt(next_utxo))
              .with_entry("fees", VInt(next_fees))
              .with_entry(
                "collateral_tx_count",
                VInt(state_int_field(cur, "collateral_tx_count") + 1L),
              )
            ValidStep(st2, VInt(next_fees))
          }
          _ => StepRefuted("apply_phase2_invalid expects [isValidTag, scriptPass, collatFee]")
        }
      "reject_tag_mismatch" =>
        match input {
          VList([VBool(is_valid_tag), VBool(script_pass)]) =>
            if is_valid_tag == script_pass {
              StepRefuted("reject_tag_mismatch requires disagreeing tag and script verdict")
            } else {
              ValidStep(next.with_entry("phase", VStr("tag_mismatch_rejected")), VBool(false))
            }
          _ => StepRefuted("reject_tag_mismatch expects [isValidTag, scriptPass]")
        }
      "ratify_enact_epoch" =>
        match input {
          VList([VInt(yes_stake), VInt(denom_stake), VInt(t_num), VInt(t_den), VInt(delaying_cnt)]) => {
            if delaying_cnt < 0L || delaying_cnt > 1L {
              return StepRefuted("CLG-016 violation: at most 1 delaying action may enact per epoch")
            }
            if t_num > 0L && denom_stake == 0L && hint == "enact" {
              return StepRefuted("CLG-015 violation: zero denominator cannot ratify positive threshold")
            }
            if t_den <= 0L || yes_stake < 0L || denom_stake < 0L {
              return StepRefuted("invalid rational threshold inputs")
            }
            let next_treasury = treasury + donations
            let st2 = next
              .with_entry("phase", VStr("epoch_reconciled"))
              .with_entry("epoch", VInt(epoch + 1L))
              .with_entry("treasury", VInt(next_treasury))
              .with_entry("donations", VInt(0L))
              .with_entry("delaying_enacted_this_epoch", VInt(delaying_cnt))
            ValidStep(st2, VInt(epoch + 1L))
          }
          _ => StepRefuted("ratify_enact_epoch expects [yes, denom, tNum, tDen, delayingCount]")
        }
      _ => StepUndecidable("unrecognized Conway trace rule: " + rule)
    }
  }

  let output_observer = fn(
    rule : String,
    _input : SemValue,
    next_st : StateView,
    output : SemValue,
  ) -> Bool {
    let conserved = state_int_field(next_st, "utxo_ada") +
      state_int_field(next_st, "treasury") +
      state_int_field(next_st, "fees") +
      state_int_field(next_st, "deposits") +
      state_int_field(next_st, "donations") ==
      state_int_field(next_st, "global_ada")
    let ref_ok = state_bool_field(next_st, "pure_ref_present")
    if !conserved || !ref_ok {
      return false
    }
    match rule {
      "apply_valid_tx" | "apply_phase2_invalid" =>
        output == VInt(state_int_field(next_st, "fees"))
      "reject_tag_mismatch" => output == VBool(false)
      "ratify_enact_epoch" =>
        state_int_field(next_st, "donations") == 0L &&
        state_int_field(next_st, "delaying_enacted_this_epoch") <= 1L &&
        output == VInt(state_int_field(next_st, "epoch"))
      _ => true
    }
  }

  TraceModel::new(
    profile_id,
    model_revision,
    "cardano-conway-sts-v1",
    authorized_roots,
    rules,
    step_checker,
    output_observer,
  )
}
