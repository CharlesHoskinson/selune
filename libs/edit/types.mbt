///|
/// Canonical identifier aliases matching CONTRACTS.md Sec 3.
pub type LogicalDefId = String

///|
pub type Digest = String

///|
pub type RevisionId = String

///|
pub type PackageId = String

///|
pub type VersionConstraint = String

///|
pub type FileId = String

///|
/// Classification of a content-addressed digest by its canonical prefix.
#derive(Eq, @debug.Debug)
pub(all) enum DigestKind {
  Interface
  Body
  Closure
  Unknown
}

///|
/// Classifies a digest string ("if:sha256:...", "body:sha256:...", "cl:sha256:...").
pub fn classify_digest(d : Digest) -> DigestKind {
  if d.has_prefix("if:sha256:") {
    Interface
  } else if d.has_prefix("body:sha256:") {
    Body
  } else if d.has_prefix("cl:sha256:") {
    Closure
  } else {
    Unknown
  }
}

///|
/// Optional 1-based source location for disambiguating `moon ide rename --loc`.
#derive(Eq, @debug.Debug)
pub(all) struct SourceLocRef {
  file : FileId
  line : Int
  col : Int
}

///|
/// Semantic target handle identifying a MoonBit definition across revisions.
#derive(Eq, @debug.Debug)
pub(all) struct SymbolHandle {
  logical : LogicalDefId
  pkg : PackageId
  name : String
  kind : String
  file : FileId
  loc : SourceLocRef?
  expected_digest : Digest?
}

///|
/// Body replacement payload: either full function body or checked unique snippet replacement.
#derive(Eq, @debug.Debug)
pub(all) enum ExprPatch {
  WholeBody(String)
  ReplaceSnippet(old~ : String, new~ : String)
}

///|
/// Function parameter specification for ChangeSignature and ExtractFunction.
#derive(Eq, @debug.Debug)
pub(all) struct ParamSpec {
  name : String
  type_expr : String
  default_value : String?
}

///|
/// Explicit call-site migration entry bundled with a ChangeSignature operation.
#derive(Eq, @debug.Debug)
pub(all) struct CallSiteUpdate {
  file : FileId
  caller : LogicalDefId
  old_call : String
  new_call : String
}

///|
/// Structured signature transformation payload.
#derive(Eq, @debug.Debug)
pub(all) struct SignaturePatch {
  new_name : String?
  params : Array[ParamSpec]
  return_type : String
  raise_clause : String?
  visibility : String?
  is_async : Bool
  call_site_updates : Array[CallSiteUpdate]
}

///|
/// Target expression span inside an enclosing definition for ExtractFunction.
#derive(Eq, @debug.Debug)
pub(all) struct ExprHandle {
  enclosing : SymbolHandle
  expr_text : String
  occurrence : Int
}

///|
/// Extraction specification describing the newly introduced helper function.
#derive(Eq, @debug.Debug)
pub(all) struct ExtractSpec {
  new_fn_name : String
  new_logical_id : LogicalDefId
  visibility : String
  params : Array[ParamSpec]
  return_type : String
  call_args : Array[String]
}

///|
/// Exact textual anchor used by fallback ReplaceFileRegion operations.
#derive(Eq, @debug.Debug)
pub(all) struct Anchor {
  text : String
  line_hint : Int?
}

///|
/// Core typed edit operations (Architecture Sec 6 / CONTRACTS.md Sec 3).
#derive(Eq, @debug.Debug)
pub(all) enum EditOp {
  Rename(SymbolHandle, String)
  ReplaceBody(SymbolHandle, ExprPatch)
  ChangeSignature(SymbolHandle, SignaturePatch)
  ExtractFunction(ExprHandle, ExtractSpec)
  AddDependency(PackageId, VersionConstraint)
  RemoveDependency(PackageId)
  ReplaceFileRegion(FileId, Anchor, Anchor, String)
}

///|
/// Read-set precondition recording a definition and the digest observed at plan base.
#derive(Eq, @debug.Debug)
pub(all) struct ReadEntry {
  logical : LogicalDefId
  seen : Digest
}

///|
/// Complete structured edit plan submitted by an agent from revision `base`.
#derive(Eq, @debug.Debug)
pub(all) struct EditPlan {
  base : RevisionId
  operations : Array[EditOp]
  read_set : Array[ReadEntry]
}

///|
/// Structured error codes inspired by Zerolang's checked-patch discipline.
#derive(Eq, @debug.Debug)
pub(all) struct EditError {
  code : String
  message : String
  expected : String?
  actual : String?
  logical : LogicalDefId?
}

///|
/// Exact semantic conflict taxonomy for fail-closed replay rejection.
#derive(Eq, @debug.Debug)
pub(all) enum ConflictKind {
  ConcurrentBodyEdit
  StaleBodyRead
  IncompatibleSignatureChange
  DivergentRename
  ShadowingConflict
  TargetDeleted
  AnchorConflict
  UntrackedMutation
  DependencyConflict
}

///|
/// One definition that moved incompatibly between base and head.
#derive(Eq, @debug.Debug)
pub(all) struct ChangedDefinition {
  logical : LogicalDefId
  kind : ConflictKind
  seen_digest : Digest
  head_digest : Digest?
  landed_revision : RevisionId?
  detail : String
}

