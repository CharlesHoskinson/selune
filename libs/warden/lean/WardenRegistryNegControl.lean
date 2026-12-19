/-
  Negative-control counterexamples and axiom-hygiene verification for
  `libs/warden/lean/WardenRegistryProofs.lean` (`Q09-02`, `W2-07`, `W2-15`).

  Compile `WardenRegistryProofs.lean` to `.olean` first, then run:
    `LEAN_PATH=<dir> elan run leanprover/lean4:v4.36.0 lean libs/warden/lean/WardenRegistryNegControl.lean`
-/
import WardenRegistryProofs

namespace WardenRegistryNegControl

open WardenRegistryProofs

/-- Defective registry action handler that forgets to guard `d.isCore` during `disableCheck`. -/
def brokenApplyAction {CheckId PackTag : Type}
    (reg : Registry CheckId PackTag) (disabled : List CheckId)
    (act : PackAction CheckId PackTag) : Registry CheckId PackTag × List CheckId :=
  match act with
  | PackAction.disableCheck _tag checkId _hasReason => (reg, checkId :: disabled)
  | _ => (reg, disabled)

/-- Defective handler resolution that trusts the caller-supplied `claimedNative` boolean
    (the exact W2-07 defect probed on `WD-SF-001`). -/
def brokenResolveHandler {CheckId PackTag : Type}
    (_reg : Registry CheckId PackTag) (_id : CheckId) (claimedNative : Bool) : Bool :=
  claimedNative

/-- Concrete counterexample 1: a broken registry allowing `disableCheck` on core checks
    violates `Q09-02` by disabling `WD-ATTR-001`. -/
theorem neg_broken_registry_disables_core_check :
    let res :=
      brokenApplyAction sampleRegistry []
        (PackAction.disableCheck SamplePackTag.crypto SampleCheckId.wdAttr001 true)
    lookupCheck sampleRegistry SampleCheckId.wdAttr001 = some coreAttrDef ∧
    coreAttrDef.isCore = true ∧
    isActive res.1 res.2 SampleCheckId.wdAttr001 = false := by
  exact ⟨rfl, rfl, rfl⟩

/-- Concrete counterexample 2: a broken handler resolver trusting caller-supplied
    `has_native_handler = true` credits unbacked overlay `WD-SF-001`, whereas the
    authoritative registry resolver and validator reject it. -/
theorem neg_broken_caller_flag_credits_unbacked_overlay :
    lookupCheck sampleRegistry SampleCheckId.wdSf001 = some unbackedOverlayDef ∧
    unbackedOverlayDef.hasNativeHandler = false ∧
    brokenResolveHandler sampleRegistry SampleCheckId.wdSf001 true = true ∧
    resolveHandler sampleRegistry SampleCheckId.wdSf001 true = false ∧
    validateOverlayClaim sampleRegistry SampleCheckId.wdSf001 true = false := by
  exact ⟨rfl, rfl, rfl, rfl, rfl⟩

#print axioms WardenRegistryProofs.registryProtectsCoreChecks
#print axioms WardenRegistryProofs.registryProtectsCoreChecks_witness
#print axioms WardenRegistryProofs.registryProtectsCoreChecks_drop
#print axioms WardenRegistryProofs.registryProtectsCoreChecks_drop_wf
#print axioms WardenRegistryProofs.registryProtectsCoreChecks_drop_not_dis
#print axioms WardenRegistryProofs.overlayCannotSpoofNativeHandler
#print axioms neg_broken_registry_disables_core_check
#print axioms neg_broken_caller_flag_credits_unbacked_overlay

end WardenRegistryNegControl
