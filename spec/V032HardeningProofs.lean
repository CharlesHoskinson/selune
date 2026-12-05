import Lean

/-!
  Standalone Lean 4.35.0 Model-Scope Proofs & Axiom Audit for Selûne v0.3.2 Hardening
  (`spec/V032HardeningProofs.lean`, `openspec/changes/selune-v032-hardening/`).

  Imports ONLY `Lean` core (ZERO `Quint`, ZERO `Veil`, ZERO `sorry`, ZERO custom axioms,
  ZERO `native_decide`). Every theorem depends ONLY on Lean's standard logical axioms
  (`[propext, Classical.choice, Quot.sound]`).

  Scope & Honesty Boundary:
  - These theorems establish **model-scope** invariants for `C04-R01` bound-nonce
    consistency (`verify_r_from_k` enforced => forged `r` rejected) and `V032-H-001`
    prefix-disjoint exact symbol matching (`objdump_audit` non-shadowing).
  - They do **NOT** promote any `status open` or `status blocked` implementation row
    in `openspec/changes/selune-v032-hardening/obligations.mars`.
-/

namespace V032HardeningProofs

/-! ==========================================================================
    Section 1: `C04-R01` Bound-Nonce Consistency (`verify_r_from_k` Enforced)
    ========================================================================== -/

/-- Model of the native signing-boundary consistency gate (`C04-R01`):
    when `verify_r_from_k = 0`, the consistency check between caller-supplied `r_supplied`
    and nonce-derived `r_bound` is skipped (accepting any `r_supplied`);
    when `verify_r_from_k ≠ 0`, admission holds iff `r_supplied = r_bound`. -/
def signBoundaryAccepts (verify_r_from_k r_bound r_supplied : Nat) : Prop :=
  verify_r_from_k = 0 ∨ r_supplied = r_bound

/-- An honest request with `r_supplied = r_bound` is admitted when `verify_r_from_k = 1`. -/
theorem signBoundaryAccepts_honest (r_bound : Nat) :
    signBoundaryAccepts 1 r_bound r_bound :=
  Or.inr rfl

/-- Model-scope `C04-R01` invariant: whenever `verify_r_from_k ≠ 0` (consistency check
    enforced) and `r_supplied ≠ r_bound` (forged `r`), the signing boundary rejects
    the request. -/
theorem mars_c04_r01_forged_r_rejected (verify_r_from_k r_bound r_supplied : Nat)
    (hVerify : verify_r_from_k ≠ 0)
    (hForged : r_supplied ≠ r_bound) :
    ¬ signBoundaryAccepts verify_r_from_k r_bound r_supplied := by
  intro hAcc
  rcases hAcc with hZero | hEq
  · exact hVerify hZero
  · exact hForged hEq

/-- Positive non-vacuity witness for `mars_c04_r01_forged_r_rejected`:
    `verify_r_from_k = 1`, `r_bound = 42`, `r_supplied = 43`. -/
theorem mars_c04_r01_forged_r_rejected_witness :
    ∃ (verify_r_from_k r_bound r_supplied : Nat),
      verify_r_from_k ≠ 0 ∧ r_supplied ≠ r_bound :=
  ⟨1, 42, 43, by decide, by decide⟩

/-- Premise-drop negative control (`verify_enforced`): setting `verify_r_from_k = 0`
    allows a forged `r_supplied = 43 ≠ 42 = r_bound` to pass the signing boundary,
    falsifying rejection. -/
theorem mars_c04_r01_drop_verify_enforced :
    ∃ (verify_r_from_k r_bound r_supplied : Nat),
      r_supplied ≠ r_bound ∧
      ¬ (verify_r_from_k ≠ 0) ∧
      ¬ (¬ signBoundaryAccepts verify_r_from_k r_bound r_supplied) :=
  ⟨0, 42, 43, by decide, fun h => h rfl, fun hNotAcc => hNotAcc (Or.inl rfl)⟩

