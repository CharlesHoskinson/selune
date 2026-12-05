module

@[expose] public section

/-! Simple affine secp256k1 verification against the frozen Silverfire vector.
    This is an executable reference, not yet a refinement proof. -/

namespace NativeSecpVerify

def p : Nat := 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEFFFFFC2F
def n : Nat := 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141

structure Point where
  x : Nat
  y : Nat

def generator : Point :=
  ⟨0x79BE667EF9DCBBAC55A06295CE870B07029BFCDB2DCE28D959F2815B16F81798,
   0x483ADA7726A3C4655DA4FBFC0E1108A8FD17B448A68554199C47D08FFB10D4B8⟩

def pubX : Nat :=
  0x2C8C31FC9F990C6B55E3865A184A4CE50E09481F2EAEB3E60EC1CEA13A6AE645
def digest : Nat :=
  0xAF2BDBE1AA9B6EC1E2ADE1D694F41FC71A831D0268E9891562113D8A62ADD1BF
def sigR : Nat :=
  0x432310E32CB80EB6503A26CE83CC165C783B870845FB8AAD6D970889FCD7A6C8
def sigS : Nat :=
  0x530128B6B81C548874A6305D93ED071CA6E05074D85863D4056CE89B02BFAB69

def subMod (a b m : Nat) : Nat := (a + m - b) % m

def powMod (a exponent m : Nat) : Nat := Id.run do
  let mut base := a % m
  let mut e := exponent
  let mut result := 1
  while e > 0 do
    if e % 2 == 1 then result := result * base % m
    base := base * base % m
    e := e / 2
  return result

def inverse (a m : Nat) : Nat := powMod a (m - 2) m

def decompressOdd (x : Nat) : Option Point := Id.run do
  if x ≥ p then return none
  let rhs := (x * x % p * x + 7) % p
  let root := powMod rhs ((p + 1) / 4) p
  if root * root % p != rhs then return none
  let y := if root % 2 == 1 then root else p - root
  return some ⟨x, y⟩

def add (left right : Option Point) : Option Point :=
  match left, right with
  | none, other => other
  | other, none => other
  | some a, some b => Id.run do
      if a.x == b.x && (a.y + b.y) % p == 0 then return none
      let numerator :=
        if a.x == b.x then (3 * a.x * a.x) % p
        else subMod b.y a.y p
      let denominator :=
        if a.x == b.x then (2 * a.y) % p
        else subMod b.x a.x p
      let slope := numerator * inverse denominator p % p
      let x := subMod (subMod (slope * slope % p) a.x p) b.x p
      let y := subMod (slope * subMod a.x x p % p) a.y p
      return some ⟨x, y⟩

def mul (scalar : Nat) (point : Point) : Option Point := Id.run do
  let mut k := scalar
  let mut acc : Option Point := none
  let mut base : Option Point := some point
  while k > 0 do
    if k % 2 == 1 then acc := add acc base
    base := add base base
    k := k / 2
  return acc

def verify (q : Point) (z : Nat) : Bool := Id.run do
  if sigR == 0 || sigR ≥ n || sigS == 0 || sigS ≥ n || sigS > n / 2 then return false
  let w := inverse sigS n
  let u₁ := z * w % n
  let u₂ := sigR * w % n
  match add (mul u₁ generator) (mul u₂ q) with
  | none => return false
  | some result => return result.x % n == sigR

end NativeSecpVerify

def main : IO Unit := do
  let some q := NativeSecpVerify.decompressOdd NativeSecpVerify.pubX
    | throw (IO.userError "invalid pinned public key")
  let count := ((← IO.getEnv "ECDSA_VERIFY_COUNT").getD "1").toNat!
  let tampered := (← IO.getEnv "ECDSA_VERIFY_TAMPERED") == some "1"
  let z := if tampered then NativeSecpVerify.digest + 1 else NativeSecpVerify.digest
  let mut valid := 0
  for _ in [0:count] do
    if NativeSecpVerify.verify q z then valid := valid + 1
  IO.println valid
