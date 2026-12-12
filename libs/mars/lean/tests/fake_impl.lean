import MarsAudit
set_option genCtorIdx false in
inductive Pair2 where | left | right
unsafe def Pair2.ctorIdx._impl (_x : Pair2) : Nat := 0
def Pair2.ctorIdx (_x : Pair2) : Nat := 0
attribute [implemented_by Pair2.ctorIdx._impl] Pair2.ctorIdx
def ExpPair2 : Prop := ∀ x : Pair2, Pair2.ctorIdx x = Pair2.ctorIdx x
theorem pair2Proof : ExpPair2 := fun _ => rfl
#mars_audit "Pair2" pair2Proof against ExpPair2 allow []
