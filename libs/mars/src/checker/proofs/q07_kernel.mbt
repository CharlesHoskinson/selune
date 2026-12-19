///|
/// Pure `moon prove`-verified Q07 Host Language Adapter & Contract Row IR kernel
/// (`hoskinson/agentic_mars/src/checker/proofs`).
///
/// Imported and called directly by production `libs/mars/src/checker/q07_contract_ir.mbt`
/// where every return value directly governs the accept/reject decision
/// (WD-SF-007, WD-SF-008, WD-SF-009).

///|
/// Pure MoonBit control plane compliance kernel (`Q07-01`):
pub fn q07_control_plane_moonbit_only_admissible(
  module_count : Int,
  moon_mod_count : Int,
  mbt_module_count : Int,
  non_moonbit_violation_count : Int,
) -> Bool where {
  proof_require: nonneg_count(module_count) &&
    nonneg_count(moon_mod_count) &&
    nonneg_count(mbt_module_count) &&
    nonneg_count(non_moonbit_violation_count),
  proof_ensure: res => res ==
    (module_count > 0 &&
    moon_mod_count == module_count &&
    mbt_module_count == module_count &&
    non_moonbit_violation_count == 0) &&
    (!(module_count == 0) || !res) &&
    (!(non_moonbit_violation_count > 0) || !res),
} {
  module_count > 0 &&
  moon_mod_count == module_count &&
  mbt_module_count == module_count &&
  non_moonbit_violation_count == 0
}

///|
/// Uniform `LanguageAdapter` boundary kernel (`Q07-02`):
pub fn q07_language_adapter_boundary_admissible(
  has_registered_adapter : Bool,
  dispatches_via_trait : Bool,
  direct_coupling_count : Int,
) -> Bool where {
  proof_require: nonneg_count(direct_coupling_count),
  proof_ensure: res => res ==
    (has_registered_adapter &&
    dispatches_via_trait &&
    direct_coupling_count == 0) &&
    (has_registered_adapter || !res) &&
    (dispatches_via_trait || !res) &&
    (!(direct_coupling_count > 0) || !res),
} {
  has_registered_adapter &&
  dispatches_via_trait &&
  direct_coupling_count == 0
}

///|
/// v1.0.0 release adapter completeness kernel (`Q07-03`):
pub fn q07_release_adapters_admissible(
  has_moonbit : Bool,
  moonbit_self_check_ok : Bool,
  has_jasmin : Bool,
  jasmin_self_check_ok : Bool,
) -> Bool where {
  proof_ensure: res => res ==
    (has_moonbit &&
    moonbit_self_check_ok &&
    has_jasmin &&
    jasmin_self_check_ok) &&
    (has_moonbit || !res) &&
    (moonbit_self_check_ok || !res) &&
    (has_jasmin || !res) &&
    (jasmin_self_check_ok || !res),
} {
  has_moonbit &&
  moonbit_self_check_ok &&
  has_jasmin &&
  jasmin_self_check_ok
}

///|
/// Strict WhyML contract row rejection kernel (`Q07-09`):
pub fn q07_whyml_format_rejected(
  is_canonical_schema : Bool,
  has_whyml_marker : Bool,
) -> Bool where {
  proof_ensure: res => res == (is_canonical_schema && !has_whyml_marker) &&
    (is_canonical_schema || !res) &&
    (!has_whyml_marker || !res),
} {
  is_canonical_schema && !has_whyml_marker
}

///|
/// Language-neutral `ContractRowIR` completeness & integrity kernel
/// (`Q07-04`, `Q07-05`, `Q07-09`):
pub fn q07_contract_row_ir_admissible(
  is_canonical_schema : Bool,
  has_whyml_marker : Bool,
  identity_complete : Bool,
  semantic_complete : Bool,
  contract_digest_matches : Bool,
) -> Bool where {
  proof_ensure: res => res ==
    (is_canonical_schema &&
    !has_whyml_marker &&
    identity_complete &&
    semantic_complete &&
    contract_digest_matches) &&
    (is_canonical_schema || !res) &&
    (!has_whyml_marker || !res) &&
    (identity_complete || !res) &&
    (semantic_complete || !res) &&
    (contract_digest_matches || !res),
} {
  q07_whyml_format_rejected(is_canonical_schema, has_whyml_marker) &&
  identity_complete &&
  semantic_complete &&
  contract_digest_matches
}

