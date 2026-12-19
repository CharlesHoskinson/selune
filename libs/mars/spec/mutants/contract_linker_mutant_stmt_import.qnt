// Single-fault mutant 3 for Q11 contract_linker (Q11-23 violation):
// Permits a statement module to import a proof module instead of rejecting it!
// MUST be killed ([violation]) by `inv_q11_23_statement_no_proof_import`.
module contract_linker_mutant_stmt_import {
  pure val MODULE_ROLES = Set("statement", "proof")

  var violated_q11_23_stmt_imported_proof: bool

  action init = {
    violated_q11_23_stmt_imported_proof' = false
  }

  action step = {
    nondet src_role = MODULE_ROLES.oneOf()
    nondet dst_role = MODULE_ROLES.oneOf()
    // PLANTED MUTANT FAULT (Q11-23): permits statement -> proof import!
    val allowed = true
    val bad_allow = allowed and src_role == "statement" and dst_role == "proof"
    val next_v = violated_q11_23_stmt_imported_proof or bad_allow
    violated_q11_23_stmt_imported_proof' = next_v
  }

  val inv_q11_23_statement_no_proof_import = not(violated_q11_23_stmt_imported_proof)
}
