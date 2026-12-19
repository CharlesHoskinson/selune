///|
/// Pure `moon prove`-verified Q07 Host Language Adapter & Contract Row IR kernel
/// (`hoskinson/formal_bridge/proofs`).
///
/// Imported and called directly by production `libs/formal_bridge/contract_ir.mbt`
/// where every return value directly governs the accept/reject decision
/// (WD-SF-007, WD-SF-008, WD-SF-009).
/// Zero external imports, zero `proof_axiomatized` assumptions.

///|
/// Pure MoonBit control plane compliance kernel (`Q07-01`):
/// Admits a control-plane scan iff at least one control-plane module was inspected,
/// every module carries a `moon.mod` and `.mbt` sources, and zero non-MoonBit
/// control-plane source/script violations exist.
pub fn control_plane_moonbit_only_admissible(
  module_count : Int,
  moon_mod_count : Int,
  mbt_module_count : Int,
  non_moonbit_violation_count : Int,
) -> Bool where {
  proof_require: nonneg_q07(module_count) &&
    nonneg_q07(moon_mod_count) &&
    nonneg_q07(mbt_module_count) &&
    nonneg_q07(non_moonbit_violation_count),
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
/// Admits target-language integration iff a registered adapter handles the target,
/// dispatch runs through the `LanguageAdapter` trait boundary, and zero hard-coded
/// direct-language coupling branches bypass the interface.
pub fn language_adapter_boundary_admissible(
  has_registered_adapter : Bool,
  dispatches_via_trait : Bool,
  direct_coupling_count : Int,
) -> Bool where {
  proof_require: nonneg_q07(direct_coupling_count),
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
/// Requires BOTH the MoonBit adapter AND the Jasmin adapter to be shipped in
/// the release registry and to pass their adapter self-checks.
pub fn release_adapters_admissible(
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
/// Admits a contract row format iff it uses the canonical language-neutral
/// `silverfire-contract-ir/1` schema AND contains zero WhyML format markers.
pub fn whyml_format_rejected_kernel(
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
/// Admits a row iff the format is canonical and WhyML-free, all Q07-04 identity
/// fields are non-empty and well-formed, all Q07-05 semantic fields are complete,
/// and the recomputed canonical SHA-256 `contract_digest` matches exactly.
pub fn contract_row_ir_admissible(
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
  whyml_format_rejected_kernel(is_canonical_schema, has_whyml_marker) &&
  identity_complete &&
  semantic_complete &&
  contract_digest_matches
}

///|
/// Prover adapter goal projection kernel (`Q07-06`, `Q07-09`):
/// Rejects unprojected raw prover text, WhyML-contaminated payloads, invalid rows,
/// unsupported backends, lost identity bindings, or dropped preconditions/guarantees.
pub fn prover_goal_projection_admissible(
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
  proof_require: nonneg_q07(pre_count_src) &&
    nonneg_q07(pre_count_proj) &&
    nonneg_q07(post_count_src) &&
    nonneg_q07(post_count_proj),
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
/// Verifies that a projected goal carries a present per-definition translation
/// check binding its row id, stable goal alias, signature, interface digest,
/// canonical contract digest, projected goal digest, check self-digest, and
/// exact precondition/postcondition preservation without silent drops.
pub fn definition_translation_admissible(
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
  proof_require: nonneg_q07(pre_count_src) &&
    nonneg_q07(pre_count_proj) &&
    nonneg_q07(post_count_src) &&
    nonneg_q07(post_count_proj),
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
/// Admits a caller dependency reference iff the callee row exists, the reference
/// explicitly binds by `interface_digest` (never `body_digest`), carries non-empty
/// canonical digests (never name-only), matches the callee's canonical
/// `interface_digest` and `contract_digest`, and does not cite the callee's body digest.
/// Body-only edits that preserve interface & contract digests stay admitted.
pub fn caller_interface_binding_admissible(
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
/// Fails closed if the caller row itself is invalid, any `uses`/`uses_any`
/// reference lacks a digest-bound dependency entry, or any dependency was rejected.
pub fn caller_binding_aggregate_admissible(
  caller_row_valid : Bool,
  unbound_uses_count : Int,
  rejected_dep_count : Int,
) -> Bool where {
  proof_require: nonneg_q07(unbound_uses_count) &&
    nonneg_q07(rejected_dep_count),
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
