import EcdsaRef

/-! Emit every canonical `Fp79 -> Fn67` crossing as one decimal value per line. -/

def main : IO Unit := do
  for i in [0:79] do
    let x : ZMod 79 := i
    IO.println (EcdsaRef.coordToScalar 79 67 x).val
