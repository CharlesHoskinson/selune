// Single-fault mutant 2 for Q11 contract_linker (Q11-25 violation):
// Ignores open soundness faults on a used Backend and allows release to pass!
// MUST be killed ([violation]) by `inv_q11_25_open_used_backend_blocks`.
module contract_linker_mutant_soundness {
  pure val BACKENDS = Set("lean", "moon_prove", "easycrypt", "quint", "cbmc")

  var open_fault_backends: Set[str]
  var violated_q11_25_open_backend_released: bool

  action init = all {
    open_fault_backends' = Set(),
    violated_q11_25_open_backend_released' = false,
  }

  action append_fault = {
    nondet b = BACKENDS.oneOf()
    all {
      open_fault_backends' = open_fault_backends.union(Set(b)),
      violated_q11_25_open_backend_released' = violated_q11_25_open_backend_released,
    }
  }

  action eval_release_link = {
    nondet used_backend = BACKENDS.oneOf()
    // PLANTED MUTANT FAULT (Q11-25): drops open_fault_backends check and emits "passed"!
    val verdict = "passed"
    val v_q11_25 = open_fault_backends.contains(used_backend) and (verdict != "failed")
    val next_v = violated_q11_25_open_backend_released or v_q11_25
    all {
      open_fault_backends' = open_fault_backends,
      violated_q11_25_open_backend_released' = next_v,
    }
  }

  action step = any {
    append_fault,
    eval_release_link,
  }

  val inv_q11_25_open_used_backend_blocks = not(violated_q11_25_open_backend_released)
}
