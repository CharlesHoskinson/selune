///|
/// Authoritative schema version identifiers (Architecture Secs 10, 11, 18).
pub let fact_schema_v1 : String = "moonbit-source-facts/1"

///|
pub let manifest_schema_v1 : String = "moonbit-graph-manifest/1"

///|
pub let evidence_schema_v1 : String = "moonbit-evidence/1"

///|
pub let context_pack_schema_v1 : String = "moonbit-context-pack/1"

///|
pub let provenance_schema_v1 : String = "moonbit-provenance/1"

///|
/// Errors raised by strict ontology, schema-version, and ingestion invariant checks.
#derive(Debug, Eq)
pub(all) suberror FactError {
  UnsupportedSchemaVersion(String)
  CrossRevisionEdge(String)
  MergedProvenanceForbidden(String)
  UnqualifiedProvesForbidden(String)
  UnknownEntityType(String)
  UnknownRelationshipType(String)
  InvalidIdentifier(String)
  ManifestDigestMismatch(String)
  ManifestSignatureInvalid(String)
  OverlayExpired(String)
  MissingShard(String)
  ParseError(String)
  SchemaValidationFailed(String)
}

///|
pub fn FactError::message(self : FactError) -> String {
  match self {
    UnsupportedSchemaVersion(m) => "UnsupportedSchemaVersion: " + m
    CrossRevisionEdge(m) => "CrossRevisionEdge: " + m
    MergedProvenanceForbidden(m) => "MergedProvenanceForbidden: " + m
    UnqualifiedProvesForbidden(m) => "UnqualifiedProvesForbidden: " + m
    UnknownEntityType(m) => "UnknownEntityType: " + m
    UnknownRelationshipType(m) => "UnknownRelationshipType: " + m
    InvalidIdentifier(m) => "InvalidIdentifier: " + m
    ManifestDigestMismatch(m) => "ManifestDigestMismatch: " + m
    ManifestSignatureInvalid(m) => "ManifestSignatureInvalid: " + m
    OverlayExpired(m) => "OverlayExpired: " + m
    MissingShard(m) => "MissingShard: " + m
    ParseError(m) => "ParseError: " + m
    SchemaValidationFailed(m) => "SchemaValidationFailed: " + m
  }
}

///|
pub impl Show for FactError with output(self, logger) {
  logger.write_string(self.message())
}

///|
/// Exact 13 authoritative entity types of `moonbit-source-facts/1`.
#derive(Debug, Eq)
pub(all) enum EntityType {
  Repository
  Snapshot
  LogicalDefinition
  DefinitionVersion
  Service
  Specification
  ProofObligation
  Evidence
  EditCandidate
  ContextPack
  ForeignSymbol
  BuildArtifact
  Document
}

///|
pub fn all_entity_types() -> Array[EntityType] {
  [
    Repository,
    Snapshot,
    LogicalDefinition,
    DefinitionVersion,
    Service,
    Specification,
    ProofObligation,
    Evidence,
    EditCandidate,
    ContextPack,
    ForeignSymbol,
    BuildArtifact,
    Document,
  ]
}

///|
pub fn EntityType::to_label(self : EntityType) -> String {
  match self {
    Repository => "Repository"
    Snapshot => "Snapshot"
    LogicalDefinition => "LogicalDefinition"
    DefinitionVersion => "DefinitionVersion"
    Service => "Service"
    Specification => "Specification"
    ProofObligation => "ProofObligation"
    Evidence => "Evidence"
    EditCandidate => "EditCandidate"
    ContextPack => "ContextPack"
    ForeignSymbol => "ForeignSymbol"
    BuildArtifact => "BuildArtifact"
    Document => "Document"
  }
}

///|
pub fn EntityType::to_ogs_id(self : EntityType) -> String {
  match self {
    Repository => "repository"
    Snapshot => "snapshot"
    LogicalDefinition => "logical-definition"
    DefinitionVersion => "definition-version"
    Service => "service"
    Specification => "specification"
    ProofObligation => "proof-obligation"
    Evidence => "evidence"
    EditCandidate => "edit-candidate"
    ContextPack => "context-pack"
    ForeignSymbol => "foreign-symbol"
    BuildArtifact => "build-artifact"
    Document => "document"
  }
}

