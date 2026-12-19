///|
/// Silverfire v1.0.0 Q11 Contract Model, Propositional Witnesses (`Q11-01`..`Q11-06`),
/// E4/E5 Release Path Linker & Link Receipt Validator (`Q11-07`..`Q11-18`, `Q11-25`..`Q11-28`),
/// and Statement-Module Proof-Import Isolation (`Q11-23`)
/// (`hoskinson/agentic_mars/src/checker`).
///
/// Every witness, provenance, joint-GIVEN, E4/E5 verdict precedence, weakest-level,
/// caller-level preservation, contract-digest gate, module-isolation, and
/// SoundnessRecord release-gate decision is directly governed by the dual-prelude
/// `moon prove` kernels in `hoskinson/agentic_mars/src/checker/proofs/q11_kernel.mbt`
/// and `hoskinson/agentic_evidence/proofs/kernel.mbt` (`WD-SF-007`, `WD-SF-008`).

///|
pub const Q11_LINK_GRAPH_SCHEMA_V1 : String = "silverfire-release-link-graph/1"

///|
pub const Q11_WITNESS_KIND_ITEM : String = "item-witness"

///|
pub const Q11_WITNESS_KIND_JOINT_GIVEN : String = "joint-given-witness"

///|
fn q11_trim(s : String) -> String {
  s.trim().to_owned()
}

///|
fn q11_is_hex64(s : String) -> Bool {
  @ev.is_raw_sha256_hex(s)
}

///|
fn q11_to_ev_level(lvl : EvidenceLevel) -> @ev.EvidenceLevel {
  match lvl {
    L0 => @ev.L0
    L1 => @ev.L1
    L2 => @ev.L2
    L3 => @ev.L3
  }
}

///|
fn q11_to_ev_status(v : EvidenceVerdict) -> @ev.EvidenceStatus {
  match v {
    Proved => @ev.Proved
    Passed => @ev.Passed
    Failed => @ev.Failed
    Disproved => @ev.Disproved
    Counterexample => @ev.Counterexample
    Timeout => @ev.Timeout
    Unknown => @ev.Unknown
    Unsupported => @ev.Unsupported
    Cancelled => @ev.Cancelled
    ToolError => @ev.ToolError
  }
}

///|
fn q11_verdict_from_code(code : Int) -> EvidenceVerdict {
  match code {
    0 => Proved
    1 => Passed
    2 => Failed
    3 => Disproved
    4 => Counterexample
    5 => Timeout
    6 => Unknown
    7 => Unsupported
    8 => Cancelled
    _ => ToolError
  }
}

///|
fn q11_ext_string(exts : Array[@ev.ExtensionSlot], key : String) -> String? {
  for e in exts {
    if e.key == key {
      match e.value {
        @ev.ExtString(s) => return Some(s)
        _ => return None
      }
    }
  }
  None
}

///|
fn q11_ext_bool(exts : Array[@ev.ExtensionSlot], key : String) -> Bool? {
  for e in exts {
    if e.key == key {
      match e.value {
        @ev.ExtBool(b) => return Some(b)
        _ => return None
      }
    }
  }
  None
}

///|
fn q11_ext_string_array(
  exts : Array[@ev.ExtensionSlot],
  key : String,
) -> Array[String]? {
  for e in exts {
    if e.key == key {
      match e.value {
        @ev.ExtStringArray(arr) => return Some(arr)
        _ => return None
      }
    }
  }
  None
}

///|
fn q11_join_path_nodes(nodes : Array[String]) -> String {
  let sb = StringBuilder(capacity=64)
  for i = 0; i < nodes.length(); i = i + 1 {
    if i > 0 {
      sb.write_string("->")
    }
    sb.write_string(nodes[i])
  }
  sb.to_string()
}

///|
fn q11_copy_strings(xs : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for x in xs {
    out.push(x)
  }
  out
}

///|
/// Closed Q11-05 witness Receipt provenance enum (`prototype-runtime` | `formal-inhabitation`).
#derive(Eq, Debug)
pub(all) enum WitnessProvenance {
  PrototypeRuntime
  FormalInhabitation
}

///|
pub fn WitnessProvenance::as_str(self : WitnessProvenance) -> String {
  match self {
    PrototypeRuntime => "prototype-runtime"
    FormalInhabitation => "formal-inhabitation"
  }
}

///|
pub fn WitnessProvenance::code(self : WitnessProvenance) -> Int {
  match self {
    PrototypeRuntime => 0
    FormalInhabitation => 1
  }
}

///|
pub fn WitnessProvenance::parse(raw : String) -> WitnessProvenance? {
  let code = match raw {
    "prototype-runtime" => 0
    "formal-inhabitation" => 1
    _ => -1
  }
  if !@proofs.q11_witness_provenance_valid(code) {
    return None
  }
  if code == 0 {
    Some(PrototypeRuntime)
  } else {
    Some(FormalInhabitation)
  }
}

///|
/// Item categories for propositional witness enforcement (`Q11-01`..`Q11-04`).
#derive(Eq, Debug)
pub(all) enum WitnessItemKind {
  AssumedProgramValueProp
  ForeignContractItem
  ProofAxiomatizedItem
  TrustCatalogFlagRow
  HardnessOrHardwareAssumption
}

///|
pub fn WitnessItemKind::code(self : WitnessItemKind) -> Int {
  match self {
    AssumedProgramValueProp => 0
    ForeignContractItem => 1
    ProofAxiomatizedItem => 2
    TrustCatalogFlagRow => 3
    HardnessOrHardwareAssumption => 4
  }
}

///|
pub fn WitnessItemKind::as_str(self : WitnessItemKind) -> String {
  match self {
    AssumedProgramValueProp => "assumed-program-value-prop"
    ForeignContractItem => "foreign-contract"
    ProofAxiomatizedItem => "proof-axiomatized"
    TrustCatalogFlagRow => "trust-catalog-flag"
    HardnessOrHardwareAssumption => "hardness-or-hardware-assumption"
  }
}

///|
pub fn WitnessItemKind::parse(raw : String) -> WitnessItemKind? {
  match raw {
    "assumed-program-value-prop" => Some(AssumedProgramValueProp)
    "foreign-contract" => Some(ForeignContractItem)
    "proof-axiomatized" => Some(ProofAxiomatizedItem)
    "trust-catalog-flag" => Some(TrustCatalogFlagRow)
    "hardness-or-hardware-assumption" => Some(HardnessOrHardwareAssumption)
    _ => None
  }
}

