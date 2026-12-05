module

@[expose] public section

/-!
Small native execution kernel. It deliberately imports no Mathlib code, while
`EcdsaRef.ScalarCrossing` proves its value agrees with the Mathlib reference.
-/

namespace NativeCrossing

def toy (x : Nat) : Nat := x % 67

end NativeCrossing

def main : IO Unit := do
  for i in [0:79] do
    IO.println (NativeCrossing.toy i)