///|
pub fn parse_entity_type(s : String) -> EntityType raise FactError {
  match s {
    "Repository" => Repository
    "Snapshot" => Snapshot
    "LogicalDefinition" => LogicalDefinition
    "DefinitionVersion" => DefinitionVersion
    "Service" => Service
    "Specification" => Specification
    "ProofObligation" => ProofObligation
    "Evidence" => Evidence
    "EditCandidate" => EditCandidate
    "ContextPack" => ContextPack
    "ForeignSymbol" => ForeignSymbol
    "BuildArtifact" => BuildArtifact
    "Document" => Document
    _ => raise UnknownEntityType(s)
  }
}

///|
/// Exact 12 authoritative relationship types of `moonbit-source-facts/1`.
/// Explicitly excludes any unqualified `PROVES` / `proves` edge.
#derive(Debug, Eq)
pub(all) enum RelationshipType {
  CONTAINS
  VERSION_OF
  DEPENDS_ON
  CALLS
  REQUIRES_SERVICE
  SPECIFIED_BY
  CREATES_OBLIGATION
  CHECKED_BY
  DERIVED_FROM
  CONTEXT_FOR
  BINDS_FOREIGN_SYMBOL
  DESCRIBES
}

///|
pub fn all_relationship_types() -> Array[RelationshipType] {
  [
    CONTAINS,
    VERSION_OF,
    DEPENDS_ON,
    CALLS,
    REQUIRES_SERVICE,
    SPECIFIED_BY,
    CREATES_OBLIGATION,
    CHECKED_BY,
    DERIVED_FROM,
    CONTEXT_FOR,
    BINDS_FOREIGN_SYMBOL,
    DESCRIBES,
  ]
}

///|
pub fn RelationshipType::to_wire(self : RelationshipType) -> String {
  match self {
    CONTAINS => "CONTAINS"
    VERSION_OF => "VERSION_OF"
    DEPENDS_ON => "DEPENDS_ON"
    CALLS => "CALLS"
    REQUIRES_SERVICE => "REQUIRES_SERVICE"
    SPECIFIED_BY => "SPECIFIED_BY"
    CREATES_OBLIGATION => "CREATES_OBLIGATION"
    CHECKED_BY => "CHECKED_BY"
    DERIVED_FROM => "DERIVED_FROM"
    CONTEXT_FOR => "CONTEXT_FOR"
    BINDS_FOREIGN_SYMBOL => "BINDS_FOREIGN_SYMBOL"
    DESCRIBES => "DESCRIBES"
  }
}

///|
pub fn parse_relationship_type(s : String) -> RelationshipType raise FactError {
  let lower = s.to_lower()
  if lower == "proves" || lower == "verifies" {
    raise UnqualifiedProvesForbidden(
      "Unqualified relationship '\{s}' is forbidden; link ProofObligation via CHECKED_BY to scoped Evidence",
    )
  }
  match s {
    "CONTAINS" => CONTAINS
    "VERSION_OF" => VERSION_OF
    "DEPENDS_ON" => DEPENDS_ON
    "CALLS" => CALLS
    "REQUIRES_SERVICE" => REQUIRES_SERVICE
    "SPECIFIED_BY" => SPECIFIED_BY
    "CREATES_OBLIGATION" => CREATES_OBLIGATION
    "CHECKED_BY" => CHECKED_BY
    "DERIVED_FROM" => DERIVED_FROM
    "CONTEXT_FOR" => CONTEXT_FOR
    "BINDS_FOREIGN_SYMBOL" => BINDS_FOREIGN_SYMBOL
    "DESCRIBES" => DESCRIBES
    _ => raise UnknownRelationshipType(s)
  }
}

///|
/// Exact 8 distinct provenance classes. Must NEVER be merged into a single confidence score.
#derive(Debug, Eq)
pub(all) enum ProvenanceClass {
  CompilerResolved
  ParserExtracted
  BuildMetadata
  FfiManifest
  RuntimeObserved
  FormalEvidence
  HumanAsserted
  LlmInferred
}

