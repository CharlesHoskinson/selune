module

public import NativeCrossing.Core

@[expose] public section

/-! 100,000 passes over the same 79 canonical coordinates; one checksum output. -/

def bench (seed : Nat) : Nat := Id.run do
  let mut checksum := 0
  for _ in [0:100000] do
    for x in [0:79] do
      checksum := checksum + NativeCrossing.toy (x + seed)
  return checksum

def main : IO Unit := do
  let seed := (← IO.getEnv "CROSSING_BENCH_SEED").getD "0"
  IO.println (bench seed.toNat!)
