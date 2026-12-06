module

public import FixedField9

@[expose] public section

namespace FixedField9Check

def next (x : UInt64) : UInt64 := x * 6364136223846793005 + 1442695040888963407

def nextValue (seed : UInt64) : UInt64 × Nat := Id.run do
  let mut state := seed
  let mut value := 0
  for i in [0:4] do
    state := next state
    value := value + state.toNat * 2 ^ (64 * i)
  return (state, value % FixedField9.modulus)

def checkPair (a b : Nat) : IO Unit := do
  let fa := FixedField9.ofNat a
  let fb := FixedField9.ofNat b
  if FixedField9.toNat (FixedField9.add fa fb) != (a + b) % FixedField9.modulus then
    throw <| IO.userError s!"Fe9 addition mismatch: {a}, {b}"
  if FixedField9.toNat (FixedField9.sub fa fb) !=
      (a + FixedField9.modulus - b) % FixedField9.modulus then
    throw <| IO.userError s!"Fe9 subtraction mismatch: {a}, {b}"
  if FixedField9.toNat (FixedField9.mul fa fb) != (a * b) % FixedField9.modulus then
    throw <| IO.userError s!"Fe9 multiplication mismatch: {a}, {b}"
  if FixedField9.toNat (FixedField9.sqr fa) != (a * a) % FixedField9.modulus then
    throw <| IO.userError s!"Fe9 squaring mismatch: {a}"

def check : IO Unit := do
  let edge := #[0, 1, 2, 977, 2 ^ 29 - 1,
    (2 ^ 29 - 1) * 2 ^ 29,
    (2 ^ 29 - 1) * 2 ^ 58,
    (2 ^ 29 - 1) * 2 ^ 87,
    (2 ^ 29 - 1) * 2 ^ 116,
    (2 ^ 29 - 1) * 2 ^ 145,
    (2 ^ 29 - 1) * 2 ^ 174,
    (2 ^ 29 - 1) * 2 ^ 203,
    (2 ^ 24 - 1) * 2 ^ 232,
    FixedField9.modulus - 2, FixedField9.modulus - 1,
    FixedField9.modulus / 2, 2 ^ 255]
  for a in edge do
    for b in edge do
      checkPair a b
  let mut seed : UInt64 := 0x9e3779b97f4a7c15
  for _ in [0:2000] do
    let (s1, a) := nextValue seed
    let (s2, b) := nextValue s1
    seed := s2
    checkPair a b
  IO.println s!"Fe9 checks passed: {edge.size * edge.size} edge pairs and 2000 generated pairs"

end FixedField9Check

def main (args : List String) : IO Unit := do
  match args with
  | ["check"] => FixedField9Check.check
  | _ => throw <| IO.userError "usage: fixed-field9-check check"