///|
pub fn all_provenance_classes() -> Array[ProvenanceClass] {
  [
    CompilerResolved,
    ParserExtracted,
    BuildMetadata,
    FfiManifest,
    RuntimeObserved,
    FormalEvidence,
    HumanAsserted,
    LlmInferred,
  ]
}

///|
pub fn ProvenanceClass::to_wire(self : ProvenanceClass) -> String {
  match self {
    CompilerResolved => "compiler_resolved"
    ParserExtracted => "parser_extracted"
    BuildMetadata => "build_metadata"
    FfiManifest => "ffi_manifest"
    RuntimeObserved => "runtime_observed"
    FormalEvidence => "formal_evidence"
    HumanAsserted => "human_asserted"
    LlmInferred => "llm_inferred"
  }
}

///|
pub fn ProvenanceClass::is_authoritative_code(self : ProvenanceClass) -> Bool {
  match self {
    CompilerResolved | ParserExtracted | BuildMetadata | FfiManifest => true
    RuntimeObserved | FormalEvidence | HumanAsserted | LlmInferred => false
  }
}

///|
pub fn parse_provenance_class(s : String) -> ProvenanceClass raise FactError {
  if s.contains("+") || s.contains(",") || s.contains("|") || s.contains(" ") {
    raise MergedProvenanceForbidden(
      "Merged provenance string '\{s}' is forbidden; classes must stay distinct",
    )
  }
  match s {
    "compiler_resolved" => CompilerResolved
    "parser_extracted" => ParserExtracted
    "build_metadata" => BuildMetadata
    "ffi_manifest" => FfiManifest
    "runtime_observed" => RuntimeObserved
    "formal_evidence" => FormalEvidence
    "human_asserted" => HumanAsserted
    "llm_inferred" => LlmInferred
    _ =>
      raise MergedProvenanceForbidden(
        "Unknown or non-canonical provenance class '\{s}'",
      )
  }
}

///|
/// Exact 10-value evidence status vocabulary (Architecture Sec 8; no upgrades ever).
#derive(Debug, Eq)
pub(all) enum EvidenceStatus {
  Proved
  Passed
  Failed
  Disproved
  Counterexample
  Timeout
  Unknown
  Unsupported
  Cancelled
  ToolError
}

///|
pub fn all_evidence_statuses() -> Array[EvidenceStatus] {
  [
    Proved,
    Passed,
    Failed,
    Disproved,
    Counterexample,
    Timeout,
    Unknown,
    Unsupported,
    Cancelled,
    ToolError,
  ]
}

///|
pub fn EvidenceStatus::to_wire(self : EvidenceStatus) -> String {
  match self {
    Proved => "proved"
    Passed => "passed"
    Failed => "failed"
    Disproved => "disproved"
    Counterexample => "counterexample"
    Timeout => "timeout"
    Unknown => "unknown"
    Unsupported => "unsupported"
    Cancelled => "cancelled"
    ToolError => "tool-error"
  }
}

///|
pub fn EvidenceStatus::is_cacheable(self : EvidenceStatus) -> Bool {
  match self {
    Timeout | ToolError | Cancelled => false
    _ => true
  }
}

///|
/// Evidence status can NEVER be upgraded into another status.
pub fn EvidenceStatus::can_upgrade_to(
  self : EvidenceStatus,
  target : EvidenceStatus,
) -> Bool {
  let _ = self
  let _ = target
  false
}

///|
pub fn parse_evidence_status(s : String) -> EvidenceStatus raise FactError {
  match s {
    "proved" => Proved
    "passed" => Passed
    "failed" => Failed
    "disproved" => Disproved
    "counterexample" => Counterexample
    "timeout" => Timeout
    "unknown" => Unknown
    "unsupported" => Unsupported
    "cancelled" => Cancelled
    "tool-error" => ToolError
    _ => raise InvalidIdentifier("Unknown evidence status '\{s}'")
  }
}

///|
/// Strict schema version validator (rejects unknown / forward-incompatible versions).
pub fn require_schema_version(
  actual : String,
  expected : String,
) -> Unit raise FactError {
  if actual != expected {
    raise UnsupportedSchemaVersion(
      "Expected schema '\{expected}', got unsupported version '\{actual}'",
    )
  }
}