///|
/// Structured conflict report returned when semantic replay cannot safely proceed.
#derive(Eq, @debug.Debug)
pub(all) struct ConflictReport {
  base : RevisionId
  head : RevisionId
  changed_definitions : Array[ChangedDefinition]
  summary : String
}

///|
/// Record of a landed Rename that was composed into an in-flight operation during replay.
#derive(Eq, @debug.Debug)
pub(all) struct AppliedRename {
  logical : LogicalDefId
  pkg : PackageId
  old_name : String
  new_name : String
  landed_revision : RevisionId
}

///|
/// High-level outcome of proposing, applying, or replaying an EditPlan.
#derive(Eq, @debug.Debug)
pub(all) enum EditResult {
  Applied(
    plan~ : EditPlan,
    candidate_id~ : String,
    modified_files~ : Array[FileId],
    applied_renames~ : Array[AppliedRename],
    fallback_ratio~ : Double,
    requires_full_revalidation~ : Bool,
    diagnostics~ : Array[String],
  )
  Conflict(ConflictReport)
  Error(EditError)
}

///|
/// Computes SHA-256 hex digest of UTF-8 encoded string bytes.
pub fn sha256_utf8_hex(input : String) -> String {
  let bytes = @utf8.encode(input)
  @crypto.bytes_to_hex_string(@crypto.sha256(bytes))
}

///|
/// Counts fallback ReplaceFileRegion operations in a plan.
pub fn EditPlan::fallback_count(self : EditPlan) -> Int {
  let mut count = 0
  for op in self.operations {
    match op {
      ReplaceFileRegion(_, _, _, _) => count = count + 1
      _ => ()
    }
  }
  count
}

///|
/// Computes the share of operations that fell back to ReplaceFileRegion (0.0..1.0).
pub fn EditPlan::fallback_ratio(self : EditPlan) -> Double {
  let total = self.operations.length()
  if total == 0 {
    0.0
  } else {
    self.fallback_count().to_double() / total.to_double()
  }
}

///|
/// True whenever any fallback ReplaceFileRegion or dependency change is present.
pub fn EditPlan::requires_full_revalidation(self : EditPlan) -> Bool {
  for op in self.operations {
    match op {
      ReplaceFileRegion(_, _, _, _)
      | AddDependency(_, _)
      | RemoveDependency(_) => return true
      _ => ()
    }
  }
  false
}

///|
/// Collects all unique LogicalDefIds explicitly targeted by operations in the plan.
pub fn EditPlan::touched_definitions(self : EditPlan) -> Array[LogicalDefId] {
  let out : Array[LogicalDefId] = []
  let seen : Map[String, Bool] = Map([])
  for op in self.operations {
    match op {
      Rename(sym, _)
      | ReplaceBody(sym, _) =>
        if !seen.contains(sym.logical) {
          seen[sym.logical] = true
          out.push(sym.logical)
        }
      ChangeSignature(sym, patch) => {
        if !seen.contains(sym.logical) {
          seen[sym.logical] = true
          out.push(sym.logical)
        }
        for cu in patch.call_site_updates {
          if !seen.contains(cu.caller) {
            seen[cu.caller] = true
            out.push(cu.caller)
          }
        }
      }
      ExtractFunction(eh, spec) => {
        if !seen.contains(eh.enclosing.logical) {
          seen[eh.enclosing.logical] = true
          out.push(eh.enclosing.logical)
        }
        if !seen.contains(spec.new_logical_id) {
          seen[spec.new_logical_id] = true
          out.push(spec.new_logical_id)
        }
      }
      AddDependency(_, _)
      | RemoveDependency(_)
      | ReplaceFileRegion(_, _, _, _) => ()
    }
  }
  out
}

///|
/// Returns the short package alias (last path segment) for a package id.
pub fn short_pkg_name(pkg : PackageId) -> String {
  let parts : Array[StringView] = pkg.split("/").collect()
  if parts.is_empty() {
    pkg
  } else {
    parts[parts.length() - 1].to_owned()
  }
}

///|
/// Validates that a string is a syntactically valid MoonBit identifier.
pub fn is_valid_ident(name : String) -> Bool {
  let chars = name.to_array()
  if chars.is_empty() {
    return false
  }
  let c0 = chars[0]
  let first_ok = (c0 >= 'a' && c0 <= 'z') ||
    (c0 >= 'A' && c0 <= 'Z') ||
    c0 == '_'
  if !first_ok {
    return false
  }
  for i = 1; i < chars.length(); i = i + 1 {
    let c = chars[i]
    let ok = (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '_'
    if !ok {
      return false
    }
  }
  // Reject MoonBit reserved keywords as rename targets.
  match name {
    "fn"
    | "let"
    | "mut"
    | "pub"
    | "priv"
    | "struct"
    | "enum"
    | "type"
    | "trait"
    | "impl"
    | "if"
    | "else"
    | "match"
    | "for"
    | "while"
    | "loop"
    | "return"
    | "break"
    | "continue"
    | "async"
    | "raise"
    | "try"
    | "catch"
    | "test"
    | "true"
    | "false" => false
    _ => true
  }
}
