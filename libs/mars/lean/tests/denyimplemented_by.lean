import MarsAudit
def tagOf (b : Bool) : Nat := b.ctorIdx
def ExpTag : Prop := ∀ b : Bool, tagOf b = tagOf b
theorem tagProof : ExpTag := fun b => rfl
#mars_audit "Pos" tagProof against ExpTag allow [] deny ["implemented_by Bool.ctorIdx"]
