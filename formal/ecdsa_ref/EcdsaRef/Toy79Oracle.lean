module

public import EcdsaRef
public meta import EcdsaRef
public meta import Mathlib.Data.ZMod.Defs

@[expose] public section

/-!
# Executable `Fp79` / `Fn67` oracle

This mirrors Selûne's pinned `toy_f79_b7` curve and its test vector. Mathlib
provides the affine point group; the field moduli remain distinct. The
explicit nonce is a reference input, not a replacement for RFC 6979.
-/

namespace EcdsaRef.Toy79Oracle

instance : Fact (Nat.Prime 79) := ⟨by decide⟩
instance : Fact (Nat.Prime 67) := ⟨by decide⟩

def W : WeierstrassCurve.Affine (ZMod 79) :=
  { a₁ := 0, a₂ := 0, a₃ := 0, a₄ := 0, a₆ := 7 }

def G : W.Point :=
  .some 1 18 (by
    rw [W.nonsingular_iff', W.equation_iff']
    decide)

def mulG (k : ZMod 67) : W.Point := k.val • G

def xScalar? (P : W.Point) : Option (ZMod 67) :=
  (EcdsaRef.pointX? (Fp := ZMod 79) (W := W) P).map
    (EcdsaRef.coordToScalar 79 67)

def sign? (d k z : ZMod 67) : Option (EcdsaRef.Signature (ZMod 67)) := do
  if d == 0 || k == 0 then none else
    let r ← xScalar? (mulG k)
    if r == 0 then none else
      let sig := EcdsaRef.sign d k z r
      if sig.s == 0 then none else some sig

def verify (Q : W.Point) (z : ZMod 67)
    (sig : EcdsaRef.Signature (ZMod 67)) : Bool :=
  sig.r != 0 && sig.s != 0 &&
    xScalar? (((z * sig.s⁻¹).val • G) + ((sig.r * sig.s⁻¹).val • Q)) == some sig.r

def pinnedSig : Option (EcdsaRef.Signature (ZMod 67)) := sign? 23 10 7

#eval pinnedSig.map (fun sig => (sig.r.val, sig.s.val))
#eval pinnedSig.map (verify (mulG 23) 7)

end EcdsaRef.Toy79Oracle
