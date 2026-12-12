import MarsAudit
unsafe def extraImpl (b : Bool) : Nat := getObjTagNat b
@[implemented_by extraImpl] def extra (b : Bool) : Nat := Bool.casesOn b 0 1
def Standalone : Prop := ∀ b : Bool, extra b = extra b
theorem standaloneProof : Standalone := fun _ => rfl
#mars_audit "Standalone" standaloneProof against Standalone allow ["implemented_by extra", "unsafe extraImpl"]