/-- Premise-drop negative control (`forged_r`): when `r_supplied = r_bound = 42`
    with `verify_r_from_k = 1`, the request is legitimately accepted, falsifying
    unconditional rejection. -/
theorem mars_c04_r01_drop_forged_r :
    ∃ (verify_r_from_k r_bound r_supplied : Nat),
      verify_r_from_k ≠ 0 ∧
      ¬ (r_supplied ≠ r_bound) ∧
      ¬ (¬ signBoundaryAccepts verify_r_from_k r_bound r_supplied) :=
  ⟨1, 42, 42, by decide, fun h => h rfl, fun hNotAcc => hNotAcc (Or.inr rfl)⟩

/-! ==========================================================================
    Section 2: `V032-H-001` Exact Disassembly Symbol Matching (`objdump_audit`)
    ========================================================================== -/

/-- Byte-sequence ELF symbol identifier (`libs/silverfire_ct/objdump_audit.mbt`). -/
abbrev SymbolName := List Nat

/-- Exact ASCII bytes of `"fe9__secp__mul__small"` (`objdump_audit.mbt:179`). -/
def allowSymFe9Small : SymbolName :=
  [102, 101, 57, 95, 95, 115, 101, 99, 112, 95, 95, 109, 117, 108, 95, 95, 115, 109, 97, 108, 108]

/-- Exact ASCII bytes of `"__bounded"` suffix distinguishing the strict CT export. -/
def suffixBounded : SymbolName :=
  [95, 95, 98, 111, 117, 110, 100, 101, 100]

/-- Exact ASCII bytes of `"fe9__secp__mul__small__bounded"` (`objdump_audit.mbt:207`). -/
def strictSymFe9SmallBounded : SymbolName :=
  [102, 101, 57, 95, 95, 115, 101, 99, 112, 95, 95, 109, 117, 108, 95, 95, 115, 109, 97, 108, 108,
   95, 95, 98, 111, 117, 110, 100, 101, 100]

/-- Exact complete-symbol identity match (`objdump_audit` hardened mode). -/
def exactSymbolMatch (policySym candidateSym : SymbolName) : Prop :=
  policySym = candidateSym

/-- Prefix match (`objdump_audit` legacy bug where a prefix shadows extended symbols). -/
def prefixSymbolMatch (policySym candidateSym : SymbolName) : Prop :=
  ∃ suffix : SymbolName, candidateSym = policySym ++ suffix

/-- Symbol shadowing predicate under exact mode (`useExact = true`) vs prefix mode
    (`useExact = false`). -/
def symbolShadowed (useExact : Bool) (allowSym strictSym : SymbolName) : Prop :=
  match useExact with
  | true => exactSymbolMatch allowSym strictSym
  | false => prefixSymbolMatch allowSym strictSym

/-- Concrete demonstration of the legacy shadowing bug: `"fe9__secp__mul__small"` is a
    strict prefix of `"fe9__secp__mul__small__bounded"`. -/
theorem fe9_small_prefix_shadows_bounded :
    prefixSymbolMatch allowSymFe9Small strictSymFe9SmallBounded :=
  ⟨suffixBounded, rfl⟩

/-- Distinctness of `"fe9__secp__mul__small"` (21 bytes) and `"fe9__secp__mul__small__bounded"`
    (30 bytes). -/
theorem fe9_small_ne_bounded :
    allowSymFe9Small ≠ strictSymFe9SmallBounded := by
  decide

/-- Model-scope `V032-H-001` invariant: under exact symbol matching (`useExact = true`),
    no distinct allowlist symbol `allowSym ≠ strictSym` can shadow a required strict CT
    symbol `strictSym`. -/
theorem mars_objdump_exact_non_shadowing (useExact : Bool) (allowSym strictSym : SymbolName)
    (hExact : useExact = true)
    (hDistinct : allowSym ≠ strictSym) :
    ¬ symbolShadowed useExact allowSym strictSym := by
  subst hExact
  exact hDistinct