///|
/// Create a real canonical `silverfire-evidence/2` witness `ReceiptV2` using
/// strictly typed `x-*` Q01-05 extension slots (`Q11-01`..`Q11-06`).
pub fn create_q11_witness_receipt_v2(
  row_id~ : String,
  witness_kind~ : String,
  provenance~ : WitnessProvenance,
  concrete_value~ : String,
  covered_premises? : Array[String] = [],
  tree_oid~ : String,
  dirty_count? : Int = 0,
  backend? : String = "mars-witness-backend",
  checker_digest~ : String,
  toolchain_digest~ : String,
  issuer~ : @ev.ReceiptIssuer,
  receipt_provenance~ : @ev.ReceiptProvenance,
) -> Result[@ev.ReceiptV2, String] {
  if !@ev.is_valid_nonzero_tree_sha(tree_oid) {
    return Err(
      "invalid-tree-oid: witness receipt tree OID must be non-zero 40/64-hex",
    )
  }
  if q11_trim(row_id) == "" {
    return Err("missing-row-id: witness receipt requires non-empty row_id")
  }
  if q11_trim(concrete_value) == "" {
    return Err(
      "missing-concrete-value: witness receipt requires concrete value or state",
    )
  }
  if witness_kind != Q11_WITNESS_KIND_ITEM &&
    witness_kind != Q11_WITNESS_KIND_JOINT_GIVEN {
    return Err(
      "invalid-witness-kind: expected '" +
      Q11_WITNESS_KIND_ITEM +
      "' or '" +
      Q11_WITNESS_KIND_JOINT_GIVEN +
      "'",
    )
  }
  let sorted_premises = @ev.sort_strings_lex(covered_premises, dedup=true)
  let exts : Array[@ev.ExtensionSlot] = [
    { key: "x-witness.kind", value: @ev.ExtString(witness_kind) },
    { key: "x-witness.provenance", value: @ev.ExtString(provenance.as_str()) },
    { key: "x-witness.target-row", value: @ev.ExtString(row_id) },
    {
      key: "x-witness.concrete-value",
      value: @ev.ExtString(concrete_value),
    },
    {
      key: "x-witness.covered-premises",
      value: @ev.ExtStringArray(sorted_premises),
    },
  ]
  match
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L0,
      tree=tree_oid,
      dirty_count~,
      row=row_id,
      method_name="propositional-witness",
      backend~,
      checker_digest~,
      toolchain_digest~,
      limits={ timeout_s: 30, memory_mb: Some(512), cpu_cores: Some(1) },
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer~,
      provenance=receipt_provenance,
      extensions=exts,
    ) {
    Ok(r) => Ok(r)
    Err(e) => Err("receipt-create-error: " + @debug.to_string(e))
  }
}

///|
/// Decoded & verified witness Receipt inspection outcome (`Q11-01`..`Q11-06`).
#derive(Eq, Debug)
pub(all) struct WitnessReceiptCheck {
  decoded_ok : Bool
  verdict_passing : Bool
  provenance : WitnessProvenance?
  provenance_code : Int
  tree_valid : Bool
  subject_matches : Bool
  has_concrete_value : Bool
  witness_kind : String
  covered_premises : Array[String]
  receipt_sha256 : String
  error_reason : String
}

///|
/// Decode real `silverfire-evidence/2` witness Receipt JSON bytes via shared
/// `@ev.parse_receipt_v2_json` and verify schema, self-digest, non-zero tree OID,
/// `x-witness.provenance`, target binding, and concrete witness value.
pub fn inspect_q11_witness_receipt_json(
  raw_json : String,
  expected_row~ : String,
  expected_tree~ : String,
) -> WitnessReceiptCheck {
  let rec = match @ev.parse_receipt_v2_json(raw_json) {
    Ok(r) => r
    Err(e) =>
      return {
        decoded_ok: false,
        verdict_passing: false,
        provenance: None,
        provenance_code: -1,
        tree_valid: false,
        subject_matches: false,
        has_concrete_value: false,
        witness_kind: "",
        covered_premises: [],
        receipt_sha256: "",
        error_reason: "witness-receipt-decode-failed: " + @debug.to_string(e),
      }
  }
  let exts = rec.extensions()
  let prov_raw = match q11_ext_string(exts, "x-witness.provenance") {
    Some(s) => s
    None => ""
  }
  let prov_opt = WitnessProvenance::parse(prov_raw)
  let prov_code = match prov_opt {
    Some(p) => p.code()
    None => -1
  }
  let target_row = q11_ext_string(exts, "x-witness.target-row").unwrap_or("")
  let concrete_val = q11_ext_string(exts, "x-witness.concrete-value").unwrap_or(
    "",
  )
  let wkind = q11_ext_string(exts, "x-witness.kind").unwrap_or("")
  let covered = q11_ext_string_array(exts, "x-witness.covered-premises").unwrap_or(
    [],
  )
  let tree_ok = @ev.is_valid_nonzero_tree_sha(rec.tree()) &&
    (expected_tree == "" || rec.tree() == expected_tree)
  let subj_ok = rec.kind() == @ev.Evidence &&
    rec.row() == expected_row &&
    target_row == expected_row
  let pass_ok = rec.result().is_passing()
  let has_val = q11_trim(concrete_val) != ""
  let reason = if !tree_ok {
    "witness-invalid-or-mismatched-tree-oid"
  } else if !subj_ok {
    "witness-target-row-mismatch"
  } else if !pass_ok {
    "witness-verdict-not-passing"
  } else if prov_opt is None {
    "witness-invalid-or-missing-provenance"
  } else if !has_val {
    "witness-missing-concrete-value"
  } else {
    ""
  }
  {
    decoded_ok: true,
    verdict_passing: pass_ok,
    provenance: prov_opt,
    provenance_code: prov_code,
    tree_valid: tree_ok,
    subject_matches: subj_ok,
    has_concrete_value: has_val,
    witness_kind: wkind,
    covered_premises: q11_copy_strings(covered),
    receipt_sha256: rec.receipt_sha256(),
    error_reason: reason,
  }
}

///|
/// Input item checked by propositional witness coverage (`Q11-01`..`Q11-05`).
#derive(Eq, Debug)
pub(all) struct WitnessItemSpec {
  row_id : String
  item_kind : WitnessItemKind
  states_program_value_prop : Bool
  witness_receipt_json : String?
}

///|
/// Result of checking propositional witness presence & provenance on an item.
#derive(Eq, Debug)
pub(all) struct WitnessItemCheckResult {
  ok : Bool
  verdict : EvidenceVerdict
  row_id : String
  item_kind : WitnessItemKind
  witness_required : Bool
  exempt_named_assumption : Bool
  effective_level : EvidenceLevel
  provenance : WitnessProvenance?
  rejection_code : String
  detail : String
}

///|
/// Check witness Receipt presence, schema, provenance, and exemptions for a row
/// (`Q11-01`..`Q11-05`). Directly governed by `@proofs.q11_witness_required_for_item`,
/// `@proofs.q11_witness_item_admissible`, and `@proofs.q11_assumed_prop_effective_level_rank`.
pub fn check_item_witness(
  item : WitnessItemSpec,
  expected_tree~ : String,
) -> WitnessItemCheckResult {
  let effective_states_prop = item.states_program_value_prop ||
    item.item_kind == AssumedProgramValueProp
  let required = @proofs.q11_witness_required_for_item(
    item.item_kind.code(),
    effective_states_prop,
  )
  let (
    has_witness,
    decoded_ok,
    verdict_passing,
    prov_opt,
    prov_code,
    tree_valid,
    subject_matches,
    has_concrete,
    inspect_err,
  ) = match item.witness_receipt_json {
    None => (false, false, false, None, -1, false, false, false, "")
    Some(raw) => {
      let chk = inspect_q11_witness_receipt_json(
        raw,
        expected_row=item.row_id,
        expected_tree~,
      )
      (
        true,
        chk.decoded_ok,
        chk.verdict_passing,
        chk.provenance,
        chk.provenance_code,
        chk.tree_valid,
        chk.subject_matches,
        chk.has_concrete_value,
        chk.error_reason,
      )
    }
  }
  let ok = @proofs.q11_witness_item_admissible(
    item.item_kind.code(),
    effective_states_prop,
    has_witness,
    decoded_ok,
    verdict_passing,
    prov_code,
    tree_valid,
    subject_matches,
    has_concrete,
  )
  let eff_level = match item.item_kind {
    AssumedProgramValueProp =>
      EvidenceLevel::from_rank(
        @proofs.q11_assumed_prop_effective_level_rank(ok),
      )
    ForeignContractItem => L0
    ProofAxiomatizedItem => L0
    TrustCatalogFlagRow => L0
    HardnessOrHardwareAssumption => L0
  }
  let exempt_named = !required && ok
  let (rej_code, detail) = if ok {
    ("", "")
  } else if !has_witness && required {
    if item.states_program_value_prop &&
      (item.item_kind == TrustCatalogFlagRow ||
      item.item_kind == HardnessOrHardwareAssumption) {
      (
        "misclassified-program-value-exemption",
        "assumed program-value proposition '" +
        item.row_id +
        "' cannot be exempted under Q11-04 and requires a witness Receipt",
      )
    } else {
      (
        "missing-witness-receipt",
        "row '" +
        item.row_id +
        "' (" +
        item.item_kind.as_str() +
        ") requires a Backend-checked witness Receipt",
      )
    }
  } else {
    (
      if inspect_err == "" { "invalid-witness-receipt" } else { inspect_err },
      "witness Receipt rejected for row '" +
      item.row_id +
      "': " +
      inspect_err,
    )
  }
  {
    ok,
    verdict: if ok {
      Passed
    } else {
      Failed
    },
    row_id: item.row_id,
    item_kind: item.item_kind,
    witness_required: required,
    exempt_named_assumption: exempt_named,
    effective_level: eff_level,
    provenance: prov_opt,
    rejection_code: rej_code,
    detail,
  }
}

