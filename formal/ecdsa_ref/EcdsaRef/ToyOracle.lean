module

public import EcdsaRef
public meta import EcdsaRef
public meta import Mathlib.Data.ZMod.Defs

@[expose] public section

/-!
# Executable toy-curve oracle

The familiar curve `y² = x³ + 2x + 2` over `ZMod 17` has a subgroup generated
by `(5,1)` of order 19. The actual point operations are Mathlib's simple affine
formulas. This is for validating the architecture before a secp256k1 oracle.
-/

namespace EcdsaRef.ToyOracle

instance : Fact (Nat.Prime 17) := ⟨by decide⟩
instance : Fact (Nat.Prime 19) := ⟨by decide⟩

def W : WeierstrassCurve.Affine (ZMod 17) :=
  { a₁ := 0, a₂ := 0, a₃ := 0, a₄ := 2, a₆ := 2 }

def G : W.Point :=
  .some 5 1 (by
    rw [W.nonsingular_iff', W.equation_iff']
    decide)

/-- A scalar acts by repeated point addition; Mathlib computes this with its
    affine group law. The `ZMod 19` to point-group action is made explicit. -/
def mulG (k : ZMod 19) : W.Point := k.val • G

def xScalar? (P : W.Point) : Option (ZMod 19) :=
  (EcdsaRef.pointX? (Fp := ZMod 17) (W := W) P).map
    (EcdsaRef.coordToScalar 17 19)

def sign? (d k z : ZMod 19) : Option (EcdsaRef.Signature (ZMod 19)) := do
  if d == 0 || k == 0 then none else
    let r ← xScalar? (mulG k)
    if r == 0 then none else
      let sig := EcdsaRef.sign d k z r
      if sig.s == 0 then none else some sig

def verify (Q : W.Point) (z : ZMod 19)
    (sig : EcdsaRef.Signature (ZMod 19)) : Bool :=
  sig.r != 0 && sig.s != 0 &&
    xScalar? (((z * sig.s⁻¹).val • G) + ((sig.r * sig.s⁻¹).val • Q)) == some sig.r

def exampleSig : Option (EcdsaRef.Signature (ZMod 19)) := sign? 3 2 7

#eval (xScalar? (mulG 3)).map ZMod.val
#eval exampleSig.map (fun sig => (sig.r.val, sig.s.val))
#eval exampleSig.map (verify (mulG 3) 7)

end EcdsaRef.ToyOracle
