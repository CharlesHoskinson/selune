import MarsAudit
inductive Single where | singleton
@[extern "test_marker"] def Single.ctorIdx._impl (x : Single) : Single := x
def Exp : Prop := ∀ x : Single, Single.ctorIdx._impl x = x
theorem eqSingle : Exp := fun _ => rfl
#mars_audit "Single" eqSingle against Exp allow []