///|
/// Prover adapter goal projection kernel (`Q07-06`, `Q07-09`):
pub fn q07_prover_goal_projection_admissible(
  row_valid : Bool,
  backend_supported : Bool,
  structured_ir_emitted : Bool,
  identity_preserved : Bool,
  pre_count_src : Int,
  pre_count_proj : Int,
  post_count_src : Int,
  post_count_proj : Int,
  has_whyml_marker : Bool,
) -> Bool where {
  proof_require: nonneg_count(pre_count_src) &&
    nonneg_count(pre_count_proj) &&
    nonneg_count(post_count_src) &&
    nonneg_count(post_count_proj),
  proof_ensure: res => res ==
    (row_valid &&
    backend_supported &&
    structured_ir_emitted &&
    identity_preserved &&
    pre_count_proj == pre_count_src &&
    post_count_src > 0 &&
    post_count_proj == post_count_src &&
    !has_whyml_marker) &&
    (row_valid || !res) &&
    (backend_supported || !res) &&
    (structured_ir_emitted || !res) &&
    (identity_preserved || !res) &&
    (!(pre_count_proj != pre_count_src) || !res) &&
    (!(post_count_src == 0) || !res) &&
    (!(post_count_proj != post_count_src) || !res) &&
    (!has_whyml_marker || !res),
} {
  row_valid &&
  backend_supported &&
  structured_ir_emitted &&
  identity_preserved &&
  pre_count_proj == pre_count_src &&
  post_count_src > 0 &&
  post_count_proj == post_count_src &&
  !has_whyml_marker
}

///|
/// Per-definition translation check kernel (`Q07-07`):
pub fn q07_definition_translation_admissible(
  has_translation_check : Bool,
  row_id_matches : Bool,
  alias_matches : Bool,
  signature_matches : Bool,
  interface_digest_matches : Bool,
  contract_digest_matches : Bool,
  goal_digest_matches : Bool,
  check_digest_matches : Bool,
  pre_count_src : Int,
  pre_count_proj : Int,
  post_count_src : Int,
  post_count_proj : Int,
  preconditions_exact : Bool,
  postconditions_exact : Bool,
) -> Bool where {
  proof_require: nonneg_count(pre_count_src) &&
    nonneg_count(pre_count_proj) &&
    nonneg_count(post_count_src) &&
    nonneg_count(post_count_proj),
  proof_ensure: res => res ==
    (has_translation_check &&
    row_id_matches &&
    alias_matches &&
    signature_matches &&
    interface_digest_matches &&
    contract_digest_matches &&
    goal_digest_matches &&
    check_digest_matches &&
    pre_count_proj == pre_count_src &&
    post_count_src > 0 &&
    post_count_proj == post_count_src &&
    preconditions_exact &&
    postconditions_exact) &&
    (has_translation_check || !res) &&
    (row_id_matches || !res) &&
    (alias_matches || !res) &&
    (signature_matches || !res) &&
    (interface_digest_matches || !res) &&
    (contract_digest_matches || !res) &&
    (goal_digest_matches || !res) &&
    (check_digest_matches || !res) &&
    (!(pre_count_proj != pre_count_src) || !res) &&
    (!(post_count_src == 0) || !res) &&
    (!(post_count_proj != post_count_src) || !res) &&
    (preconditions_exact || !res) &&
    (postconditions_exact || !res),
} {
  has_translation_check &&
  row_id_matches &&
  alias_matches &&
  signature_matches &&
  interface_digest_matches &&
  contract_digest_matches &&
  goal_digest_matches &&
  check_digest_matches &&
  pre_count_proj == pre_count_src &&
  post_count_src > 0 &&
  post_count_proj == post_count_src &&
  preconditions_exact &&
  postconditions_exact
}

///|
/// Caller-to-callee interface digest binding kernel (`Q07-08`):
pub fn q07_caller_interface_binding_admissible(
  callee_found : Bool,
  uses_interface_digest_kind : Bool,
  uses_body_digest_kind : Bool,
  has_nonempty_digests : Bool,
  interface_digest_matches : Bool,
  contract_digest_matches : Bool,
  cites_callee_body_digest : Bool,
) -> Bool where {
  proof_ensure: res => res ==
    (callee_found &&
    uses_interface_digest_kind &&
    !uses_body_digest_kind &&
    has_nonempty_digests &&
    interface_digest_matches &&
    contract_digest_matches &&
    !cites_callee_body_digest) &&
    (callee_found || !res) &&
    (uses_interface_digest_kind || !res) &&
    (!uses_body_digest_kind || !res) &&
    (has_nonempty_digests || !res) &&
    (interface_digest_matches || !res) &&
    (contract_digest_matches || !res) &&
    (!cites_callee_body_digest || !res),
} {
  callee_found &&
  uses_interface_digest_kind &&
  !uses_body_digest_kind &&
  has_nonempty_digests &&
  interface_digest_matches &&
  contract_digest_matches &&
  !cites_callee_body_digest
}

///|
/// Aggregate caller binding decision kernel (`Q07-08`):
pub fn q07_caller_binding_aggregate_admissible(
  caller_row_valid : Bool,
  unbound_uses_count : Int,
  rejected_dep_count : Int,
) -> Bool where {
  proof_require: nonneg_count(unbound_uses_count) &&
    nonneg_count(rejected_dep_count),
  proof_ensure: res => res ==
    (caller_row_valid &&
    unbound_uses_count == 0 &&
    rejected_dep_count == 0) &&
    (caller_row_valid || !res) &&
    (!(unbound_uses_count > 0) || !res) &&
    (!(rejected_dep_count > 0) || !res),
} {
  caller_row_valid && unbound_uses_count == 0 && rejected_dep_count == 0
}