/-- Positive non-vacuity witness for `mars_objdump_exact_non_shadowing` using the exact
    `"fe9__secp__mul__small"` and `"fe9__secp__mul__small__bounded"` byte sequences. -/
theorem mars_objdump_exact_non_shadowing_witness :
    ∃ (useExact : Bool) (allowSym strictSym : SymbolName),
      useExact = true ∧ allowSym ≠ strictSym :=
  ⟨true, allowSymFe9Small, strictSymFe9SmallBounded, rfl, fe9_small_ne_bounded⟩

/-- Premise-drop negative control (`exact_mode`): disabling exact matching
    (`useExact = false`) lets `"fe9__secp__mul__small"` shadow
    `"fe9__secp__mul__small__bounded"` via suffix `"__bounded"`, falsifying non-shadowing. -/
theorem mars_objdump_drop_exact_mode :
    ∃ (useExact : Bool) (allowSym strictSym : SymbolName),
      allowSym ≠ strictSym ∧
      ¬ (useExact = true) ∧
      ¬ (¬ symbolShadowed useExact allowSym strictSym) :=
  ⟨false, allowSymFe9Small, strictSymFe9SmallBounded,
    fe9_small_ne_bounded, Bool.false_ne_true,
    fun hNotShad => hNotShad fe9_small_prefix_shadows_bounded⟩

/-- Premise-drop negative control (`distinct_symbols`): when the allowlist entry equals
    the strict CT symbol itself, exact matching matches it, falsifying non-shadowing. -/
theorem mars_objdump_drop_distinct_symbols :
    ∃ (useExact : Bool) (allowSym strictSym : SymbolName),
      useExact = true ∧
      ¬ (allowSym ≠ strictSym) ∧
      ¬ (¬ symbolShadowed useExact allowSym strictSym) :=
  ⟨true, strictSymFe9SmallBounded, strictSymFe9SmallBounded,
    rfl, fun h => h rfl, fun hNotShad => hNotShad rfl⟩

/-! ==========================================================================
    Section 3: Elaboration-Time Lean 4.35.0 Kernel Axiom & Completeness Audit
    ========================================================================== -/

open Lean in
def allowedAxioms : List Name := [``propext, ``Classical.choice, ``Quot.sound]

open Lean in
def auditedTheorems : List Name := [
  `V032HardeningProofs.signBoundaryAccepts_honest,
  `V032HardeningProofs.mars_c04_r01_forged_r_rejected,
  `V032HardeningProofs.mars_c04_r01_forged_r_rejected_witness,
  `V032HardeningProofs.mars_c04_r01_drop_verify_enforced,
  `V032HardeningProofs.mars_c04_r01_drop_forged_r,
  `V032HardeningProofs.fe9_small_prefix_shadows_bounded,
  `V032HardeningProofs.fe9_small_ne_bounded,
  `V032HardeningProofs.mars_objdump_exact_non_shadowing,
  `V032HardeningProofs.mars_objdump_exact_non_shadowing_witness,
  `V032HardeningProofs.mars_objdump_drop_exact_mode,
  `V032HardeningProofs.mars_objdump_drop_distinct_symbols
]

open Lean in
#eval show MetaM Unit from do
  let env ← getEnv
  for decl in auditedTheorems do
    if !env.contains decl then
      throwError "V032HardeningProofs: missing expected theorem {decl}"
    let axioms ← Lean.collectAxioms decl
    for ax in axioms do
      if ax == ``sorryAx then
        throwError "V032HardeningProofs: forbidden sorryAx found in {decl}"
      if !allowedAxioms.contains ax then
        throwError "V032HardeningProofs: non-standard axiom {ax} found in {decl}"
  IO.println s!"V032_HARDENING_PROOF_AUDIT_OK: {auditedTheorems.length}/{auditedTheorems.length} theorems verified; axioms subset [propext, Classical.choice, Quot.sound]; 0 sorry"

end V032HardeningProofs
