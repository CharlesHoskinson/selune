module

public import NativeCrossing.Core

@[expose] public section

/-! 100,000 passes over the same 79 canonical coordinates; one checksum output. -/

def bench (inputs : Array Nat) : Nat := Id.run do
  let mut checksum := 0
  for _ in [0:100000] do
    for x in inputs do
      checksum := checksum + NativeCrossing.toy x
  return checksum

def main : IO Unit := do
  let seed := (← IO.getEnv "CROSSING_BENCH_SEED").getD "0"
  let mut inputs : Array Nat := #[]
  for x in [0:79] do
    inputs := inputs.push ((x + seed.toNat!) % 79)
  IO.println (bench inputs)
