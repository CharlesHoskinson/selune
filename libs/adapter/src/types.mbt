///| Pure MoonBit 1.0 RC1 types for Selune Language & Library Plugin Adapters.

///|
#derive(Debug, Eq)
pub(all) enum TrustTier {
  TierACompiler
  TierBLspScip
  TierCTreesitter
}

///|
pub fn TrustTier::as_str(self : TrustTier) -> String {
  match self {
    TierACompiler => "tier_a_compiler"
    TierBLspScip => "tier_b_lsp_scip"
    TierCTreesitter => "tier_c_treesitter"
  }
}

///|
pub fn TrustTier::priority(self : TrustTier) -> Int {
  match self {
    TierACompiler => 0
    TierBLspScip => 1
    TierCTreesitter => 2
  }
}

///|
pub fn parse_trust_tier(raw : String) -> TrustTier? {
  match raw {
    "tier_a_compiler" => Some(TierACompiler)
    "tier_b_lsp_scip" => Some(TierBLspScip)
    "tier_c_treesitter" => Some(TierCTreesitter)
    _ => None
  }
}

///|
#derive(Debug, Eq)
pub(all) struct IdentityMapping {
  logical_def_id_scheme : String
  logical_def_id_example : String
  logical_def_id_deterministic : Bool
  interface_digest_prefix : String
  interface_digest_source : String
  body_digest_prefix : String
  body_digest_source : String
  body_ignores_whitespace_comments : Bool
  body_preserves_nominal_types : Bool
}

///|
#derive(Debug, Eq)
pub(all) struct LanguageAdapter {
  adapter_id : String
  language : String
  display_name : String
  version : String
  extensions : Array[String]
  manifest_files : Array[String]
  trust_tier : TrustTier
  default_provenance : String
  identity_mapping : IdentityMapping
  lsp_command : String
  lsp_args : Array[String]
  lsp_optional : Bool
  fact_extractor_kind : String
  fact_extractor_command : String
  check_cmd : Array[String]
  test_cmd : Array[String]
  supported_ops : Array[String]
  read_set_supported : Bool
  pass_status : String
  no_silent_upgrades : Bool
  raw_sha256 : String
}

///|
#derive(Debug, Eq)
pub(all) struct LibraryTrustBoundary {
  untrusted : Bool
  advisory_only : Bool
  authoritative_commit_gate : Bool
  prompt_injection_filter : Bool
  source_wins_on_conflict : Bool
  provenance : String
  context_pack_channel : String
}

///|
#derive(Debug, Eq)
pub(all) struct LibraryAdapter {
  adapter_id : String
  library : String
  display_name : String
  version : String
  library_version_pin : String
  languages : Array[String]
  source_kind : String
  channels_count : Int
  max_tokens_per_query : Int
  trust_boundary : LibraryTrustBoundary
  raw_sha256 : String
}

///|
#derive(Debug, Eq)
pub(all) struct AgentAdapter {
  adapter_id : String
  cli : String
  vendor : String
  display_name : String
  version : String
  config_files_count : Int
  mcp_server_name : String
  mcp_transports : Array[String]
  mcp_mode : String
  mcp_protocol_version : String
  hooks_supported : Bool
  hooks_payload_casing : String
  install_script : String
  verification_command : String
  raw_sha256 : String
}

///|
#derive(Debug, Eq)
pub(all) enum ParsedAdapter {
  Lang(LanguageAdapter)
  Lib(LibraryAdapter)
  Agent(AgentAdapter)
}

///|
#derive(Debug, Eq)
pub(all) struct ValidationError {
  code : String
  field : String
  message : String
}

///|
#derive(Debug, Eq)
pub(all) struct ValidationReport {
  ok : Bool
  path : String
  kind : String
  adapter_id : String
  digest : String
  errors : Array[ValidationError]
}

///|
#derive(Debug, Eq)
pub(all) struct AdapterRegistry {
  languages : Array[LanguageAdapter]
  libraries : Array[LibraryAdapter]
  agents : Array[AgentAdapter]
}
