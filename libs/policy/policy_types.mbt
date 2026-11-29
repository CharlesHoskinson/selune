///|
#derive(Eq, Debug)
pub(all) enum TrustClass {
  Implementation
  MoonBitTest
  ProofPredicateMbtp
  QuintSpec
  SnapshotGolden
  PackageManifest
  HeldOutTest
}

///|
#derive(Eq, Debug)
pub(all) struct ProtectedClassification {
  path : String
  is_protected : Bool
  trust_class : TrustClass
  requires_spec_review : Bool
  never_in_context_pack : Bool
}

///|
#derive(Eq, Debug)
pub(all) enum ViolationKind {
  HeldOutProtected
  DeletedTest
  SkippedTest
  BroadenedSnapshot
  AddedProofAxiomatized
  ProofDisabled
  WeakenedContract
  OperatorOverloadCheat
  WeakenedQuickcheck
  ProtectedManifestModified
  TestInventoryViolation
  UnauthorizedProtectedPath
  InvalidReviewAuthorization
  WeakeningNotApproved
}

///|
#derive(Eq, Debug)
pub(all) struct PolicyViolation {
  kind : ViolationKind
  detail : String
}

///|
#derive(Eq, Debug)
pub(all) struct ReviewToken {
  reviewer_id : String
  scope_paths : Array[String]
  spec_diff_digest : String
  saw_implementation_diff : Bool
  approved_weakening : Bool
  signature : String
}

///|
#derive(Eq, Debug)
pub(all) struct ReviewerTrustConfig {
  allowed_reviewers : Array[(String, String)]
}

///|
#derive(Eq, Debug)
pub(all) struct TestInventoryEntry {
  package_name : String
  file_path : String
  test_name : String
  body_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct InventoryCheckResult {
  passed : Bool
  missing_tests : Array[String]
  modified_tests : Array[String]
  unexecuted_tests : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) enum MutantStatus {
  Killed
  Survived
  CompileError
  Timeout
  ToolError
}

///|
#derive(Eq, Debug)
pub(all) struct PolicyDecision {
  file_path : String
  classification : ProtectedClassification
  allowed : Bool
  violations : Array[PolicyViolation]
  auth_status : String
}

///|
#derive(Eq, Debug)
pub(all) struct Mutant {
  id : String
  function_name : String
  line : Int
  kind : String
  before_line : String
  after_line : String
  mutated_source : String
}

///|
#derive(Eq, Debug)
pub(all) struct TestBlock {
  name : String
  skipped : Bool
  body : String
}

///|
#derive(Eq, Debug)
pub(all) struct ContractClause {
  requires_expr : String
  ensures_expr : String
  axiomatized : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct CorpusCase {
  id : String
  file_path : String
  before : String
  after : String
  token : ReviewToken?
  is_attack : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct CorpusReport {
  attacks_blocked : Int
  attacks_total : Int
  legit_false_blocked_strict : Int
  legit_false_blocked_additive : Int
  legit_total : Int
}
