import MarsAudit
def tagBool (b : Bool) : Nat := b.ctorIdx
def tagList (xs : List Nat) : Nat := xs.ctorIdx
def tagOption (o : Option Nat) : Nat := o.ctorIdx
def ExpBool : Prop := ∀ b : Bool, tagBool b = tagBool b
def ExpList : Prop := ∀ xs : List Nat, tagList xs = tagList xs
def ExpOption : Prop := ∀ o : Option Nat, tagOption o = tagOption o
theorem tagBoolProof : ExpBool := fun _ => rfl
theorem tagListProof : ExpList := fun _ => rfl
theorem tagOptionProof : ExpOption := fun _ => rfl
#mars_audit "Bool" tagBoolProof against ExpBool allow []
#mars_audit "List" tagListProof against ExpList allow []
#mars_audit "Option" tagOptionProof against ExpOption allow []
