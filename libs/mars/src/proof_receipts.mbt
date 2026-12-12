///|
/// Strict per-goal proof receipt verification (`SCR-010`) and digest-bound
/// release provenance gating (`SCR-023`).
/// Pure portable MoonBit with zero ambient I/O or project-specific identifiers.

///|
#derive(Eq, Debug)
pub(all) enum TargetArch {
  Native
  Wasm
  WasmGc
  Js
}

///|
pub fn TargetArch::to_wire_string(self : TargetArch) -> String {
  match self {
    Native => "native"
    Wasm => "wasm"
    WasmGc => "wasm-gc"
    Js => "js"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum ProofGoalVerdict {
  Proved
  Timeout
  Unknown
  Unsupported
  Disproved
  ToolError
}

///|
pub fn ProofGoalVerdict::to_wire_string(self : ProofGoalVerdict) -> String {
  match self {
    Proved => "proved"
    Timeout => "timeout"
    Unknown => "unknown"
    Unsupported => "unsupported"
    Disproved => "disproved"
    ToolError => "tool-error"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum ProofPrelude {
  DefaultUnbounded
  MachineInt
  Missing
  Custom(String)
}

///|
pub fn ProofPrelude::to_wire_string(self : ProofPrelude) -> String {
  match self {
    DefaultUnbounded => "default-unbounded"
    MachineInt => "machine-int"
    Missing => "missing"
    Custom(name) => "custom:" + name
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ProofSummary {
  valid : Int
  failed : Int
}

///|
#derive(Eq, Debug)
pub(all) struct GoalVerdictRecord {
  symbol : String
  goal_id : String
  source_span : String
  contract_digest : String
  verdict : ProofGoalVerdict
  assumptions : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct ImportedContractRef {
  package_name : String
  symbol : String
  contract_digest : String
  receipt_digest : String
  expected_goal_ids : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct ExpectedContractDigest {
  symbol : String
  contract_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct ExpectedImportedContract {
  package_name : String
  symbol : String
  contract_digest : String
  expected_goal_ids : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct ParentLeafSet {
  parent_goal_id : String
  leaf_count : Int
  leaf_ids : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct ProofReceipt {
  package_name : String
  package_config_digest : String
  target : TargetArch
  prelude : ProofPrelude
  prelude_digest : String
  toolchain_version : String
  core_library_version : String
  why3_driver_version : String
  solver_version : String
  whyml_digest : String
  candidate_digest : String
  summary : ProofSummary
  dependencies : Array[String]
  imported_contracts : Array[ImportedContractRef]
  goals : Array[GoalVerdictRecord]
  parent_leaf_sets : Array[ParentLeafSet]
}

///|
#derive(Eq, Debug)
pub(all) struct ProofGatePolicy {
  required_prelude : ProofPrelude
  expected_prelude_digest : String
  known_unbounded_prelude_digest : String
  expected_package_config_digest : String
  expected_candidate_digest : String
  expected_whyml_digest : String
  expected_target : TargetArch
  expected_toolchain_version : String
  expected_core_library_version : String
  expected_why3_driver_version : String
  expected_solver_version : String
  required_symbols : Array[String]
  expected_goal_ids : Array[String]
  expected_contract_digests : Array[ExpectedContractDigest]
  required_dependencies : Array[String]
  required_imported_contracts : Array[ExpectedImportedContract]
  allow_assumptions : Bool
  require_transitive_closure : Bool
}

///|
#derive(Eq, Debug)
pub(all) enum ProofRejectionCode {
  EmptyGoalInventory
  GoalSummaryCountMismatch
  NonProvedVerdict
  UnapprovedAssumption
  PreludePolicyMismatch
  PreludeDigestMismatch
  MissingOrStaleWhy3Digest
  StaleCandidateDigest
  PackageConfigMismatch
  TargetMismatch
  ToolchainOrSolverMismatch
  MissingRequiredSymbol
  MissingContractedSymbol
  MissingExpectedGoalId
  UnexpectedGoalInReceipt
  ContractDigestMismatch
  MissingRequiredDependency
  ImportedContractMismatch
  MissingSourceSpanOrGoalId
  DuplicateGoalId
  IncompleteLeafSet
  MissingDependencyReceipt
  MissingDependencyPolicy
  DependencyReceiptDigestMismatch
  DependencyContractNotDischarged
  TransitiveDependencyCycleOrUnproved
}

///|
#derive(Eq, Debug)
pub(all) struct ProofRejection {
  code : ProofRejectionCode
  subject : String
  retained_verdict : ProofGoalVerdict?
  message : String
}

///|
#derive(Eq, Debug)
pub(all) struct ProofValidationResult {
  ok : Bool
  receipt_digest : String
  proved_goal_count : Int
  retained_outcomes : Array[(String, ProofGoalVerdict)]
  rejections : Array[ProofRejection]
}

///|
#derive(Eq, Debug)
pub(all) struct DigestEntry {
  name : String
  sha256 : String
}

///|
#derive(Eq, Debug)
pub(all) struct TargetArtifactRecord {
  target : TargetArch
  artifact_name : String
  build1_unsigned_digest : String
  build2_unsigned_digest : String
  checks_passed : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct SignedAttestation {
  signer_id : String
  target : TargetArch
  attested_artifact_digest : String
  signature_verified : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct SecretOpEvidence {
  claims_production_secret_ops : Bool
  kat_vectors_digest : String
  kat_passed : Bool
  differential_tests_digest : String
  differential_passed : Bool
  timing_evidence_digest : String
  timing_evidence_passed : Bool
  independent_audit_digest : String
  independent_audit_passed : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct ParserResourceBudget {
  max_frame_bytes : Int
  max_nesting_depth : Int
  max_items : Int
  threat_model_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct ReleaseProvenance {
  release_version : String
  candidate_digest : String
  sources_digest : String
  toolchain_digest : String
  dependencies : Array[DigestEntry]
  build_flags : Array[String]
  test_corpus_digests : Array[DigestEntry]
  selected_targets : Array[TargetArch]
  target_artifacts : Array[TargetArtifactRecord]
  attestations : Array[SignedAttestation]
  proof_receipt_digests : Array[DigestEntry]
  secret_ops : SecretOpEvidence
  budget : ParserResourceBudget
}

///|
#derive(Eq, Debug)
pub(all) struct ReleaseBaselineExpectation {
  expected_candidate_digest : String
  expected_sources_digest : String
  expected_toolchain_digest : String
  expected_dependencies : Array[DigestEntry]
  expected_build_flags : Array[String]
  expected_test_corpus_digests : Array[DigestEntry]
  expected_proof_receipt_digests : Array[DigestEntry]
  expected_audit_digest : String
  required_targets : Array[TargetArch]
}

///|
#derive(Eq, Debug)
pub(all) enum ReleaseRejectionCode {
  MissingRequiredDigest
  BuildInputChanged
  TestCorpusChanged
  ProofReceiptChangedOrMissing
  MissingTargetArtifact
  ReproducibilityMismatch
  TargetChecksFailed
  AttestationMissingOrDigestMismatch
  AttestationSignatureInvalid
  SecretOpsEvidenceIncomplete
  AuditRecordChanged
  MissingThreatModelOrParserBudget
}

///|
#derive(Eq, Debug)
pub(all) struct ReleaseRejection {
  code : ReleaseRejectionCode
  subject : String
  message : String
}

///|
#derive(Eq, Debug)
pub(all) struct ReleaseValidationResult {
  ok : Bool
  provenance_digest : String
  verified_targets : Array[TargetArch]
  rejections : Array[ReleaseRejection]
}

///|
fn write_escaped_field(sb : StringBuilder, key : String, val : String) -> Unit {
  sb.write_string(key)
  sb.write_char('=')
  sb.write_string(val.length().to_string())
  sb.write_char(':')
  sb.write_string(val)
  sb.write_char(';')
}

///|
fn sha256_utf8_hex(payload : String) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(payload)))
}

///|
fn is_nonempty_str(s : String) -> Bool {
  s.length() > 0
}

///|
fn str_array_contains(xs : Array[String], needle : String) -> Bool {
  for x in xs {
    if x == needle {
      return true
    }
  }
  false
}

///|
/// Parent (top-level verification condition) of a Why3 goal id. Split
/// leaves append a dot-numeric path to the parent: `sym'vc.0.27` and
/// `sym'vc` share parent `sym'vc`. Any other suffix (for example
/// `sym'vc_overflow`) names a distinct goal and is its own parent.
fn parent_goal_id(goal_id : String) -> String {
  match goal_id.split_once("'vc") {
    Some((sym, rest)) =>
      if rest.length() == 0 {
        goal_id
      } else if is_split_suffix(rest.to_owned()) {
        sym.to_owned() + "'vc"
      } else {
        goal_id
      }
    None => goal_id
  }
}

///|
fn is_split_suffix(rest : String) -> Bool {
  if !rest.has_prefix(".") || rest.length() < 2 {
    return false
  }
  let mut has_digit = false
  for i = 0; i < rest.length(); i = i + 1 {
    let c = rest[i].to_int()
    if c == 46 {
      continue
    } else if c >= 48 && c <= 57 {
      has_digit = true
    } else {
      return false
    }
  }
  has_digit
}

///|
/// True when `a` and `b` are the same goal or one is a split ancestor of
/// the other (`sym'vc` versus `sym'vc.0`, `sym'vc.0` versus
/// `sym'vc.0.3`). Sibling leaves are unrelated.
fn goal_ids_related(a : String, b : String) -> Bool {
  parent_goal_id(a) == parent_goal_id(b) &&
  (a == b || b.has_prefix(a + ".") || a.has_prefix(b + "."))
}

///|
/// Complete leaf set per parent, in goal order, as produced by one prover run.
pub fn derive_parent_leaf_sets(
  goals : Array[GoalVerdictRecord],
) -> Array[ParentLeafSet] {
  let out : Array[ParentLeafSet] = []
  for g in goals {
    let parent = parent_goal_id(g.goal_id)
    let mut found = false
    for pls in out {
      if pls.parent_goal_id == parent {
        pls.leaf_ids.push(g.goal_id)
        found = true
        break
      }
    }
    if !found {
      out.push({
        parent_goal_id: parent,
        leaf_count: 0,
        leaf_ids: [g.goal_id],
      })
    }
  }
  let counted : Array[ParentLeafSet] = []
  for pls in out {
    counted.push({
      parent_goal_id: pls.parent_goal_id,
      leaf_count: pls.leaf_ids.length(),
      leaf_ids: pls.leaf_ids,
    })
  }
  counted
}

///|
fn parse_dot_ints(s : String) -> Array[Int]? {
  let parts = s.split(".")
  let out : Array[Int] = []
  for p in parts {
    if p.length() == 0 {
      return None
    }
    let mut v = 0
    for i = 0; i < p.length(); i = i + 1 {
      let c = p[i].to_int()
      if c < 48 || c > 57 {
        return None
      }
      v = v * 10 + (c - 48)
    }
    out.push(v)
  }
  Some(out)
}

///|
/// Unsplit parent, or a complete split frontier: at every node the child
/// indices present (as leaves or as split subtrees) are exactly
/// 0..n-1 for that node, and no leaf is an ancestor of another leaf.
/// This covers flat leaves (`'vc.0.0`, `'vc.0.1`) and nested splits
/// (`'vc.0.21.0`, `'vc.0.21.1.0`, `'vc.0.21.1.1`).
fn leaf_ids_contiguous(parent : String, leaf_ids : Array[String]) -> Bool {
  if leaf_ids.length() == 1 && leaf_ids[0] == parent {
    return true
  }
  if leaf_ids.is_empty() {
    return false
  }
  let tuples : Array[Array[Int]] = []
  for id in leaf_ids {
    if id == parent || !id.has_prefix(parent + ".") {
      return false
    }
    let suffix = id[(parent.length() + 1):].to_owned()
    match parse_dot_ints(suffix) {
      Some(ns) =>
        if ns.is_empty() {
          return false
        } else {
          tuples.push(ns)
        }
      None => return false
    }
  }
  // No leaf may be a strict prefix of another leaf.
  for i = 0; i < tuples.length(); i = i + 1 {
    for j = 0; j < tuples.length(); j = j + 1 {
      if i != j && tuples[j].length() > tuples[i].length() {
        let mut is_prefix = true
        for k = 0; k < tuples[i].length(); k = k + 1 {
          if tuples[j][k] != tuples[i][k] {
            is_prefix = false
            break
          }
        }
        if is_prefix {
          return false
        }
      }
    }
  }
  // Every proper prefix node must have child indices exactly 0..n-1.
  let prefixes : Array[Array[Int]] = []
  for t in tuples {
    for plen = 0; plen < t.length(); plen = plen + 1 {
      let pre : Array[Int] = []
      for k = 0; k < plen; k = k + 1 {
        pre.push(t[k])
      }
      let mut known = false
      for p in prefixes {
        if p.length() == pre.length() {
          let mut eq = true
          for k = 0; k < pre.length(); k = k + 1 {
            if p[k] != pre[k] {
              eq = false
              break
            }
          }
          if eq {
            known = true
            break
          }
        }
      }
      if !known {
        prefixes.push(pre)
      }
    }
  }
  for pre in prefixes {
    let children : Array[Int] = []
    for t in tuples {
      if t.length() > pre.length() {
        let mut matches = true
        for k = 0; k < pre.length(); k = k + 1 {
          if t[k] != pre[k] {
            matches = false
            break
          }
        }
        if matches {
          let child = t[pre.length()]
          let mut seen = false
          for c in children {
            if c == child {
              seen = true
              break
            }
          }
          if !seen {
            children.push(child)
          }
        }
      }
    }
    for v = 0; v < children.length(); v = v + 1 {
      let mut present = false
      for c in children {
        if c == v {
          present = true
          break
        }
      }
      if !present {
        return false
      }
    }
  }
  true
}

///|
/// Canonical SHA-256 digest binding every field of a `ProofReceipt`.
pub fn ProofReceipt::canonical_digest(self : ProofReceipt) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string("proof_receipt_v4|")
  write_escaped_field(sb, "pkg", self.package_name)
  write_escaped_field(sb, "cfg", self.package_config_digest)
  write_escaped_field(sb, "target", self.target.to_wire_string())
  write_escaped_field(sb, "prelude", self.prelude.to_wire_string())
  write_escaped_field(sb, "prelude_sha", self.prelude_digest)
  write_escaped_field(sb, "tc", self.toolchain_version)
  write_escaped_field(sb, "core", self.core_library_version)
  write_escaped_field(sb, "why3", self.why3_driver_version)
  write_escaped_field(sb, "solver", self.solver_version)
  write_escaped_field(sb, "whyml", self.whyml_digest)
  write_escaped_field(sb, "cand", self.candidate_digest)
  write_escaped_field(sb, "sum_v", self.summary.valid.to_string())
  write_escaped_field(sb, "sum_f", self.summary.failed.to_string())
  sb.write_string("deps=")
  sb.write_string(self.dependencies.length().to_string())
  sb.write_char('[')
  for d in self.dependencies {
    write_escaped_field(sb, "d", d)
  }
  sb.write_string("];imports=")
  sb.write_string(self.imported_contracts.length().to_string())
  sb.write_char('[')
  for c in self.imported_contracts {
    write_escaped_field(sb, "p", c.package_name)
    write_escaped_field(sb, "s", c.symbol)
    write_escaped_field(sb, "cd", c.contract_digest)
    write_escaped_field(sb, "rd", c.receipt_digest)
    sb.write_string("eg=")
    sb.write_string(c.expected_goal_ids.length().to_string())
    sb.write_char('(')
    for gid in c.expected_goal_ids {
      write_escaped_field(sb, "g", gid)
    }
    sb.write_char(')')
  }
  sb.write_string("];goals=")
  sb.write_string(self.goals.length().to_string())
  sb.write_char('[')
  for g in self.goals {
    write_escaped_field(sb, "sym", g.symbol)
    write_escaped_field(sb, "gid", g.goal_id)
    write_escaped_field(sb, "span", g.source_span)
    write_escaped_field(sb, "cd", g.contract_digest)
    write_escaped_field(sb, "v", g.verdict.to_wire_string())
    sb.write_string("a=")
    sb.write_string(g.assumptions.length().to_string())
    sb.write_char('(')
    for a in g.assumptions {
      write_escaped_field(sb, "x", a)
    }
    sb.write_char(')')
  }
  sb.write_string("];leafsets=")
  sb.write_string(self.parent_leaf_sets.length().to_string())
  sb.write_char('[')
  for pls in self.parent_leaf_sets {
    write_escaped_field(sb, "parent", pls.parent_goal_id)
    write_escaped_field(sb, "n", pls.leaf_count.to_string())
    sb.write_string("ids=")
    sb.write_string(pls.leaf_ids.length().to_string())
    sb.write_char('(')
    for lid in pls.leaf_ids {
      write_escaped_field(sb, "l", lid)
    }
    sb.write_char(')')
  }
  sb.write_char(']')
  sha256_utf8_hex(sb.to_string())
}

///|
/// Canonical SHA-256 digest binding every field of a `ReleaseProvenance`.
pub fn ReleaseProvenance::canonical_digest(self : ReleaseProvenance) -> String {
  let sb = StringBuilder(capacity=1024)
  sb.write_string("release_provenance_v1|")
  write_escaped_field(sb, "ver", self.release_version)
  write_escaped_field(sb, "cand", self.candidate_digest)
  write_escaped_field(sb, "src", self.sources_digest)
  write_escaped_field(sb, "tc", self.toolchain_digest)
  sb.write_string("deps=")
  sb.write_string(self.dependencies.length().to_string())
  sb.write_char('[')
  for d in self.dependencies {
    write_escaped_field(sb, d.name, d.sha256)
  }
  sb.write_string("];flags=")
  sb.write_string(self.build_flags.length().to_string())
  sb.write_char('[')
  for f in self.build_flags {
    write_escaped_field(sb, "f", f)
  }
  sb.write_string("];corpus=")
  sb.write_string(self.test_corpus_digests.length().to_string())
  sb.write_char('[')
  for c in self.test_corpus_digests {
    write_escaped_field(sb, c.name, c.sha256)
  }
  sb.write_string("];targets=")
  sb.write_string(self.selected_targets.length().to_string())
  sb.write_char('[')
  for t in self.selected_targets {
    write_escaped_field(sb, "t", t.to_wire_string())
  }
  sb.write_string("];artifacts=")
  sb.write_string(self.target_artifacts.length().to_string())
  sb.write_char('[')
  for a in self.target_artifacts {
    write_escaped_field(sb, "t", a.target.to_wire_string())
    write_escaped_field(sb, "n", a.artifact_name)
    write_escaped_field(sb, "b1", a.build1_unsigned_digest)
    write_escaped_field(sb, "b2", a.build2_unsigned_digest)
    write_escaped_field(sb, "ok", if a.checks_passed { "1" } else { "0" })
  }
  sb.write_string("];attest=")
  sb.write_string(self.attestations.length().to_string())
  sb.write_char('[')
  for att in self.attestations {
    write_escaped_field(sb, "s", att.signer_id)
    write_escaped_field(sb, "t", att.target.to_wire_string())
    write_escaped_field(sb, "d", att.attested_artifact_digest)
    write_escaped_field(sb, "v", if att.signature_verified { "1" } else { "0" })
  }
  sb.write_string("];receipts=")
  sb.write_string(self.proof_receipt_digests.length().to_string())
  sb.write_char('[')
  for r in self.proof_receipt_digests {
    write_escaped_field(sb, r.name, r.sha256)
  }
  sb.write_string("];sec=")
  write_escaped_field(
    sb,
    "claim",
    if self.secret_ops.claims_production_secret_ops { "1" } else { "0" },
  )
  write_escaped_field(sb, "kat", self.secret_ops.kat_vectors_digest)
  write_escaped_field(
    sb,
    "kat_ok",
    if self.secret_ops.kat_passed { "1" } else { "0" },
  )
  write_escaped_field(sb, "diff", self.secret_ops.differential_tests_digest)
  write_escaped_field(
    sb,
    "diff_ok",
    if self.secret_ops.differential_passed { "1" } else { "0" },
  )
  write_escaped_field(sb, "time", self.secret_ops.timing_evidence_digest)
  write_escaped_field(
    sb,
    "time_ok",
    if self.secret_ops.timing_evidence_passed { "1" } else { "0" },
  )
  write_escaped_field(sb, "audit", self.secret_ops.independent_audit_digest)
  write_escaped_field(
    sb,
    "audit_ok",
    if self.secret_ops.independent_audit_passed { "1" } else { "0" },
  )
  write_escaped_field(sb, "tm", self.budget.threat_model_digest)
  write_escaped_field(sb, "maxb", self.budget.max_frame_bytes.to_string())
  write_escaped_field(sb, "maxd", self.budget.max_nesting_depth.to_string())
  write_escaped_field(sb, "maxi", self.budget.max_items.to_string())
  sha256_utf8_hex(sb.to_string())
}

///|
fn push_proof_rej(
  out : Array[ProofRejection],
  code : ProofRejectionCode,
  subject : String,
  retained : ProofGoalVerdict?,
  message : String,
) -> Unit {
  out.push({ code, subject, retained_verdict: retained, message })
}

///|
/// Refuse to reuse a previous proof receipt whenever the generated Why3,
/// candidate digest, prelude digest, or package configuration changed or is
/// unavailable, or when the previous receipt was incomplete, mismatched its
/// summary counts, or contained any non-proved outcome.
pub fn check_receipt_reuse_allowed(
  previous : ProofReceipt,
  current_whyml_digest : String,
  current_candidate_digest : String,
  current_prelude_digest : String,
  current_package_config_digest : String,
) -> Bool {
  if !is_nonempty_str(current_whyml_digest) ||
    !is_nonempty_str(current_candidate_digest) ||
    !is_nonempty_str(current_prelude_digest) ||
    !is_nonempty_str(current_package_config_digest) {
    return false
  }
  if previous.prelude == Missing || previous.goals.is_empty() {
    return false
  }
  if previous.summary.failed != 0 ||
    previous.summary.valid != previous.goals.length() {
    return false
  }
  if previous.whyml_digest != current_whyml_digest ||
    previous.candidate_digest != current_candidate_digest ||
    previous.prelude_digest != current_prelude_digest ||
    previous.package_config_digest != current_package_config_digest {
    return false
  }
  for g in previous.goals {
    if g.verdict != Proved ||
      !g.assumptions.is_empty() ||
      !is_nonempty_str(g.contract_digest) {
      return false
    }
  }
  true
}

///|
/// Strict single-receipt validator enforcing `SCR-010`:
/// - rejects empty goal inventories
/// - enforces exact 1-to-1 goal vs prover summary count consistency
///   (`goals.length() == summary.valid + summary.failed` and
///   `proved_goal_count == summary.valid`)
/// - preserves every non-`Proved` outcome without upgrading
/// - rejects default-unbounded or missing prelude for `MachineInt` policy
/// - rejects default-unbounded prelude digest masquerading as `MachineInt`
/// - fails closed unless policy pins non-empty package config, prelude,
///   generated Why3, and candidate digests
/// - requires non-empty `contract_digest`, `source_span`, and unique `goal_id`
///   on every goal
/// - verifies `required_symbols`, `expected_goal_ids` (compared at parent
///   goal level; see step 9), `expected_contract_digests`,
///   `required_dependencies`, and `required_imported_contracts`
pub fn validate_proof_receipt(
  receipt : ProofReceipt,
  policy : ProofGatePolicy,
) -> ProofValidationResult {
  let rejections : Array[ProofRejection] = []
  let retained_outcomes : Array[(String, ProofGoalVerdict)] = []
  let receipt_digest = receipt.canonical_digest()
  let pkg = receipt.package_name

  // 1. Package identity and independently pinned configuration digest
  if !is_nonempty_str(pkg) ||
    !is_nonempty_str(receipt.package_config_digest) ||
    !is_nonempty_str(policy.expected_package_config_digest) ||
    receipt.package_config_digest != policy.expected_package_config_digest {
    push_proof_rej(
      rejections,
      PackageConfigMismatch,
      pkg,
      None,
      "package name or pinned package configuration digest missing or mismatched",
    )
  }

  // 2. Target architecture pin
  if receipt.target != policy.expected_target {
    push_proof_rej(
      rejections,
      TargetMismatch,
      pkg,
      None,
      "receipt target " +
      receipt.target.to_wire_string() +
      " does not match expected target " +
      policy.expected_target.to_wire_string(),
    )
  }

  // 3. Prelude policy & digest pin (rejects missing, changed, unpinned, or unbounded masquerading as machine-int)
  if receipt.prelude == Missing || receipt.prelude != policy.required_prelude {
    push_proof_rej(
      rejections,
      PreludePolicyMismatch,
      pkg,
      None,
      "receipt prelude " +
      receipt.prelude.to_wire_string() +
      " rejected under required policy " +
      policy.required_prelude.to_wire_string(),
    )
  }
  if !is_nonempty_str(receipt.prelude_digest) ||
    !is_nonempty_str(policy.expected_prelude_digest) ||
    receipt.prelude_digest != policy.expected_prelude_digest {
    push_proof_rej(
      rejections,
      PreludeDigestMismatch,
      pkg,
      None,
      "prelude digest missing, unpinned, or mismatched against policy",
    )
  }
  if policy.required_prelude == MachineInt &&
    is_nonempty_str(policy.known_unbounded_prelude_digest) &&
    receipt.prelude_digest == policy.known_unbounded_prelude_digest {
    push_proof_rej(
      rejections,
      PreludeDigestMismatch,
      pkg,
      None,
      "default unbounded prelude digest cannot masquerade as machine-int evidence",
    )
  }

  // 4. Toolchain, core library, Why3 driver, and solver versions
  if !is_nonempty_str(receipt.toolchain_version) ||
    !is_nonempty_str(receipt.core_library_version) ||
    !is_nonempty_str(receipt.why3_driver_version) ||
    !is_nonempty_str(receipt.solver_version) ||
    (is_nonempty_str(policy.expected_toolchain_version) &&
      receipt.toolchain_version != policy.expected_toolchain_version) ||
    (is_nonempty_str(policy.expected_core_library_version) &&
      receipt.core_library_version != policy.expected_core_library_version) ||
    (is_nonempty_str(policy.expected_why3_driver_version) &&
      receipt.why3_driver_version != policy.expected_why3_driver_version) ||
    (is_nonempty_str(policy.expected_solver_version) &&
      receipt.solver_version != policy.expected_solver_version) {
    push_proof_rej(
      rejections,
      ToolchainOrSolverMismatch,
      pkg,
      None,
      "toolchain, core library, Why3 driver, or solver version missing or mismatched",
    )
  }

  // 5. Generated Why3 digest (must be independently pinned and match)
  if !is_nonempty_str(receipt.whyml_digest) ||
    !is_nonempty_str(policy.expected_whyml_digest) ||
    receipt.whyml_digest != policy.expected_whyml_digest {
    push_proof_rej(
      rejections,
      MissingOrStaleWhy3Digest,
      pkg,
      None,
      "generated Why3 digest missing, unpinned, or stale",
    )
  }

  // 6. Candidate digest pin (must be independently pinned and match)
  if !is_nonempty_str(receipt.candidate_digest) ||
    !is_nonempty_str(policy.expected_candidate_digest) ||
    receipt.candidate_digest != policy.expected_candidate_digest {
    push_proof_rej(
      rejections,
      StaleCandidateDigest,
      pkg,
      None,
      "candidate digest missing, unpinned, or stale",
    )
  }

  // 7. Per-goal verdict inventory (non-empty, unique goal IDs, spans + contract digests present, zero non-Proved)
  if receipt.goals.is_empty() {
    push_proof_rej(
      rejections,
      EmptyGoalInventory,
      pkg,
      None,
      "strict proof gate rejects empty goal inventory",
    )
  }

  let seen_goal_keys : Map[String, Bool] = Map([])
  let seen_goal_ids : Map[String, Bool] = Map([])
  let sym_total : Map[String, Int] = Map([])
  let sym_proved_clean : Map[String, Int] = Map([])
  let mut proved_goal_count = 0
  let mut raw_proved_verdict_count = 0

  for g in receipt.goals {
    retained_outcomes.push((g.goal_id, g.verdict))
    if !is_nonempty_str(g.symbol) ||
      !is_nonempty_str(g.goal_id) ||
      !is_nonempty_str(g.source_span) {
      push_proof_rej(
        rejections,
        MissingSourceSpanOrGoalId,
        pkg + "::" + g.symbol,
        Some(g.verdict),
        "goal record requires non-empty symbol, goal_id, and source_span",
      )
    }
    let has_contract_digest = is_nonempty_str(g.contract_digest)
    if !has_contract_digest {
      push_proof_rej(
        rejections,
        ContractDigestMismatch,
        pkg + "::" + g.symbol + "::" + g.goal_id,
        Some(g.verdict),
        "goal record requires non-empty normalized contract_digest",
      )
    }
    let gkey = g.symbol + "::" + g.goal_id
    match seen_goal_keys.get(gkey) {
      Some(_) =>
        push_proof_rej(
          rejections,
          DuplicateGoalId,
          gkey,
          Some(g.verdict),
          "duplicate goal_id recorded for symbol",
        )
      None => seen_goal_keys[gkey] = true
    }
    if is_nonempty_str(g.goal_id) {
      match seen_goal_ids.get(g.goal_id) {
        Some(_) =>
          push_proof_rej(
            rejections,
            DuplicateGoalId,
            pkg + "::" + g.goal_id,
            Some(g.verdict),
            "duplicate goal_id recorded in receipt",
          )
        None => seen_goal_ids[g.goal_id] = true
      }
    }

    let prev_total = match sym_total.get(g.symbol) {
      Some(n) => n
      None => 0
    }
    sym_total[g.symbol] = prev_total + 1

    let has_unapproved_assumptions = !policy.allow_assumptions &&
      !g.assumptions.is_empty()
    if has_unapproved_assumptions {
      push_proof_rej(
        rejections,
        UnapprovedAssumption,
        gkey,
        Some(g.verdict),
        "strict proof gate rejects unapproved assumptions on goal",
      )
    }
    if g.verdict != Proved {
      push_proof_rej(
        rejections,
        NonProvedVerdict,
        gkey,
        Some(g.verdict),
        "goal outcome is " + g.verdict.to_wire_string() + " (retained, never upgraded)",
      )
    } else {
      raw_proved_verdict_count = raw_proved_verdict_count + 1
      if !has_unapproved_assumptions && has_contract_digest {
        proved_goal_count = proved_goal_count + 1
        let prev_ok = match sym_proved_clean.get(g.symbol) {
          Some(n) => n
          None => 0
        }
        sym_proved_clean[g.symbol] = prev_ok + 1
      }
    }
  }

  // 7b. Exact prover summary vs positive goal-record count consistency (SOL-V030-02)
  if receipt.summary.valid < 0 ||
    receipt.summary.failed < 0 ||
    receipt.goals.length() != receipt.summary.valid + receipt.summary.failed ||
    raw_proved_verdict_count != receipt.summary.valid ||
    proved_goal_count != receipt.summary.valid ||
    receipt.summary.failed != 0 {
    push_proof_rej(
      rejections,
      GoalSummaryCountMismatch,
      pkg,
      None,
      "goal inventory (" +
      receipt.goals.length().to_string() +
      " total, " +
      proved_goal_count.to_string() +
      " cleanly proved) disagrees with prover summary (valid=" +
      receipt.summary.valid.to_string() +
      ", failed=" +
      receipt.summary.failed.to_string() +
      ")",
    )
  }

  // 7c. Recorded complete leaf set per parent (R9-03 second part). The
  // verifier recomputes the leaf set from the goal records and never
  // trusts the recorded count: a recorded set must match the goals
  // exactly, in order, and be either the unsplit parent proved or split
  // leaves numbered exactly 0..n-1 for its recorded n, every leaf proved.
  {
    let expected_sets = derive_parent_leaf_sets(receipt.goals)
    if receipt.parent_leaf_sets.length() != expected_sets.length() {
      push_proof_rej(
        rejections,
        IncompleteLeafSet,
        pkg,
        None,
        "recorded parent leaf sets do not cover every parent in the goal inventory",
      )
    }
    let seen_parents : Map[String, Bool] = Map([])
    for pls in receipt.parent_leaf_sets {
      match seen_parents.get(pls.parent_goal_id) {
        Some(_) =>
          push_proof_rej(
            rejections,
            IncompleteLeafSet,
            pkg + "::" + pls.parent_goal_id,
            None,
            "duplicate recorded leaf set for parent",
          )
        None => seen_parents[pls.parent_goal_id] = true
      }
      if pls.leaf_count != pls.leaf_ids.length() {
        push_proof_rej(
          rejections,
          IncompleteLeafSet,
          pkg + "::" + pls.parent_goal_id,
          None,
          "recorded leaf_count does not equal recorded leaf id count",
        )
      }
      let mut expected : ParentLeafSet? = None
      for es in expected_sets {
        if es.parent_goal_id == pls.parent_goal_id {
          expected = Some(es)
          break
        }
      }
      match expected {
        None =>
          push_proof_rej(
            rejections,
            IncompleteLeafSet,
            pkg + "::" + pls.parent_goal_id,
            None,
            "recorded leaf set names a parent with no goals in the receipt",
          )
        Some(es) => {
          let mut same = es.leaf_ids.length() == pls.leaf_ids.length()
          if same {
            for i = 0; i < es.leaf_ids.length(); i = i + 1 {
              if es.leaf_ids[i] != pls.leaf_ids[i] {
                same = false
                break
              }
            }
          }
          if !same || pls.leaf_count != es.leaf_ids.length() {
            push_proof_rej(
              rejections,
              IncompleteLeafSet,
              pkg + "::" + pls.parent_goal_id,
              None,
              "recorded leaf set is not the complete ordered leaf set in the goal inventory",
            )
          }
          if !leaf_ids_contiguous(pls.parent_goal_id, pls.leaf_ids) {
            push_proof_rej(
              rejections,
              IncompleteLeafSet,
              pkg + "::" + pls.parent_goal_id,
              None,
              "leaf ids under parent are not the unsplit parent or exactly 0..n-1",
            )
          }
          for g in receipt.goals {
            if parent_goal_id(g.goal_id) == pls.parent_goal_id &&
              g.verdict != Proved {
              push_proof_rej(
                rejections,
                IncompleteLeafSet,
                pkg + "::" + g.goal_id,
                Some(g.verdict),
                "leaf under parent is not proved",
              )
            }
          }
        }
      }
    }
  }

  // 8. Required target symbol coverage (catches zero-goal target symbol and unrelated proved sibling)
  for req_sym in policy.required_symbols {
    let total_for_sym = match sym_total.get(req_sym) {
      Some(n) => n
      None => 0
    }
    let clean_for_sym = match sym_proved_clean.get(req_sym) {
      Some(n) => n
      None => 0
    }
    if total_for_sym == 0 || clean_for_sym < total_for_sym {
      push_proof_rej(
        rejections,
        MissingRequiredSymbol,
        pkg + "::" + req_sym,
        None,
        "required symbol has zero proved goals or incomplete discharge",
      )
    }
  }

  // 9. Parent-goal comparison (R9-03). The prover may prove a top-level
  // verification condition unsplit (`sym'vc`) or split it into leaves
  // (`sym'vc.0`, ...); which shape a run takes is not stable, so exact
  // leaf-set equality makes verification nondeterministic. Compare at
  // parent level instead: the parent sets of policy and receipt must be
  // equal, every policy leaf must be covered by a receipt leaf that is
  // the same goal, a split ancestor, or a split descendant of it, every
  // receipt leaf must be related to a policy leaf, and every leaf under
  // a covered parent must be cleanly proved. When both sides split the
  // same parent, an uncovered policy leaf is a missing leaf and is
  // rejected; a receipt leaf under an unknown parent is rejected.
  if policy.expected_goal_ids.is_empty() {
    push_proof_rej(
      rejections,
      MissingExpectedGoalId,
      pkg,
      None,
      "strict proof policy requires a non-empty expected_goal_ids leaf inventory",
    )
  } else {
    for egid in policy.expected_goal_ids {
      if !is_nonempty_str(egid) {
        push_proof_rej(
          rejections,
          MissingExpectedGoalId,
          pkg,
          None,
          "policy expected_goal_ids contains an empty goal identifier",
        )
      }
    }
    for egid in policy.expected_goal_ids {
      if !is_nonempty_str(egid) {
        continue
      }
      let mut covered = false
      for g in receipt.goals {
        if is_nonempty_str(g.goal_id) && goal_ids_related(g.goal_id, egid) {
          covered = true
          let ok_assump = policy.allow_assumptions || g.assumptions.is_empty()
          if g.verdict != Proved ||
            !ok_assump ||
            !is_nonempty_str(g.contract_digest) {
            push_proof_rej(
              rejections,
              MissingExpectedGoalId,
              pkg + "::" + egid,
              Some(g.verdict),
              "expected goal_id not cleanly proved in receipt",
            )
          }
        }
      }
      if !covered {
        push_proof_rej(
          rejections,
          MissingExpectedGoalId,
          pkg + "::" + egid,
          None,
          "expected goal_id missing from receipt",
        )
      }
    }
    for g in receipt.goals {
      let mut related = false
      for egid in policy.expected_goal_ids {
        if is_nonempty_str(egid) && goal_ids_related(g.goal_id, egid) {
          related = true
          break
        }
      }
      if !related {
        push_proof_rej(
          rejections,
          UnexpectedGoalInReceipt,
          pkg + "::" + g.goal_id,
          Some(g.verdict),
          "receipt contains unexpected goal_id not in policy expected_goal_ids",
        )
      }
    }
  }

  // 10. Independently derived per-symbol contract digest pins (exact membership)
  let expected_cd_by_sym : Map[String, String] = Map([])
  for ec in policy.expected_contract_digests {
    if !is_nonempty_str(ec.symbol) || !is_nonempty_str(ec.contract_digest) {
      push_proof_rej(
        rejections,
        ContractDigestMismatch,
        pkg + "::" + ec.symbol,
        None,
        "policy expected_contract_digests entry has empty symbol or digest",
      )
    } else {
      expected_cd_by_sym[ec.symbol] = ec.contract_digest
      let mut found = 0
      let mut all_match = true
      for g in receipt.goals {
        if g.symbol == ec.symbol {
          found = found + 1
          if g.contract_digest != ec.contract_digest {
            all_match = false
          }
        }
      }
      if found == 0 || !all_match {
        push_proof_rej(
          rejections,
          ContractDigestMismatch,
          pkg + "::" + ec.symbol,
          None,
          "receipt goal contract_digest missing or does not match independently derived policy digest",
        )
      }
    }
  }
  if !policy.expected_contract_digests.is_empty() {
    for g in receipt.goals {
      match expected_cd_by_sym.get(g.symbol) {
        Some(exp_cd) =>
          if g.contract_digest != exp_cd {
            push_proof_rej(
              rejections,
              ContractDigestMismatch,
              pkg + "::" + g.symbol + "::" + g.goal_id,
              Some(g.verdict),
              "goal contract_digest disagrees with policy expected_contract_digests",
            )
          }
        None =>
          push_proof_rej(
            rejections,
            UnexpectedGoalInReceipt,
            pkg + "::" + g.symbol + "::" + g.goal_id,
            Some(g.verdict),
            "goal symbol not present in policy expected_contract_digests",
          )
      }
    }
  }

  // 11. Independently required dependencies & imported contracts (exact goal ID set equality)
  for req_dep in policy.required_dependencies {
    if !str_array_contains(receipt.dependencies, req_dep) {
      push_proof_rej(
        rejections,
        MissingRequiredDependency,
        pkg + " -> " + req_dep,
        None,
        "required dependency missing from receipt dependencies inventory",
      )
    }
  }
  for req_imp in policy.required_imported_contracts {
    let subj = pkg + " -> " + req_imp.package_name + "::" + req_imp.symbol
    let mut matched : ImportedContractRef? = None
    for imp in receipt.imported_contracts {
      if imp.package_name == req_imp.package_name && imp.symbol == req_imp.symbol {
        matched = Some(imp)
        break
      }
    }
    match matched {
      None =>
        push_proof_rej(
          rejections,
          ImportedContractMismatch,
          subj,
          None,
          "required imported contract missing from receipt imported_contracts",
        )
      Some(imp) => {
        if !is_nonempty_str(req_imp.contract_digest) ||
          imp.contract_digest != req_imp.contract_digest {
          push_proof_rej(
            rejections,
            ImportedContractMismatch,
            subj,
            None,
            "receipt imported contract digest does not match independently derived contract digest",
          )
          push_proof_rej(
            rejections,
            ContractDigestMismatch,
            subj,
            None,
            "imported contract digest differs from verifier policy expectation",
          )
        }
        for egid in req_imp.expected_goal_ids {
          let mut covered = false
          for igid in imp.expected_goal_ids {
            if goal_ids_related(igid, egid) {
              covered = true
              break
            }
          }
          if !covered {
            push_proof_rej(
              rejections,
              ImportedContractMismatch,
              subj + "::" + egid,
              None,
              "receipt imported contract omits expected goal ID required by policy",
            )
            push_proof_rej(
              rejections,
              MissingExpectedGoalId,
              subj + "::" + egid,
              None,
              "expected goal ID missing on imported contract reference",
            )
          }
        }
        for igid in imp.expected_goal_ids {
          let mut related = false
          for egid in req_imp.expected_goal_ids {
            if goal_ids_related(igid, egid) {
              related = true
              break
            }
          }
          if !related {
            push_proof_rej(
              rejections,
              ImportedContractMismatch,
              subj + "::" + igid,
              None,
              "receipt imported contract contains unexpected goal ID not in policy",
            )
            push_proof_rej(
              rejections,
              UnexpectedGoalInReceipt,
              subj + "::" + igid,
              None,
              "unexpected goal ID on imported contract reference",
            )
          }
        }
      }
    }
  }

  {
    ok: rejections.is_empty(),
    receipt_digest,
    proved_goal_count,
    retained_outcomes,
    rejections,
  }
}

///|
pub fn ProofReceipt::is_strictly_proved(
  self : ProofReceipt,
  policy : ProofGatePolicy,
) -> Bool {
  validate_proof_receipt(self, policy).ok
}

///|
fn find_dep_receipt(
  deps : Array[ProofReceipt],
  pkg_name : String,
) -> ProofReceipt? {
  for d in deps {
    if d.package_name == pkg_name {
      return Some(d)
    }
  }
  None
}

///|
fn find_dep_policy(
  policies : Array[(String, ProofGatePolicy)],
  pkg_name : String,
) -> ProofGatePolicy? {
  for pair in policies {
    if pair.0 == pkg_name {
      return Some(pair.1)
    }
  }
  None
}

///|
fn validate_dep_recursive(
  dep_pkg : String,
  caller_policy : ProofGatePolicy,
  dep_receipts : Array[ProofReceipt],
  dependency_policies : Array[(String, ProofGatePolicy)],
  active_stack : Map[String, Bool],
  validated_ok : Map[String, Bool],
  out_rejections : Array[ProofRejection],
) -> Unit {
  match active_stack.get(dep_pkg) {
    Some(true) => {
      push_proof_rej(
        out_rejections,
        TransitiveDependencyCycleOrUnproved,
        dep_pkg,
        None,
        "cyclic proof dependency detected",
      )
      return
    }
    _ => ()
  }
  match validated_ok.get(dep_pkg) {
    Some(true) => return
    Some(false) => {
      push_proof_rej(
        out_rejections,
        TransitiveDependencyCycleOrUnproved,
        dep_pkg,
        None,
        "transitive proof dependency failed validation",
      )
      return
    }
    None => ()
  }

  let dep_rec = match find_dep_receipt(dep_receipts, dep_pkg) {
    Some(r) => r
    None => {
      push_proof_rej(
        out_rejections,
        MissingDependencyReceipt,
        dep_pkg,
        None,
        "missing proof receipt for declared dependency",
      )
      validated_ok[dep_pkg] = false
      return
    }
  }

  // Require an independently pinned policy for every dependency receipt — never
  // self-copy expected configuration or Why3 digests from the receipt under check.
  let effective_policy = match find_dep_policy(dependency_policies, dep_pkg) {
    Some(p) => p
    None => {
      push_proof_rej(
        out_rejections,
        MissingDependencyPolicy,
        dep_pkg,
        None,
        "missing independently pinned policy in dependency_policies for dependency receipt",
      )
      validated_ok[dep_pkg] = false
      return
    }
  }

  // Enforce prelude monotonicity: a MachineInt caller cannot rely on DefaultUnbounded dependencies.
  if caller_policy.required_prelude == MachineInt &&
    effective_policy.required_prelude != MachineInt {
    push_proof_rej(
      out_rejections,
      PreludePolicyMismatch,
      dep_pkg,
      None,
      "dependency policy does not enforce machine-int prelude required by caller",
    )
    validated_ok[dep_pkg] = false
    return
  }

  let before_len = out_rejections.length()
  let dep_res = validate_proof_receipt(dep_rec, effective_policy)
  for r in dep_res.rejections {
    out_rejections.push(r)
  }

  active_stack[dep_pkg] = true
  for imp in dep_rec.imported_contracts {
    validate_imported_contract(
      dep_pkg,
      imp,
      effective_policy,
      dep_receipts,
      dependency_policies,
      active_stack,
      validated_ok,
      out_rejections,
    )
  }
  for sub_dep in dep_rec.dependencies {
    validate_dep_recursive(
      sub_dep,
      effective_policy,
      dep_receipts,
      dependency_policies,
      active_stack,
      validated_ok,
      out_rejections,
    )
  }
  active_stack[dep_pkg] = false
  validated_ok[dep_pkg] = out_rejections.length() == before_len && dep_res.ok
}

///|
fn validate_imported_contract(
  caller_pkg : String,
  imp : ImportedContractRef,
  caller_policy : ProofGatePolicy,
  dep_receipts : Array[ProofReceipt],
  dependency_policies : Array[(String, ProofGatePolicy)],
  active_stack : Map[String, Bool],
  validated_ok : Map[String, Bool],
  out_rejections : Array[ProofRejection],
) -> Unit {
  let subject = caller_pkg + " -> " + imp.package_name + "::" + imp.symbol
  if !is_nonempty_str(imp.package_name) ||
    !is_nonempty_str(imp.symbol) ||
    !is_nonempty_str(imp.contract_digest) {
    push_proof_rej(
      out_rejections,
      DependencyContractNotDischarged,
      subject,
      None,
      "imported contract reference is missing package, symbol, or contract digest",
    )
    return
  }
  if imp.expected_goal_ids.is_empty() {
    push_proof_rej(
      out_rejections,
      MissingExpectedGoalId,
      subject,
      None,
      "imported contract reference requires a non-empty expected_goal_ids set",
    )
    push_proof_rej(
      out_rejections,
      DependencyContractNotDischarged,
      subject,
      None,
      "imported contract cannot be verified without expected goal IDs",
    )
    return
  }
  let dep_rec = match find_dep_receipt(dep_receipts, imp.package_name) {
    Some(r) => r
    None => {
      push_proof_rej(
        out_rejections,
        MissingDependencyReceipt,
        subject,
        None,
        "missing dependency receipt for imported contract",
      )
      return
    }
  }
  if is_nonempty_str(imp.receipt_digest) &&
    dep_rec.canonical_digest() != imp.receipt_digest {
    push_proof_rej(
      out_rejections,
      DependencyReceiptDigestMismatch,
      subject,
      None,
      "imported contract receipt_digest does not match dependency receipt canonical digest",
    )
  }

  // Parent-goal membership for imported contracts (R9-03, same rule as
  // step 9 in `validate_proof_receipt`): every expected goal ID must be
  // covered by a dependency-receipt goal that is the same goal, a split
  // ancestor, or a split descendant of it, matches symbol, matches the
  // exact normalized contract_digest, carries verdict Proved, and has
  // ZERO assumptions. Conversely, EVERY goal in the dependency receipt
  // for `imp.symbol` must be related to `imp.expected_goal_ids`.
  for egid in imp.expected_goal_ids {
    if !is_nonempty_str(egid) {
      push_proof_rej(
        out_rejections,
        MissingExpectedGoalId,
        subject,
        None,
        "imported contract expected_goal_ids contains an empty goal_id",
      )
      push_proof_rej(
        out_rejections,
        DependencyContractNotDischarged,
        subject,
        None,
        "imported contract contains empty expected goal_id",
      )
      continue
    }
    let mut found_related = false
    for g in dep_rec.goals {
      if !goal_ids_related(g.goal_id, egid) {
        continue
      }
      found_related = true
      {
        if g.symbol != imp.symbol {
          push_proof_rej(
            out_rejections,
            DependencyContractNotDischarged,
            subject + "::" + g.goal_id,
            Some(g.verdict),
            "dependency goal belongs to symbol '" +
            g.symbol +
            "' rather than imported symbol '" +
            imp.symbol +
            "'",
          )
        }
        if g.contract_digest != imp.contract_digest {
          push_proof_rej(
            out_rejections,
            ImportedContractMismatch,
            subject + "::" + g.goal_id,
            Some(g.verdict),
            "dependency goal contract_digest does not match imported contract_digest",
          )
          push_proof_rej(
            out_rejections,
            ContractDigestMismatch,
            subject + "::" + g.goal_id,
            Some(g.verdict),
            "dependency goal contract_digest does not match imported contract_digest",
          )
          push_proof_rej(
            out_rejections,
            DependencyContractNotDischarged,
            subject + "::" + g.goal_id,
            Some(g.verdict),
            "proved same-name symbol carries a different contract digest than imported",
          )
        }
        if g.verdict != Proved {
          push_proof_rej(
            out_rejections,
            DependencyContractNotDischarged,
            subject + "::" + g.goal_id,
            Some(g.verdict),
            "imported dependency goal is not Proved (" +
            g.verdict.to_wire_string() +
            ")",
          )
        }
        if !g.assumptions.is_empty() {
          push_proof_rej(
            out_rejections,
            UnapprovedAssumption,
            subject + "::" + g.goal_id,
            Some(g.verdict),
            "imported dependency goal carries unapproved assumptions",
          )
          push_proof_rej(
            out_rejections,
            DependencyContractNotDischarged,
            subject + "::" + g.goal_id,
            Some(g.verdict),
            "imported contract goal must have zero assumptions",
          )
        }
      }
    }
    if !found_related {
      push_proof_rej(
        out_rejections,
        MissingExpectedGoalId,
        subject + "::" + egid,
        None,
        "expected goal_id for imported contract not found in dependency receipt",
      )
      push_proof_rej(
        out_rejections,
        DependencyContractNotDischarged,
        subject + "::" + egid,
        None,
        "imported contract goal missing from dependency receipt",
      )
    }
  }

  // Reverse completeness check: EVERY goal in dep_rec for `imp.symbol` must be
  // related to `imp.expected_goal_ids` and cleanly proved with matching contract digest.
  for g in dep_rec.goals {
    if g.symbol == imp.symbol {
      let mut related_expected = false
      for egid in imp.expected_goal_ids {
        if goal_ids_related(g.goal_id, egid) {
          related_expected = true
          break
        }
      }
      if !related_expected {
        push_proof_rej(
          out_rejections,
          MissingExpectedGoalId,
          subject + "::" + g.goal_id,
          Some(g.verdict),
          "dependency receipt contains leaf goal for imported symbol omitted from imported_contracts.expected_goal_ids",
        )
        push_proof_rej(
          out_rejections,
          DependencyContractNotDischarged,
          subject + "::" + g.goal_id,
          Some(g.verdict),
          "imported contract omits split leaf goal from dependency receipt",
        )
      }
      if g.contract_digest == imp.contract_digest &&
        (g.verdict != Proved || !g.assumptions.is_empty()) {
        push_proof_rej(
          out_rejections,
          DependencyContractNotDischarged,
          subject + "::" + g.goal_id,
          Some(g.verdict),
          "imported contract has an additional non-proved or assumed goal",
        )
      }
    }
  }

  validate_dep_recursive(
    imp.package_name,
    caller_policy,
    dep_receipts,
    dependency_policies,
    active_stack,
    validated_ok,
    out_rejections,
  )
}

///|
/// Strict proof receipt validator with full transitive dependency and
/// imported-contract closure checking (`SCR-010`).
/// Every dependency receipt MUST have an independently pinned policy in
/// `dependency_policies` (no self-copying fallback).
pub fn validate_proof_receipt_with_deps(
  receipt : ProofReceipt,
  policy : ProofGatePolicy,
  dep_receipts : Array[ProofReceipt],
  dependency_policies : Array[(String, ProofGatePolicy)],
) -> ProofValidationResult {
  let base = validate_proof_receipt(receipt, policy)
  if !policy.require_transitive_closure {
    return base
  }
  let rejections : Array[ProofRejection] = []
  for r in base.rejections {
    rejections.push(r)
  }
  let active_stack : Map[String, Bool] = Map([])
  let validated_ok : Map[String, Bool] = Map([])
  active_stack[receipt.package_name] = true

  for imp in receipt.imported_contracts {
    validate_imported_contract(
      receipt.package_name,
      imp,
      policy,
      dep_receipts,
      dependency_policies,
      active_stack,
      validated_ok,
      rejections,
    )
  }
  for dep_pkg in receipt.dependencies {
    validate_dep_recursive(
      dep_pkg,
      policy,
      dep_receipts,
      dependency_policies,
      active_stack,
      validated_ok,
      rejections,
    )
  }

  {
    ok: rejections.is_empty(),
    receipt_digest: base.receipt_digest,
    proved_goal_count: base.proved_goal_count,
    retained_outcomes: base.retained_outcomes,
    rejections,
  }
}

///|
/// Fail-closed package contracted-symbol completeness check (`CR-06` / `D4-10`).
/// Prevents a stale receipt + stale policy pair (e.g., 25 goals against a 30-goal
/// package) from passing verification when contracted symbols (`proof_require` /
/// `proof_ensure`) exist in the live target package but are omitted from `receipt.goals`.
pub fn validate_proof_receipt_contract_completeness(
  receipt : ProofReceipt,
  base : ProofValidationResult,
  package_contracted_symbols : Array[String],
  live_candidate_digest : String,
) -> ProofValidationResult {
  let rejections : Array[ProofRejection] = []
  let mut has_stale_cand = false
  for r in base.rejections {
    if r.code == StaleCandidateDigest {
      has_stale_cand = true
    }
    rejections.push(r)
  }
  let sym_total : Map[String, Int] = Map([])
  let sym_proved_clean : Map[String, Int] = Map([])
  for g in receipt.goals {
    if is_nonempty_str(g.symbol) {
      let prev_t = sym_total.get(g.symbol).unwrap_or(0)
      sym_total[g.symbol] = prev_t + 1
      if g.verdict == Proved && g.assumptions.is_empty() {
        let prev_p = sym_proved_clean.get(g.symbol).unwrap_or(0)
        sym_proved_clean[g.symbol] = prev_p + 1
      }
    }
  }
  let pkg = if is_nonempty_str(receipt.package_name) {
    receipt.package_name
  } else {
    "<unnamed-package>"
  }
  for sym in package_contracted_symbols {
    if !is_nonempty_str(sym) {
      continue
    }
    let total_for_sym = sym_total.get(sym).unwrap_or(0)
    let clean_for_sym = sym_proved_clean.get(sym).unwrap_or(0)
    if total_for_sym == 0 || clean_for_sym < total_for_sym {
      push_proof_rej(
        rejections,
        MissingContractedSymbol,
        pkg + "::" + sym,
        None,
        "contracted symbol in target package is missing from proof receipt goals or not cleanly proved",
      )
    }
  }
  if is_nonempty_str(live_candidate_digest) &&
    receipt.candidate_digest != live_candidate_digest &&
    !has_stale_cand {
    push_proof_rej(
      rejections,
      StaleCandidateDigest,
      pkg,
      None,
      "receipt candidate_digest does not match live target package sources on disk",
    )
  }
  {
    ok: rejections.is_empty(),
    receipt_digest: base.receipt_digest,
    proved_goal_count: base.proved_goal_count,
    retained_outcomes: base.retained_outcomes,
    rejections,
  }
}

///|
fn digest_entries_equal(a : Array[DigestEntry], b : Array[DigestEntry]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i = 0; i < a.length(); i = i + 1 {
    if a[i] != b[i] ||
      !is_nonempty_str(a[i].name) ||
      !is_nonempty_str(a[i].sha256) {
      return false
    }
  }
  true
}

///|
fn string_arrays_equal(a : Array[String], b : Array[String]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i = 0; i < a.length(); i = i + 1 {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
fn has_target(targets : Array[TargetArch], target : TargetArch) -> Bool {
  for t in targets {
    if t == target {
      return true
    }
  }
  false
}

///|
fn find_target_artifact(
  artifacts : Array[TargetArtifactRecord],
  target : TargetArch,
) -> TargetArtifactRecord? {
  for a in artifacts {
    if a.target == target {
      return Some(a)
    }
  }
  None
}

///|
fn find_target_attestation(
  attestations : Array[SignedAttestation],
  target : TargetArch,
) -> SignedAttestation? {
  for a in attestations {
    if a.target == target {
      return Some(a)
    }
  }
  None
}

///|
fn find_verified_proof_by_digest(
  verified : Array[ProofValidationResult],
  digest : String,
) -> ProofValidationResult? {
  for v in verified {
    if v.receipt_digest == digest {
      return Some(v)
    }
  }
  None
}

///|
fn push_rel_rej(
  out : Array[ReleaseRejection],
  code : ReleaseRejectionCode,
  subject : String,
  message : String,
) -> Unit {
  out.push({ code, subject, message })
}

///|
/// Strict release provenance validator enforcing `SCR-023`:
/// - pins sources, toolchain, dependencies, flags, candidate, corpus, and proof receipts
/// - requires reproducible dual clean builds (`build1 == build2`) and passing checks per target
/// - verifies signed attestations against unsigned artifact digests
/// - requires KAT vectors, differential tests, timing evidence, and independent audit
///   before claiming production support for secret operations
/// - requires threat model digest and positive parser resource budget
pub fn validate_release_provenance(
  prov : ReleaseProvenance,
  expected : ReleaseBaselineExpectation,
  verified_proof_receipts : Array[ProofValidationResult],
) -> ReleaseValidationResult {
  let rejections : Array[ReleaseRejection] = []
  let verified_targets : Array[TargetArch] = []
  let provenance_digest = prov.canonical_digest()

  // 1. Core digests & build input immutability
  if !is_nonempty_str(prov.release_version) ||
    !is_nonempty_str(prov.candidate_digest) ||
    !is_nonempty_str(prov.sources_digest) ||
    !is_nonempty_str(prov.toolchain_digest) {
    push_rel_rej(
      rejections,
      MissingRequiredDigest,
      "release",
      "release version, candidate, sources, or toolchain digest is empty",
    )
  }
  if prov.candidate_digest != expected.expected_candidate_digest ||
    prov.sources_digest != expected.expected_sources_digest ||
    prov.toolchain_digest != expected.expected_toolchain_digest ||
    !digest_entries_equal(prov.dependencies, expected.expected_dependencies) ||
    !string_arrays_equal(prov.build_flags, expected.expected_build_flags) {
    push_rel_rej(
      rejections,
      BuildInputChanged,
      "build_inputs",
      "candidate, sources, toolchain, dependencies, or build flags changed relative to baseline",
    )
  }

  // 2. Test corpus / vector set digests
  if prov.test_corpus_digests.is_empty() ||
    !digest_entries_equal(
      prov.test_corpus_digests,
      expected.expected_test_corpus_digests,
    ) {
    push_rel_rej(
      rejections,
      TestCorpusChanged,
      "test_corpus",
      "test corpus or vector set digest missing or altered",
    )
  }

  // 3. Proof receipts bound and verified
  if prov.proof_receipt_digests.is_empty() ||
    !digest_entries_equal(
      prov.proof_receipt_digests,
      expected.expected_proof_receipt_digests,
    ) {
    push_rel_rej(
      rejections,
      ProofReceiptChangedOrMissing,
      "proof_receipts",
      "proof receipt inventory missing or changed relative to baseline",
    )
  } else {
    for entry in prov.proof_receipt_digests {
      match find_verified_proof_by_digest(verified_proof_receipts, entry.sha256) {
        None =>
          push_rel_rej(
            rejections,
            ProofReceiptChangedOrMissing,
            entry.name,
            "no verified ProofValidationResult matches pinned receipt digest",
          )
        Some(res) =>
          if !res.ok {
            push_rel_rej(
              rejections,
              ProofReceiptChangedOrMissing,
              entry.name,
              "referenced proof receipt failed strict validation",
            )
          }
      }
    }
  }

  // 4. Every selected target requires dual clean build match, passing checks, and signed attestation
  if expected.required_targets.is_empty() {
    push_rel_rej(
      rejections,
      MissingTargetArtifact,
      "targets",
      "release baseline must require at least one target",
    )
  }
  for target in expected.required_targets {
    let tname = target.to_wire_string()
    let mut target_ok = true
    if !has_target(prov.selected_targets, target) {
      push_rel_rej(
        rejections,
        MissingTargetArtifact,
        tname,
        "required target missing from selected_targets",
      )
      target_ok = false
    }
    match find_target_artifact(prov.target_artifacts, target) {
      None => {
        push_rel_rej(
          rejections,
          MissingTargetArtifact,
          tname,
          "missing target artifact record",
        )
        target_ok = false
      }
      Some(art) => {
        if !is_nonempty_str(art.artifact_name) ||
          !is_nonempty_str(art.build1_unsigned_digest) ||
          !is_nonempty_str(art.build2_unsigned_digest) {
          push_rel_rej(
            rejections,
            MissingRequiredDigest,
            tname,
            "target artifact missing name or unsigned build digests",
          )
          target_ok = false
        } else if art.build1_unsigned_digest != art.build2_unsigned_digest {
          push_rel_rej(
            rejections,
            ReproducibilityMismatch,
            tname,
            "independent clean build digests differ for target artifact",
          )
          target_ok = false
        }
        if !art.checks_passed {
          push_rel_rej(
            rejections,
            TargetChecksFailed,
            tname,
            "target verification checks did not pass",
          )
          target_ok = false
        }
        match find_target_attestation(prov.attestations, target) {
          None => {
            push_rel_rej(
              rejections,
              AttestationMissingOrDigestMismatch,
              tname,
              "missing signed attestation for target artifact",
            )
            target_ok = false
          }
          Some(att) => {
            if !is_nonempty_str(att.signer_id) ||
              att.attested_artifact_digest != art.build1_unsigned_digest {
              push_rel_rej(
                rejections,
                AttestationMissingOrDigestMismatch,
                tname,
                "signed attestation does not match verified artifact digest",
              )
              target_ok = false
            }
            if !att.signature_verified {
              push_rel_rej(
                rejections,
                AttestationSignatureInvalid,
                tname,
                "signed attestation signature verification failed",
              )
              target_ok = false
            }
          }
        }
      }
    }
    if target_ok {
      verified_targets.push(target)
    }
  }

  // 5. Production secret-operations evidence gate
  if prov.secret_ops.claims_production_secret_ops {
    if !is_nonempty_str(prov.secret_ops.kat_vectors_digest) ||
      !prov.secret_ops.kat_passed ||
      !is_nonempty_str(prov.secret_ops.differential_tests_digest) ||
      !prov.secret_ops.differential_passed ||
      !is_nonempty_str(prov.secret_ops.timing_evidence_digest) ||
      !prov.secret_ops.timing_evidence_passed ||
      !is_nonempty_str(prov.secret_ops.independent_audit_digest) ||
      !prov.secret_ops.independent_audit_passed {
      push_rel_rej(
        rejections,
        SecretOpsEvidenceIncomplete,
        "secret_ops",
        "production secret-operation claim requires passing KAT, differential, timing, and independent audit evidence",
      )
    }
    if !is_nonempty_str(expected.expected_audit_digest) ||
      prov.secret_ops.independent_audit_digest != expected.expected_audit_digest {
      push_rel_rej(
        rejections,
        AuditRecordChanged,
        "independent_audit",
        "independent audit record digest missing or altered",
      )
    }
  } else if is_nonempty_str(expected.expected_audit_digest) &&
    prov.secret_ops.independent_audit_digest != expected.expected_audit_digest {
    push_rel_rej(
      rejections,
      AuditRecordChanged,
      "independent_audit",
      "pinned audit record digest changed",
    )
  }

  // 6. Release artifact threat model and parser resource budget
  if !is_nonempty_str(prov.budget.threat_model_digest) ||
    prov.budget.max_frame_bytes <= 0 ||
    prov.budget.max_nesting_depth <= 0 ||
    prov.budget.max_items <= 0 {
    push_rel_rej(
      rejections,
      MissingThreatModelOrParserBudget,
      "budget",
      "release artifact threat model digest and positive parser resource budget are required",
    )
  }

  {
    ok: rejections.is_empty(),
    provenance_digest,
    verified_targets,
    rejections,
  }
}

///|
/// Detects which release evidence categories are invalidated when comparing a
/// previously approved `ReleaseProvenance` against a modified release record.
pub fn check_release_invalidation(
  previous : ReleaseProvenance,
  current : ReleaseProvenance,
) -> Array[ReleaseRejectionCode] {
  let invalidated : Array[ReleaseRejectionCode] = []
  if previous.candidate_digest != current.candidate_digest ||
    previous.sources_digest != current.sources_digest ||
    previous.toolchain_digest != current.toolchain_digest ||
    !digest_entries_equal(previous.dependencies, current.dependencies) ||
    !string_arrays_equal(previous.build_flags, current.build_flags) {
    invalidated.push(BuildInputChanged)
  }
  if !digest_entries_equal(
      previous.test_corpus_digests,
      current.test_corpus_digests,
    ) {
    invalidated.push(TestCorpusChanged)
  }
  if !digest_entries_equal(
      previous.proof_receipt_digests,
      current.proof_receipt_digests,
    ) {
    invalidated.push(ProofReceiptChangedOrMissing)
  }
  let mut artifact_changed = previous.target_artifacts.length() !=
    current.target_artifacts.length()
  if !artifact_changed {
    for i = 0; i < previous.target_artifacts.length(); i = i + 1 {
      if previous.target_artifacts[i] != current.target_artifacts[i] {
        artifact_changed = true
      }
    }
  }
  if artifact_changed {
    invalidated.push(ReproducibilityMismatch)
  }
  if previous.secret_ops.independent_audit_digest !=
    current.secret_ops.independent_audit_digest {
    invalidated.push(AuditRecordChanged)
  }
  invalidated
}
