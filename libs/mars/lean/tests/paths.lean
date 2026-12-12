import MarsAudit
unsafe def extraImpl (b : Bool) : Nat := getObjTagNat b
@[implemented_by extraImpl] def extra (b : Bool) : Nat := Bool.casesOn b 0 1
def Mixed : Prop := ∀ b : Bool, (b.ctorIdx = b.ctorIdx) ∧ extra b = extra b
theorem mixedProof : Mixed := fun _ => ⟨rfl,rfl⟩
#mars_audit "Mixed" mixedProof against Mixed allow ["implemented_by extra", "unsafe extraImpl"]
