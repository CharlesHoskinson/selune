import MarsAudit
unsafe def extraImpl (b : Bool) : Nat := getObjTagNat b
@[implemented_by extraImpl] def extra (b : Bool) : Nat := Bool.casesOn b 0 1
def Mixed : Prop := ∀ b : Bool, extra b = extra b ∧ (b.ctorIdx = b.ctorIdx)
theorem mixedProof : Mixed := fun _ => ⟨rfl,rfl⟩
#mars_audit "Mixed" mixedProof against Mixed allow ["implemented_by extra", "unsafe extraImpl"]