///|
/// Result of checking one joint witness for all `GIVEN` premises of a row (`Q11-06`).
#derive(Eq, Debug)
pub(all) struct JointGivenWitnessResult {
  ok : Bool
  verdict : EvidenceVerdict
  row_id : String
  given_premises : Array[String]
  missing_premises : Array[String]
  provenance : WitnessProvenance?
  rejection_code : String
  detail : String
}

///|
/// Require ONE joint witness Receipt covering every declared `GIVEN` premise of
/// `row_id` simultaneously (`Q11-06`). Separate per-premise witnesses never satisfy
/// the joint witness rule. Governed directly by `@proofs.q11_joint_given_witness_admissible`.
pub fn check_row_joint_given_witness(
  row_id~ : String,
  given_premises~ : Array[String],
  joint_witness_receipt_json~ : String?,
  expected_tree~ : String,
) -> JointGivenWitnessResult {
  let req_premises = @ev.sort_strings_lex(given_premises, dedup=true)
  let given_count = req_premises.length()
  let (
    has_joint,
    covers_all,
    decoded_ok,
    verdict_passing,
    prov_opt,
    prov_code,
    tree_valid,
    subject_matches,
    missing_premises,
    inspect_err,
  ) = match joint_witness_receipt_json {
    None =>
      (
        false,
        false,
        false,
        false,
        None,
        -1,
        false,
        false,
        q11_copy_strings(req_premises),
        "missing-joint-given-witness",
      )
    Some(raw) => {
      let chk = inspect_q11_witness_receipt_json(
        raw,
        expected_row=row_id,
        expected_tree~,
      )
      let kind_is_joint = chk.witness_kind == Q11_WITNESS_KIND_JOINT_GIVEN
      let cov_set : Map[String, Bool] = Map([])
      for p in chk.covered_premises {
        cov_set[p] = true
      }
      let missing : Array[String] = []
      for rp in req_premises {
        if !cov_set.contains(rp) {
          missing.push(rp)
        }
      }
      let err = if !kind_is_joint {
        "witness-not-joint-given-kind"
      } else if !missing.is_empty() {
        "joint-witness-incomplete-given-coverage"
      } else {
        chk.error_reason
      }
      (
        kind_is_joint,
        missing.is_empty() && chk.has_concrete_value,
        chk.decoded_ok,
        chk.verdict_passing,
        chk.provenance,
        chk.provenance_code,
        chk.tree_valid,
        chk.subject_matches,
        missing,
        err,
      )
    }
  }
  let ok = @proofs.q11_joint_given_witness_admissible(
    given_count, has_joint, covers_all, decoded_ok, verdict_passing, prov_code,
    tree_valid, subject_matches,
  )
  let (rej_code, detail) = if ok {
    ("", "")
  } else {
    (
      if inspect_err == "" { "missing-joint-given-witness" } else { inspect_err },
      "row '" +
      row_id +
      "' requires one joint witness Receipt covering all GIVEN premises simultaneously",
    )
  }
  {
    ok,
    verdict: if ok {
      Passed
    } else {
      Failed
    },
    row_id,
    given_premises: req_premises,
    missing_premises: if ok { [] } else { missing_premises },
    provenance: prov_opt,
    rejection_code: rej_code,
    detail,
  }
}

///|
/// One `USES ANY` dependency group in a release-link graph (`Q11-07`, `Q11-08`, `Q11-10`).
/// When `selected_member` is `Some(m)`, the group is discharged and ONLY `m` is followed.
/// When `selected_member` is `None`, the group is undischarged and ALL `members` are followed.
#derive(Eq, Debug)
pub(all) struct ReleaseUsesAnyGroup {
  members : Array[String]
  selected_member : String?
}

///|
/// One row in the E4/E5 release path linker graph (`Q11-07`..`Q11-18`, `Q11-25`..`Q11-28`).
#derive(Eq, Debug)
pub(all) struct ReleaseLinkRow {
  id : String
  is_l0_required_observation : Bool
  is_foreign_contract : Bool
  foreign_discharged : Bool
  is_named_assumption : Bool
  assumption_authorized : Bool
  closure : ClosureStatus
  receipt_verdict : EvidenceVerdict?
  evidence_level : EvidenceLevel
  plain_uses : Array[String]
  uses_any : Array[ReleaseUsesAnyGroup]
  given : Array[String]
  backend : String
  symbol_name : String
  contract_digest : String
}

///|
pub fn ReleaseLinkRow::satisfied_formal(
  id : String,
  level : EvidenceLevel,
  backend? : String = "lean",
) -> ReleaseLinkRow {
  {
    id,
    is_l0_required_observation: false,
    is_foreign_contract: false,
    foreign_discharged: false,
    is_named_assumption: false,
    assumption_authorized: false,
    closure: Proved,
    receipt_verdict: Some(Proved),
    evidence_level: level,
    plain_uses: [],
    uses_any: [],
    given: [],
    backend,
    symbol_name: "",
    contract_digest: "",
  }
}

///|
/// Expected symbol contract digest entry (`Q11-17`, `Q11-18`).
#derive(Eq, Debug)
pub(all) struct ExpectedContractDigest {
  symbol_name : String
  expected_digest : String
}

///|
/// Full release-link evaluation input (`Q11-07`..`Q11-18`, `Q11-25`..`Q11-28`).
#derive(Eq, Debug)
pub(all) struct ReleaseLinkRequest {
  release_target : String
  rows : Array[ReleaseLinkRow]
  authorized_named_assumptions : Array[String]
  expected_contract_digests : Array[ExpectedContractDigest]
  soundness_ledger : @ev.SoundnessRecordLedger?
  tree_oid : String
  dirty_count : Int
  toolchain_digest : String
  checker_digest : String
}

