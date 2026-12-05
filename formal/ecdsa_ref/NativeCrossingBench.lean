module

@[expose] public section

/-! 100,000 passes over 79 inputs using UInt64 remainder; one checksum output. -/

def bench (inputs : Array UInt64) : UInt64 := Id.run do
  let mut checksum := 0
  for _ in [0:100000] do
    for x in inputs do
      checksum := checksum + x % 67
  return checksum

def main : IO Unit := do
  let seed := (← IO.getEnv "CROSSING_BENCH_SEED").getD "0"
  let mut inputs : Array UInt64 := #[]
  for x in [0:79] do
    inputs := inputs.push (UInt64.ofNat ((x + seed.toNat!) % 79))
  IO.println (bench inputs)
