///|
/// Pinned ToolchainDigest for the repository's canonical toolchain.lock.
pub let pinned_toolchain_digest : String = "tc:sha256:317cbbb43e5d34ff9a3a35728850e40c24af27d70f6a39c184926ec4921bac47"

///|
/// Errors raised while parsing toolchain locks, ranges, or CLI outputs.
#derive(Debug, Eq)
pub(all) suberror ToolchainParseError {
  InvalidLock(msg~ : String)
  InvalidRange(input~ : String)
  InvalidJson(msg~ : String)
  InvalidFormat(msg~ : String)
}

///|
/// One-based source position (line, col).
#derive(Debug, Eq)
pub(all) struct SourcePos {
  line : Int32
  col : Int32
}

///|
/// One-based inclusive/half-open range as reported by `moon check` and `moon ide`.
#derive(Debug, Eq)
pub(all) struct SourceRange {
  start : SourcePos
  end : SourcePos
}

///|
/// Single compiler or prover diagnostic from `--output-json`.
#derive(Debug, Eq)
pub(all) struct Diagnostic {
  level : String
  error_code : Int32
  path : String
  range : SourceRange?
  message : String
  context : String
}

///|
/// Parsed result of `moon check --output-json`.
#derive(Debug, Eq)
pub(all) struct CheckResult {
  diagnostics : Array[Diagnostic]
  warning_count : Int32
  error_count : Int32
  up_to_date : Bool
}

///|
/// Single test failure entry from `moon test --test-failure-json`.
#derive(Debug, Eq)
pub(all) struct TestFailure {
  pkg : String
  filename : String
  index : String
  test_name : String
  message : String
}

///|
/// Parsed result of `moon test --test-failure-json`.
#derive(Debug, Eq)
pub(all) struct TestResult {
  total : Int32
  passed : Int32
  failed : Int32
  unsupported : Int32
  failures : Array[TestFailure]
}

///|
/// Evidence-honest status for `moon prove` invocations (no false upgrades).
#derive(Debug, Eq)
pub(all) enum ProveStatus {
  Proved
  Failed
  MissingSolver(String)
  ToolError(String)
}

///|
/// Parsed result of `moon prove --output-json`.
#derive(Debug, Eq)
pub(all) struct ProveResult {
  status : ProveStatus
  diagnostics : Array[Diagnostic]
  raw_error : String?
}

///|
/// Definition location returned by `moon ide peek-def --json`.
#derive(Debug, Eq)
pub(all) struct DefLocation {
  path : String
  range : SourceRange
}

///|
/// Reference location returned by `moon ide find-references --json`.
#derive(Debug, Eq)
pub(all) struct ReferenceLocation {
  path : String
  range : SourceRange
  is_test : Bool
}

///|
/// Hover info returned by `moon ide hover --json`.
#derive(Debug, Eq)
pub(all) struct HoverResult {
  range : SourceRange
  contents : Array[String]
}

///|
/// Entry in a multi-`--loc` batch `moon ide hover --json` response.
#derive(Debug, Eq)
pub(all) struct BatchHoverEntry {
  loc : String
  result : HoverResult?
  error : String?
}

///|
/// Workspace symbol returned by `moon ide workspace-symbols --json`.
#derive(Debug, Eq)
pub(all) struct WorkspaceSymbol {
  name : String
  kind : String
  path : String
  range : SourceRange
}

///|
/// CodeLens entry returned by `moon ide codelens`.
#derive(Debug, Eq)
pub(all) struct CodeLensEntry {
  range : SourceRange
  title : String
  command : String
  target_path : String?
  target_pos : SourceRange?
  locations : Array[ReferenceLocation]
}

///|
/// Single hunk inside a `moon ide rename` patch.
#derive(Debug, Eq)
pub(all) struct RenameHunk {
  removed : Array[String]
  added : Array[String]
}

///|
/// Per-file patch emitted by `moon ide rename`.
#derive(Debug, Eq)
pub(all) struct RenameFilePatch {
  path : String
  hunks : Array[RenameHunk]
}

///|
/// Top-level declaration returned by `moon ide outline`.
#derive(Debug, Eq)
pub(all) struct OutlineItem {
  file : String
  line : Int32
  signature : String
}

///|
/// Exported symbol usage entry returned by `moon ide analyze`.
#derive(Debug, Eq)
pub(all) struct AnalyzeItem {
  pkg : String
  signature : String
  total_usages : Int32?
  test_usages : Int32?
  note : String?
}

///|
/// Summary parsed from `moon ide doc`.
#derive(Debug, Eq)
pub(all) struct DocSummary {
  pkg : String
  module_version : String?
  signatures : Array[String]
}

///|
/// Parsed `.mbti` interface file sections.
#derive(Debug, Eq)
pub(all) struct MbtiSummary {
  pkg : String
  imports : Array[String]
  values : Array[String]
  errors : Array[String]
  types : Array[String]
  aliases : Array[String]
  traits : Array[String]
}
