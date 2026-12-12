import MarsAudit
inductive Solo where | only
unsafe def Solo.ctorIdx._impl (x : Solo) : Nat := getObjTagNat x
attribute [implemented_by Solo.ctorIdx._impl] Solo.ctorIdx
def ExpSolo : Prop := ∀ x : Solo, Solo.ctorIdx x = Solo.ctorIdx x
theorem soloProof : ExpSolo := fun _ => rfl
#mars_audit "Solo" soloProof against ExpSolo allow []