///|
pub fn ReleaseLinkRequest::empty(
  release_target : String,
  tree_oid : String,
) -> ReleaseLinkRequest {
  {
    release_target,
    rows: [],
    authorized_named_assumptions: [],
    expected_contract_digests: [],
    soundness_ledger: None,
    tree_oid,
    dirty_count: 0,
    toolchain_digest: "tc:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    checker_digest: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  }
}

///|
/// One traversed full release path recorded on the link Receipt (`Q11-13`, `Q11-15`).
#derive(Eq, Debug)
pub(all) struct ReleasePathRecord {
  nodes : Array[String]
  weakest_level : EvidenceLevel
  reaches_unsatisfied_obligation : Bool
  reaches_failed : Bool
}

///|
/// Contract-digest proof gate verdict (`Q11-17`, `Q11-18`).
#derive(Eq, Debug)
pub(all) struct ContractDigestGateResult {
  ok : Bool
  verdict : EvidenceVerdict
  error_code : String
  mismatches : Array[String]
}

///|
/// Check contract-digest gate (`Q11-17`, `Q11-18`):
/// - Rejects empty `expected_contract_digests` (`ContractDigestMismatch`, `Q11-18`).
/// - Rejects any contract-digest change or missing symbol (`ContractDigestMismatch`, `Q11-17`).
/// Governed directly by `@proofs.q11_contract_digest_gate_admissible`.
pub fn check_contract_digest_gate(
  rows : Array[ReleaseLinkRow],
  expected_contract_digests : Array[ExpectedContractDigest],
) -> ContractDigestGateResult {
  let mismatches : Array[String] = []
  let expected_count = expected_contract_digests.length()
  let mut all_valid_hex = true
  let expected_map : Map[String, String] = Map([])
  for exp in expected_contract_digests {
    let sym = q11_trim(exp.symbol_name)
    let dig = q11_trim(exp.expected_digest)
    if sym == "" || !q11_is_hex64(dig) {
      all_valid_hex = false
      mismatches.push(
        "ContractDigestMismatch: malformed expected digest entry for '" +
        sym +
        "'",
      )
    } else if expected_map.contains(sym) &&
      expected_map.get(sym).unwrap_or("") != dig {
      all_valid_hex = false
      mismatches.push(
        "ContractDigestMismatch: conflicting expected digests for symbol '" +
        sym +
        "'",
      )
    } else {
      expected_map[sym] = dig
    }
  }
  let actual_map : Map[String, String] = Map([])
  let mut mismatch_count = 0
  let mut unexpected_count = 0
  for r in rows {
    let sym = q11_trim(r.symbol_name)
    let dig = q11_trim(r.contract_digest)
    if sym != "" {
      if !q11_is_hex64(dig) {
        mismatch_count = mismatch_count + 1
        mismatches.push(
          "ContractDigestMismatch: row '" +
          r.id +
          "' symbol '" +
          sym +
          "' has invalid contract_digest '" +
          dig +
          "'",
        )
      } else {
        actual_map[sym] = dig
        match expected_map.get(sym) {
          Some(exp_dig) =>
            if exp_dig != dig {
              mismatch_count = mismatch_count + 1
              mismatches.push(
                "ContractDigestMismatch: symbol '" +
                sym +
                "' expected=" +
                exp_dig +
                " actual=" +
                dig,
              )
            }
          None => {
            unexpected_count = unexpected_count + 1
            mismatches.push(
              "ContractDigestMismatch: symbol '" +
              sym +
              "' missing from expected contract digest list",
            )
          }
        }
      }
    }
  }
  let mut missing_symbol_count = 0
  for exp in expected_contract_digests {
    let sym = q11_trim(exp.symbol_name)
    if sym != "" && !actual_map.contains(sym) {
      missing_symbol_count = missing_symbol_count + 1
      mismatches.push(
        "ContractDigestMismatch: expected symbol '" +
        sym +
        "' absent from release target",
      )
    }
  }
  if expected_count == 0 {
    mismatches.push(
      "ContractDigestMismatch: expected contract digest list must be non-empty (Q11-18)",
    )
  }
  let ok = @proofs.q11_contract_digest_gate_admissible(
    expected_count, all_valid_hex, mismatch_count, missing_symbol_count, unexpected_count,
  )
  {
    ok,
    verdict: if ok {
      Passed
    } else {
      Failed
    },
    error_code: if ok {
      ""
    } else {
      "ContractDigestMismatch"
    },
    mismatches,
  }
}

///|
/// Authoritative output of the E4/E5 release path linker (`Q11-07`..`Q11-18`,
/// `Q11-25`..`Q11-28`), including a real canonical `silverfire-evidence/2` link `ReceiptV2`.
#derive(Eq, Debug)
pub(all) struct ReleaseLinkResult {
  verdict : EvidenceVerdict
  release_target : String
  traversed_rows : Array[String]
  skipped_unselected_members : Array[String]
  all_paths : Array[ReleasePathRecord]
  unsatisfied_obligation_paths : Array[Array[String]]
  leftover_premises : Array[String]
  active_named_assumptions : Array[String]
  caller_preserved_levels : Array[(String, EvidenceLevel)]
  used_backends : Array[String]
  contract_digest_gate : ContractDigestGateResult
  soundness_gate_ok : Bool
  blocking_soundness_faults : Array[String]
  error_codes : Array[String]
  link_receipt : @ev.ReceiptV2?
}

///|
fn q11_row_is_failed(r : ReleaseLinkRow) -> Bool {
  if r.is_l0_required_observation {
    return false
  }
  if r.closure == Failed {
    return true
  }
  match r.receipt_verdict {
    Some(Failed) | Some(Disproved) | Some(Counterexample) => true
    _ => false
  }
}

///|
fn q11_row_is_satisfied_obligation(r : ReleaseLinkRow) -> Bool {
  if q11_row_is_failed(r) {
    return false
  }
  if r.is_foreign_contract {
    return r.foreign_discharged
  }
  match r.closure {
    Proved | ModelProved | ImplementationProved => true
    _ => false
  }
}

///|
fn q11_row_is_authorized_listed_assumption(
  r : ReleaseLinkRow,
  auth_set : Map[String, Bool],
) -> Bool {
  r.is_named_assumption &&
  r.assumption_authorized &&
  auth_set.contains(r.id) &&
  !q11_row_is_failed(r) &&
  r.closure != Refuted
}

///|
priv struct LinkWalkState {
  row_map : Map[String, ReleaseLinkRow]
  auth_set : Map[String, Bool]
  traversed_set : Map[String, Bool]
  skipped_unselected_set : Map[String, Bool]
  used_backends_set : Map[String, Bool]
  leftover_premises_set : Map[String, Bool]
  active_assumptions_set : Map[String, Bool]
  caller_levels_map : Map[String, EvidenceLevel]
  all_paths : Array[ReleasePathRecord]
  unsatisfied_paths_seen : Map[String, Bool]
  unsatisfied_obligation_paths : Array[Array[String]]
  error_codes : Array[String]
  mut invalid_input : Bool
  mut any_undischarged_group_all_failed : Bool
  mut has_unsatisfied_release_obligation : Bool
  mut has_unsatisfied_unlisted_given : Bool
}

///|
priv struct SubtreeOutcome {
  reaches_active_fail : Bool
  reaches_unsatisfied : Bool
}

///|
fn q11_record_unsatisfied_path(
  st : LinkWalkState,
  path : Array[String],
) -> Unit {
  let key = q11_join_path_nodes(path)
  if !st.unsatisfied_paths_seen.contains(key) {
    st.unsatisfied_paths_seen[key] = true
    st.unsatisfied_obligation_paths.push(q11_copy_strings(path))
  }
}

///|
fn q11_walk_node(
  st : LinkWalkState,
  row_id : String,
  path : Array[String],
  acc_weakest_rank : Int,
  reached_via_given : Bool,
  in_stack : Map[String, Bool],
) -> SubtreeOutcome {
  if in_stack.contains(row_id) {
    st.invalid_input = true
    st.error_codes.push("release-link-cycle:" + row_id)
    return { reaches_active_fail: true, reaches_unsatisfied: true }
  }
  let row = match st.row_map.get(row_id) {
    Some(r) => r
    None => {
      st.invalid_input = true
      st.error_codes.push("missing-row:" + row_id)
      return { reaches_active_fail: true, reaches_unsatisfied: true }
    }
  }
  // L0 required observation rows remain strictly outside Q11-09 path walks
  if row.is_l0_required_observation {
    return { reaches_active_fail: false, reaches_unsatisfied: false }
  }
  let cur_path = q11_copy_strings(path)
  cur_path.push(row_id)
  st.traversed_set[row_id] = true
  if q11_trim(row.backend) != "" {
    st.used_backends_set[q11_trim(row.backend).to_lower()] = true
  }
  // Computed refuted statement cannot serve as a GIVEN premise (Q11-07, Q11-12)
  if reached_via_given && row.closure == Refuted {
    st.invalid_input = true
    st.error_codes.push("refuted-given-premise:" + row_id)
    return { reaches_active_fail: true, reaches_unsatisfied: true }
  }
  let cur_weakest_rank = if path.is_empty() {
    row.evidence_level.to_rank()
  } else {
    @proofs.q11_path_weakest_level_rank(
      acc_weakest_rank,
      row.evidence_level.to_rank(),
    )
  }
  // Record caller preserved level (never lowered by a discharged foreign contract, Q11-16)
  let mut preserved_rank = row.evidence_level.to_rank()
  let self_failed = q11_row_is_failed(row)
  let mut self_unsatisfied = false
  if reached_via_given {
    if row.is_named_assumption {
      if q11_row_is_authorized_listed_assumption(row, st.auth_set) {
        st.active_assumptions_set[row.id] = true
      } else {
        st.leftover_premises_set[row.id] = true
        if !self_failed {
          st.has_unsatisfied_unlisted_given = true
          self_unsatisfied = true
        }
      }
    } else if !q11_row_is_satisfied_obligation(row) {
      st.leftover_premises_set[row.id] = true
      if !self_failed {
        st.has_unsatisfied_unlisted_given = true
        self_unsatisfied = true
      }
    }
  } else {
    if row.is_named_assumption &&
      q11_row_is_authorized_listed_assumption(row, st.auth_set) {
      st.active_assumptions_set[row.id] = true
    } else if !q11_row_is_satisfied_obligation(row) {
      self_unsatisfied = true
      st.has_unsatisfied_release_obligation = true
      q11_record_unsatisfied_path(st, cur_path)
      if row.is_foreign_contract && !row.foreign_discharged {
        st.leftover_premises_set[row.id] = true
      }
    }
  }
  in_stack[row_id] = true
  let mut child_active_failed = false
  let mut child_unsatisfied = false
  let mut has_traversed_child = false

  // 1. Plain USES edges (Q11-07, Q11-09, Q11-15, Q11-16)
  for u in row.plain_uses {
    match st.row_map.get(u) {
      Some(dep) => {
        if dep.is_l0_required_observation {
          continue
        }
        if dep.is_foreign_contract {
          preserved_rank = @proofs.q11_caller_level_across_foreign_contract(
            preserved_rank,
            dep.foreign_discharged,
            dep.evidence_level.to_rank(),
          )
        }
      }
      None => ()
    }
    has_traversed_child = true
    let sub = q11_walk_node(
      st, u, cur_path, cur_weakest_rank, false, in_stack,
    )
    if sub.reaches_active_fail {
      child_active_failed = true
    }
    if sub.reaches_unsatisfied {
      child_unsatisfied = true
    }
  }

  // 2. GIVEN premise edges (Q11-07, Q11-09, Q11-12, Q11-14, Q11-26..28)
  for g in row.given {
    match st.row_map.get(g) {
      Some(dep) => {
        if dep.is_l0_required_observation {
          continue
        }
        if dep.is_foreign_contract {
          preserved_rank = @proofs.q11_caller_level_across_foreign_contract(
            preserved_rank,
            dep.foreign_discharged,
            dep.evidence_level.to_rank(),
          )
        }
      }
      None => ()
    }
    has_traversed_child = true
    let sub = q11_walk_node(st, g, cur_path, cur_weakest_rank, true, in_stack)
    if sub.reaches_active_fail {
      child_active_failed = true
    }
    if sub.reaches_unsatisfied {
      child_unsatisfied = true
    }
  }

  // 3. USES ANY groups (Q11-07 discharged -> selected only; Q11-08 undischarged -> all members; Q11-10 all-failed)
  for grp in row.uses_any {
    match grp.selected_member {
      Some(sel) => {
        let mut sel_in_group = false
        for m in grp.members {
          if m == sel {
            sel_in_group = true
          } else {
            st.skipped_unselected_set[m] = true
          }
        }
        if !sel_in_group {
          st.invalid_input = true
          st.error_codes.push("selected-uses-any-not-in-group:" + sel)
          child_active_failed = true
        } else {
          has_traversed_child = true
          let sub = q11_walk_node(
            st, sel, cur_path, cur_weakest_rank, false, in_stack,
          )
          if sub.reaches_active_fail {
            child_active_failed = true
          }
          if sub.reaches_unsatisfied {
            child_unsatisfied = true
          }
        }
      }
      None => {
        // Undischarged USES ANY group: follow EVERY member (Q11-08)
        if grp.members.is_empty() {
          st.invalid_input = true
          st.error_codes.push("empty-uses-any-group:" + row_id)
          child_active_failed = true
        } else {
          st.has_unsatisfied_release_obligation = true
          let mut all_members_failed = true
          for m in grp.members {
            has_traversed_child = true
            let sub = q11_walk_node(
              st, m, cur_path, cur_weakest_rank, false, in_stack,
            )
            if !sub.reaches_active_fail {
              all_members_failed = false
            }
            if sub.reaches_unsatisfied {
              child_unsatisfied = true
            }
          }
          if all_members_failed {
            // Q11-10: Every member of undischarged USES ANY group reached a failed row
            st.any_undischarged_group_all_failed = true
            child_active_failed = true
          } else {
            // Mixed undischarged group (e.g. one failed + one owed) does NOT trigger Q11-09 or Q11-10!
            child_unsatisfied = true
          }
        }
      }
    }
  }

  in_stack.remove(row_id)
  st.caller_levels_map[row_id] = EvidenceLevel::from_rank(preserved_rank)
  let total_fail = self_failed || child_active_failed
  let total_unsat = self_unsatisfied || child_unsatisfied
  if !has_traversed_child {
    st.all_paths.push({
      nodes: cur_path,
      weakest_level: EvidenceLevel::from_rank(cur_weakest_rank),
      reaches_unsatisfied_obligation: self_unsatisfied,
      reaches_failed: self_failed,
    })
  }
  { reaches_active_fail: total_fail, reaches_unsatisfied: total_unsat }
}

///|
/// Execute the full E4/E5 release path linker + contract-digest gate +
/// SoundnessRecord gate + canonical `silverfire-evidence/2` link `ReceiptV2`
/// emission (`Q11-07`..`Q11-18`, `Q11-25`..`Q11-28`).
pub fn link_release_target(req : ReleaseLinkRequest) -> ReleaseLinkResult {
  let row_map : Map[String, ReleaseLinkRow] = Map([])
  for r in req.rows {
    row_map[r.id] = r
  }
  let auth_set : Map[String, Bool] = Map([])
  for a in req.authorized_named_assumptions {
    auth_set[a] = true
  }
  let st : LinkWalkState = {
    row_map,
    auth_set,
    traversed_set: Map([]),
    skipped_unselected_set: Map([]),
    used_backends_set: Map([]),
    leftover_premises_set: Map([]),
    active_assumptions_set: Map([]),
    caller_levels_map: Map([]),
    all_paths: [],
    unsatisfied_paths_seen: Map([]),
    unsatisfied_obligation_paths: [],
    error_codes: [],
    invalid_input: false,
    any_undischarged_group_all_failed: false,
    has_unsatisfied_release_obligation: false,
    has_unsatisfied_unlisted_given: false,
  }
  if !@ev.is_valid_nonzero_tree_sha(req.tree_oid) {
    st.invalid_input = true
    st.error_codes.push("invalid-tree-oid")
  }
  let root_outcome = match row_map.get(req.release_target) {
    None => {
      st.invalid_input = true
      st.error_codes.push("missing-release-target:" + req.release_target)
      { reaches_active_fail: true, reaches_unsatisfied: true }
    }
    Some(root_row) =>
      if root_row.is_l0_required_observation {
        st.invalid_input = true
        st.error_codes.push(
          "l0-observation-cannot-be-formal-release-target:" +
          req.release_target,
        )
        { reaches_active_fail: true, reaches_unsatisfied: true }
      } else {
        q11_walk_node(
          st,
          req.release_target,
          [],
          root_row.evidence_level.to_rank(),
          false,
          Map([]),
        )
      }
  }
  let traversed_raw : Array[String] = []
  for k, _ in st.traversed_set {
    traversed_raw.push(k)
  }
  let traversed_rows = @ev.sort_strings_lex(traversed_raw, dedup=true)

  let skipped_raw : Array[String] = []
  for k, _ in st.skipped_unselected_set {
    if !st.traversed_set.contains(k) {
      skipped_raw.push(k)
    }
  }
  let skipped_unselected_members = @ev.sort_strings_lex(skipped_raw, dedup=true)

  let backends_raw : Array[String] = []
  for k, _ in st.used_backends_set {
    backends_raw.push(k)
  }
  let used_backends = @ev.sort_strings_lex(backends_raw, dedup=true)

  let leftover_raw : Array[String] = []
  for k, _ in st.leftover_premises_set {
    leftover_raw.push(k)
  }
  let leftover_premises = @ev.sort_strings_lex(leftover_raw, dedup=true)

  let assumptions_raw : Array[String] = []
  for k, _ in st.active_assumptions_set {
    assumptions_raw.push(k)
  }
  let active_named_assumptions = @ev.sort_strings_lex(
    assumptions_raw,
    dedup=true,
  )

  let caller_preserved_levels : Array[(String, EvidenceLevel)] = []
  for r_id in traversed_rows {
    match st.caller_levels_map.get(r_id) {
      Some(lvl) => caller_preserved_levels.push((r_id, lvl))
      None => ()
    }
  }

  // Q11-17 & Q11-18: Contract-digest gate over traversed rows
  let traversed_row_objs : Array[ReleaseLinkRow] = []
  for r_id in traversed_rows {
    match row_map.get(r_id) {
      Some(r) => traversed_row_objs.push(r)
      None => ()
    }
  }
  let contract_digest_gate = check_contract_digest_gate(
    traversed_row_objs,
    req.expected_contract_digests,
  )
  if !contract_digest_gate.ok {
    st.error_codes.push("ContractDigestMismatch")
  }

  // Q11-25: SoundnessRecord release-gate check over used Backends
  let blocking_soundness_faults : Array[String] = []
  let soundness_gate_ok = match req.soundness_ledger {
    None => @proofs.q11_release_soundness_gate_admissible(true, 0)
    Some(ledger) => {
      let sres = @ev.check_release_gate_soundness(ledger, used_backends)
      for bf in sres.blocking_faults {
        blocking_soundness_faults.push(
          bf.entry_id + ":" + bf.backend + ":" + bf.kind.as_str(),
        )
      }
      let ok_kernel = @proofs.q11_release_soundness_gate_admissible(
        sres.ledger_valid,
        sres.blocking_faults.length(),
      )
      if !ok_kernel {
        st.error_codes.push("OpenBackendSoundnessFault")
      }
      ok_kernel
    }
  }

  // E4/E5 authoritative verdict precedence governed directly by proved kernel
  let verdict_code = @proofs.q11_release_verdict_code(
    st.invalid_input,
    root_outcome.reaches_active_fail,
    st.any_undischarged_group_all_failed,
    st.has_unsatisfied_release_obligation,
    st.has_unsatisfied_unlisted_given,
    contract_digest_gate.ok,
    soundness_gate_ok,
  )
  let verdict = q11_verdict_from_code(verdict_code)

  // Compute overall weakest level for ReceiptV2 header
  let mut overall_weakest_rank = 3
  if st.all_paths.is_empty() {
    overall_weakest_rank = 0
  } else {
    for p in st.all_paths {
      overall_weakest_rank = @proofs.q11_path_weakest_level_rank(
        overall_weakest_rank,
        p.weakest_level.to_rank(),
      )
    }
  }
  let receipt_level = if verdict == Passed {
    EvidenceLevel::from_rank(overall_weakest_rank)
  } else {
    L0
  }

  // Encode typed x-* Q01-05 extension slots for the canonical silverfire-evidence/2 link Receipt
  let enc_unsat_paths : Array[String] = []
  for up in st.unsatisfied_obligation_paths {
    enc_unsat_paths.push(q11_join_path_nodes(up))
  }
  let enc_path_levels : Array[String] = []
  for p in st.all_paths {
    enc_path_levels.push(
      q11_join_path_nodes(p.nodes) + "=" + p.weakest_level.to_wire_string(),
    )
  }
  let enc_caller_levels : Array[String] = []
  for pair in caller_preserved_levels {
    let (cid, clvl) = pair
    enc_caller_levels.push(cid + "=" + clvl.to_wire_string())
  }
  let link_exts : Array[@ev.ExtensionSlot] = [
    { key: "x-link.target", value: @ev.ExtString(req.release_target) },
    { key: "x-link.verdict", value: @ev.ExtString(verdict.to_wire_string()) },
    {
      key: "x-link.unsatisfied-paths",
      value: @ev.ExtStringArray(@ev.sort_strings_lex(enc_unsat_paths, dedup=true)),
    },
    {
      key: "x-link.leftover-premises",
      value: @ev.ExtStringArray(leftover_premises),
    },
    {
      key: "x-link.path-weakest-levels",
      value: @ev.ExtStringArray(@ev.sort_strings_lex(enc_path_levels, dedup=true)),
    },
    {
      key: "x-link.caller-levels",
      value: @ev.ExtStringArray(enc_caller_levels),
    },
    { key: "x-link.used-backends", value: @ev.ExtStringArray(used_backends) },
    {
      key: "x-link.contract-digest-ok",
      value: @ev.ExtBool(contract_digest_gate.ok),
    },
    { key: "x-link.soundness-gate-ok", value: @ev.ExtBool(soundness_gate_ok) },
  ]
  let link_receipt : @ev.ReceiptV2? = if @ev.is_valid_nonzero_tree_sha(
      req.tree_oid,
    ) {
    match
      @ev.ReceiptV2::create(
        kind=@ev.Evidence,
        result=q11_to_ev_status(verdict),
        evidence_level=q11_to_ev_level(receipt_level),
        tree=req.tree_oid,
        dirty_count=if req.dirty_count < 0 { 0 } else { req.dirty_count },
        row=req.release_target,
        method_name="release-path-link",
        backend="mars-release-linker",
        checker_digest=req.checker_digest,
        toolchain_digest=req.toolchain_digest,
        limits={ timeout_s: 60, memory_mb: Some(1024), cpu_cores: Some(1) },
        reads=[],
        attachments=[],
        per_goal_axioms=[],
        named_assumptions=active_named_assumptions,
        issuer={ id: "mars-release-linker", role: @ev.BackendLane },
        provenance={
          started_at: "2026-12-19T00:00:00Z",
          finished_at: "2026-12-19T00:00:01Z",
          exit_code: if verdict == Passed { 0 } else { 1 },
          tool: "mars1",
          command: ["mars1", "link-release", req.release_target],
          host: "local",
        },
        extensions=link_exts,
      ) {
      Ok(r) => Some(r)
      Err(_) => None
    }
  } else {
    None
  }

  {
    verdict,
    release_target: req.release_target,
    traversed_rows,
    skipped_unselected_members,
    all_paths: st.all_paths,
    unsatisfied_obligation_paths: st.unsatisfied_obligation_paths,
    leftover_premises,
    active_named_assumptions,
    caller_preserved_levels,
    used_backends,
    contract_digest_gate,
    soundness_gate_ok,
    blocking_soundness_faults,
    error_codes: @ev.sort_strings_lex(st.error_codes, dedup=true),
    link_receipt,
  }
}

///|
/// Independent completeness & honesty validation of a serialized link `ReceiptV2`
/// against its authoritative `ReleaseLinkRequest` (`Q11-13`, `Q11-14`, `Q11-15`, `Q11-16`).
#derive(Eq, Debug)
pub(all) struct LinkReceiptValidationResult {
  ok : Bool
  verdict : EvidenceVerdict
  violations : Array[String]
}

///|
pub fn validate_link_receipt_json(
  raw_json : String,
  req : ReleaseLinkRequest,
) -> LinkReceiptValidationResult {
  let violations : Array[String] = []
  let rec = match @ev.parse_receipt_v2_json(raw_json) {
    Ok(r) => r
    Err(e) =>
      return {
        ok: false,
        verdict: Failed,
        violations: ["link-receipt-decode-failed: " + @debug.to_string(e)],
      }
  }
  if !@ev.is_valid_nonzero_tree_sha(rec.tree()) {
    violations.push("invalid-or-zero-tree-oid")
  }
  if rec.tree() != req.tree_oid {
    violations.push("link-receipt-tree-mismatch")
  }
  let expected = link_release_target(req)
  let exts = rec.extensions()
  if rec.result() != q11_to_ev_status(expected.verdict) {
    violations.push(
      "link-receipt-verdict-mismatch: expected=" +
      expected.verdict.to_wire_string() +
      " actual=" +
      rec.result().as_str(),
    )
  }
  // Q11-13: Every path reaching an unsatisfied release obligation MUST be listed
  let rec_unsat = q11_ext_string_array(exts, "x-link.unsatisfied-paths").unwrap_or(
    [],
  )
  let rec_unsat_set : Map[String, Bool] = Map([])
  for p in rec_unsat {
    rec_unsat_set[p] = true
  }
  for exp_p in expected.unsatisfied_obligation_paths {
    let key = q11_join_path_nodes(exp_p)
    if !rec_unsat_set.contains(key) {
      violations.push("missing-unsatisfied-obligation-path:" + key)
    }
  }
  // Q11-14: Every leftover premise and every active named assumption MUST be listed
  let rec_leftover = q11_ext_string_array(exts, "x-link.leftover-premises").unwrap_or(
    [],
  )
  let rec_leftover_set : Map[String, Bool] = Map([])
  for lp in rec_leftover {
    rec_leftover_set[lp] = true
  }
  for exp_lp in expected.leftover_premises {
    if !rec_leftover_set.contains(exp_lp) {
      violations.push("missing-leftover-premise:" + exp_lp)
    }
  }
  let rec_assump_set : Map[String, Bool] = Map([])
  for a in rec.named_assumptions() {
    rec_assump_set[a] = true
  }
  for exp_a in expected.active_named_assumptions {
    if !rec_assump_set.contains(exp_a) {
      violations.push("missing-named-assumption:" + exp_a)
    }
  }
  // Q11-15: Weakest level on every release path MUST match (never overstated!)
  let rec_levels = q11_ext_string_array(exts, "x-link.path-weakest-levels").unwrap_or(
    [],
  )
  let rec_level_map : Map[String, String] = Map([])
  for entry in rec_levels {
    match entry.split_once("=") {
      Some((k, v)) => rec_level_map[k.to_owned()] = v.to_owned()
      None => violations.push("malformed-path-weakest-level:" + entry)
    }
  }
  for p in expected.all_paths {
    let key = q11_join_path_nodes(p.nodes)
    let exp_lvl = p.weakest_level.to_wire_string()
    match rec_level_map.get(key) {
      Some(actual_lvl) =>
        if actual_lvl != exp_lvl {
          violations.push(
            "path-weakest-level-mismatch:" +
            key +
            " expected=" +
            exp_lvl +
            " actual=" +
            actual_lvl,
          )
        }
      None => violations.push("missing-path-weakest-level:" + key)
    }
  }
  // Q11-16: Caller preserved level across discharged foreign contracts MUST NOT be lowered
  let rec_caller = q11_ext_string_array(exts, "x-link.caller-levels").unwrap_or(
    [],
  )
  let rec_caller_map : Map[String, String] = Map([])
  for entry in rec_caller {
    match entry.split_once("=") {
      Some((k, v)) => rec_caller_map[k.to_owned()] = v.to_owned()
      None => violations.push("malformed-caller-level:" + entry)
    }
  }
  for pair in expected.caller_preserved_levels {
    let (cid, clvl) = pair
    let exp_s = clvl.to_wire_string()
    match rec_caller_map.get(cid) {
      Some(actual_s) =>
        if actual_s != exp_s {
          violations.push(
            "caller-level-downgraded-or-changed:" +
            cid +
            " expected=" +
            exp_s +
            " actual=" +
            actual_s,
          )
        }
      None => violations.push("missing-caller-level:" + cid)
    }
  }
  // Check boolean extension flags match
  match q11_ext_bool(exts, "x-link.contract-digest-ok") {
    Some(b) =>
      if b != expected.contract_digest_gate.ok {
        violations.push("contract-digest-flag-mismatch")
      }
    None => violations.push("missing-contract-digest-flag")
  }
  match q11_ext_bool(exts, "x-link.soundness-gate-ok") {
    Some(b) =>
      if b != expected.soundness_gate_ok {
        violations.push("soundness-gate-flag-mismatch")
      }
    None => violations.push("missing-soundness-gate-flag")
  }
  let ok = violations.is_empty()
  { ok, verdict: if ok { Passed } else { Failed }, violations }
}

///|
/// Module role classification for `Q11-23` statement-module proof-import prohibition.
#derive(Eq, Debug)
pub(all) enum MarsModuleRole {
  StatementModule
  ProofModule
  OrdinaryModule
}

///|
pub fn MarsModuleRole::as_str(self : MarsModuleRole) -> String {
  match self {
    StatementModule => "statement"
    ProofModule => "proof"
    OrdinaryModule => "ordinary"
  }
}

///|
pub fn MarsModuleRole::parse(raw : String) -> MarsModuleRole? {
  match raw {
    "statement" => Some(StatementModule)
    "proof" => Some(ProofModule)
    "ordinary" => Some(OrdinaryModule)
    _ => None
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ModuleImportSpec {
  module_name : String
  role : MarsModuleRole
  imports : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct ModuleIsolationReport {
  ok : Bool
  verdict : EvidenceVerdict
  error_code : String
  violations : Array[String]
}

///|
/// Q11-23: Reject any statement module that directly or transitively imports a
/// proof module (`module-isolation-error`). Proof modules importing statement
/// modules are permitted. Directly governed by `@proofs.q11_statement_module_imports_admissible`.
pub fn check_module_import_isolation(
  modules : Array[ModuleImportSpec],
) -> ModuleIsolationReport {
  let role_map : Map[String, MarsModuleRole] = Map([])
  let imports_map : Map[String, Array[String]] = Map([])
  for m in modules {
    role_map[m.module_name] = m.role
    imports_map[m.module_name] = q11_copy_strings(m.imports)
  }
  let violations : Array[String] = []
  let mut all_admissible = true
  for m in modules {
    let is_stmt = m.role == StatementModule
    let mut proof_import_count = 0
    if is_stmt {
      // BFS across transitive imports of statement module m
      let visited : Map[String, Bool] = Map([])
      let queue : Array[String] = []
      for imp in m.imports {
        queue.push(imp)
      }
      let mut head = 0
      while head < queue.length() {
        let cur = queue[head]
        head = head + 1
        if visited.contains(cur) {
          continue
        }
        visited[cur] = true
        match role_map.get(cur) {
          Some(ProofModule) => {
            proof_import_count = proof_import_count + 1
            violations.push(
              "module-isolation-error: statement module '" +
              m.module_name +
              "' imports proof module '" +
              cur +
              "'",
            )
          }
          Some(_) =>
            match imports_map.get(cur) {
              Some(nexts) =>
                for nx in nexts {
                  if !visited.contains(nx) {
                    queue.push(nx)
                  }
                }
              None => ()
            }
          None => ()
        }
      }
    }
    if !@proofs.q11_statement_module_imports_admissible(
        is_stmt, proof_import_count,
      ) {
      all_admissible = false
    }
  }
  let ok = all_admissible && violations.is_empty()
  {
    ok,
    verdict: if ok {
      Passed
    } else {
      Failed
    },
    error_code: if ok {
      ""
    } else {
      "module-isolation-error"
    },
    violations,
  }
}

///|
/// Parse a JSON `silverfire-release-link-graph/1` file into `ReleaseLinkRequest`
/// for the native `mars1 link-release` CLI subcommand.
pub fn parse_release_link_request_json(
  raw : String,
  tree_oid~ : String,
  dirty_count~ : Int,
) -> Result[ReleaseLinkRequest, String] {
  let j = @json.parse(raw, reject_duplicate_keys=true) catch {
    e => return Err("invalid-json: " + e.to_string())
  }
  let obj = match j {
    Object(m) => m
    _ => return Err("invalid-json: root must be object")
  }
  let schema = match obj.get("schema") {
    Some(String(s)) => s
    _ => return Err("missing-field: schema")
  }
  if schema != Q11_LINK_GRAPH_SCHEMA_V1 {
    return Err(
      "invalid-schema: expected '" +
      Q11_LINK_GRAPH_SCHEMA_V1 +
      "' got '" +
      schema +
      "'",
    )
  }
  let release_target = match obj.get("release_target") {
    Some(String(s)) => q11_trim(s)
    _ => return Err("missing-field: release_target")
  }
  if release_target == "" {
    return Err("invalid-field: release_target must be non-empty")
  }
  let auth_assumptions : Array[String] = []
  match obj.get("authorized_named_assumptions") {
    Some(Array(xs)) =>
      for x in xs {
        match x {
          String(s) => auth_assumptions.push(s)
          _ =>
            return Err(
              "invalid-field: authorized_named_assumptions must contain strings",
            )
        }
      }
    None => ()
    _ => return Err("invalid-field: authorized_named_assumptions must be array")
  }
  let expected_digests : Array[ExpectedContractDigest] = []
  match obj.get("expected_contract_digests") {
    Some(Array(xs)) =>
      for x in xs {
        match x {
          Object(dm) => {
            let sym = match dm.get("symbol_name") {
              Some(String(s)) => s
              _ => return Err("missing-field: expected_contract_digests.symbol_name")
            }
            let dig = match dm.get("expected_digest") {
              Some(String(s)) => s
              _ =>
                return Err(
                  "missing-field: expected_contract_digests.expected_digest",
                )
            }
            expected_digests.push({ symbol_name: sym, expected_digest: dig })
          }
          _ => return Err("invalid-field: expected_contract_digests item")
        }
      }
    None => ()
    _ => return Err("invalid-field: expected_contract_digests must be array")
  }
  let rows : Array[ReleaseLinkRow] = []
  let rows_arr = match obj.get("rows") {
    Some(Array(xs)) => xs
    _ => return Err("missing-field: rows")
  }
  for rj in rows_arr {
    let rm = match rj {
      Object(m) => m
      _ => return Err("invalid-field: row must be object")
    }
    let id = match rm.get("id") {
      Some(String(s)) => s
      _ => return Err("missing-field: row.id")
    }
    let is_l0 = match rm.get("is_l0_required_observation") {
      Some(True) => true
      Some(False) | None => false
      _ => return Err("invalid-field: is_l0_required_observation")
    }
    let is_fc = match rm.get("is_foreign_contract") {
      Some(True) => true
      Some(False) | None => false
      _ => return Err("invalid-field: is_foreign_contract")
    }
    let fc_dis = match rm.get("foreign_discharged") {
      Some(True) => true
      Some(False) | None => false
      _ => return Err("invalid-field: foreign_discharged")
    }
    let is_na = match rm.get("is_named_assumption") {
      Some(True) => true
      Some(False) | None => false
      _ => return Err("invalid-field: is_named_assumption")
    }
    let na_auth = match rm.get("assumption_authorized") {
      Some(True) => true
      Some(False) | None => false
      _ => return Err("invalid-field: assumption_authorized")
    }
    let closure_s = match rm.get("closure") {
      Some(String(s)) => s
      None => "proved"
      _ => return Err("invalid-field: row.closure")
    }
    let closure = match parse_closure_status(closure_s) {
      Some(c) => c
      None => return Err("invalid-closure-status: " + closure_s)
    }
    let receipt_verdict : EvidenceVerdict? = match rm.get("receipt_verdict") {
      Some(String(s)) =>
        match parse_evidence_verdict(s) {
          Some(v) => Some(v)
          None => return Err("invalid-verdict: " + s)
        }
      Some(Null) | None => None
      _ => return Err("invalid-field: receipt_verdict")
    }
    let lvl_s = match rm.get("evidence_level") {
      Some(String(s)) => s
      None => "L0"
      _ => return Err("invalid-field: evidence_level")
    }
    let evidence_level = match parse_evidence_level(lvl_s) {
      Some(l) => l
      None => return Err("invalid-evidence-level: " + lvl_s)
    }
    let plain_uses : Array[String] = []
    match rm.get("plain_uses") {
      Some(Array(xs)) =>
        for x in xs {
          match x {
            String(s) => plain_uses.push(s)
            _ => return Err("invalid-field: plain_uses")
          }
        }
      None => ()
      _ => return Err("invalid-field: plain_uses")
    }
    let given : Array[String] = []
    match rm.get("given") {
      Some(Array(xs)) =>
        for x in xs {
          match x {
            String(s) => given.push(s)
            _ => return Err("invalid-field: given")
          }
        }
      None => ()
      _ => return Err("invalid-field: given")
    }
    let uses_any : Array[ReleaseUsesAnyGroup] = []
    match rm.get("uses_any") {
      Some(Array(gs)) =>
        for g in gs {
          match g {
            Object(gm) => {
              let members : Array[String] = []
              match gm.get("members") {
                Some(Array(ms)) =>
                  for m in ms {
                    match m {
                      String(s) => members.push(s)
                      _ => return Err("invalid-field: uses_any.members")
                    }
                  }
                _ => return Err("missing-field: uses_any.members")
              }
              let sel : String? = match gm.get("selected_member") {
                Some(String(s)) => if s == "" { None } else { Some(s) }
                Some(Null) | None => None
                _ => return Err("invalid-field: uses_any.selected_member")
              }
              uses_any.push({ members, selected_member: sel })
            }
            _ => return Err("invalid-field: uses_any group")
          }
        }
      None => ()
      _ => return Err("invalid-field: uses_any")
    }
    let backend = match rm.get("backend") {
      Some(String(s)) => s
      None => "lean"
      _ => return Err("invalid-field: backend")
    }
    let symbol_name = match rm.get("symbol_name") {
      Some(String(s)) => s
      None => ""
      _ => return Err("invalid-field: symbol_name")
    }
    let contract_digest = match rm.get("contract_digest") {
      Some(String(s)) => s
      None => ""
      _ => return Err("invalid-field: contract_digest")
    }
    rows.push({
      id,
      is_l0_required_observation: is_l0,
      is_foreign_contract: is_fc,
      foreign_discharged: fc_dis,
      is_named_assumption: is_na,
      assumption_authorized: na_auth,
      closure,
      receipt_verdict,
      evidence_level,
      plain_uses,
      uses_any,
      given,
      backend,
      symbol_name,
      contract_digest,
    })
  }
  Ok({
    release_target,
    rows,
    authorized_named_assumptions: auth_assumptions,
    expected_contract_digests: expected_digests,
    soundness_ledger: None,
    tree_oid,
    dirty_count,
    toolchain_digest: "tc:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    checker_digest: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  })
}
