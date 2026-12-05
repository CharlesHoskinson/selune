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

def powMod (a exponent m : Nat) : Nat := Nat.powMod a exponent m

def inverse (a m : Nat) : Nat := powMod a (m - 2) m

def inverseEuclid (a m : Nat) : Nat := Id.run do
  let mut t : Int := 0
  let mut nextT : Int := 1
  let mut r : Int := m
  let mut nextR : Int := a % m
  while nextR != 0 do
    let q := r / nextR
    let newerT := t - q * nextT
    t := nextT
    nextT := newerT
    let newerR := r - q * nextR
    r := nextR
    nextR := newerR
  if r != 1 then return 0
  return ((t % (m : Int) + m) % m).toNat

def decompressOdd (x : Nat) : Option Point := Id.run do
  if x ≥ p then return none
  let rhs := (x * x % p * x + 7) % p
  let root := powMod rhs ((p + 1) / 4) p
  if root * root % p != rhs then return none
  let y := if root % 2 == 1 then root else p - root
  return some ⟨x, y⟩

def addWith (invFn : Nat → Nat → Nat) (left right : Option Point) : Option Point :=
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
      let slope := numerator * invFn denominator p % p
      let x := subMod (subMod (slope * slope % p) a.x p) b.x p
      let y := subMod (slope * subMod a.x x p % p) a.y p
      return some ⟨x, y⟩

def add := addWith inverse

def mulWith (invFn : Nat → Nat → Nat) (scalar : Nat) (point : Point) : Option Point := Id.run do
  let mut k := scalar
  let mut acc : Option Point := none
  let mut base : Option Point := some point
  while k > 0 do
    if k % 2 == 1 then acc := addWith invFn acc base
    k := k / 2
    if k > 0 then base := addWith invFn base base
  return acc

def mul := mulWith inverse

/-- Jacobian coordinates: affine x = X/Z² and y = Y/Z³ when Z ≠ 0. -/
structure Jacobian where
  x : Nat
  y : Nat
  z : Nat

def jacobianZero : Jacobian := ⟨0, 1, 0⟩
def jacobianOfAffine (point : Point) : Jacobian := ⟨point.x, point.y, 1⟩

def jacobianDouble (a : Jacobian) : Jacobian := Id.run do
  if a.z == 0 || a.y == 0 then return jacobianZero
  let yy := a.y * a.y % p
  let yyyy := yy * yy % p
  let s := 4 * a.x * yy % p
  let m := 3 * a.x * a.x % p
  let x := subMod (m * m % p) (2 * s % p) p
  let y := subMod (m * subMod s x p % p) (8 * yyyy % p) p
  let z := 2 * a.y * a.z % p
  return ⟨x, y, z⟩

def jacobianAdd (a b : Jacobian) : Jacobian := Id.run do
  if a.z == 0 then return b
  if b.z == 0 then return a
  let z1z1 := a.z * a.z % p
  let z2z2 := b.z * b.z % p
  let u1 := a.x * z2z2 % p
  let u2 := b.x * z1z1 % p
  let s1 := a.y * b.z % p * z2z2 % p
  let s2 := b.y * a.z % p * z1z1 % p
  if u1 == u2 then
    if s1 == s2 then return jacobianDouble a
    else return jacobianZero
  let h := subMod u2 u1 p
  let r := subMod s2 s1 p
  let hh := h * h % p
  let hhh := hh * h % p
  let u1hh := u1 * hh % p
  let x := subMod (subMod (r * r % p) hhh p) (2 * u1hh % p) p
  let y := subMod (r * subMod u1hh x p % p) (s1 * hhh % p) p
  let z := h * a.z % p * b.z % p
  return ⟨x, y, z⟩

def jacobianMulLoop (k : Nat) (acc base : Jacobian) : Jacobian :=
  if hk : k = 0 then acc
  else jacobianMulLoop (k / 2)
    (if k % 2 == 1 then jacobianAdd acc base else acc)
    (jacobianDouble base)
termination_by k
decreasing_by exact Nat.div_lt_self (Nat.pos_of_ne_zero hk) (by decide)

def jacobianMul (scalar : Nat) (point : Point) : Jacobian :=
  jacobianMulLoop scalar jacobianZero (jacobianOfAffine point)

/-- Shamir's trick: scan two scalars together, sharing the accumulator
    doubling and using one precomputed point for a pair of set bits. -/
def jacobianJointDigit (a b : Nat) (g q gq : Jacobian) : Jacobian :=
  if a % 2 == 1 then
    if b % 2 == 1 then gq else g
  else if b % 2 == 1 then q else jacobianZero

def jacobianJointLoop (a b : Nat) (g q gq : Jacobian) : Jacobian :=
  if _h : a + b = 0 then jacobianZero
  else
    let high := jacobianJointLoop (a / 2) (b / 2) g q gq
    jacobianAdd (jacobianDouble high) (jacobianJointDigit a b g q gq)
termination_by a + b
decreasing_by omega

def jacobianJointMul (a b : Nat) (q : Point) : Jacobian :=
  let g := jacobianOfAffine generator
  let qj := jacobianOfAffine q
  jacobianJointLoop a b g qj (jacobianAdd g qj)

/-- Four-way GLV scalar multiplication for secp256k1 verification. -/
def limbs256 (l0 l1 l2 l3 : Nat) : Nat :=
  l0 + l1 * 2 ^ 64 + l2 * 2 ^ 128 + l3 * 2 ^ 192

def glvBeta : Nat := limbs256
  0xC1396C28719501EE 0x9CF0497512F58995 0x6E64479EAC3434E9 0x7AE96A2B657C0710
def glvLambda : Nat := limbs256
  0xDF02967C1B23BD72 0x122E22EA20816678 0xA5261C028812645A 0x5363AD4CC05C30E0
def glvMinusB1 : Nat := limbs256 0x6F547FA90ABFE4C3 0xE4437ED6010E8828 0 0
def glvB2 : Nat := limbs256 0xE86C90E49284EB15 0x3086D221A7D46BCD 0 0
def glvG1 : Nat := limbs256
  0xE893209A45DBB031 0x3DAA8A1471E8CA7F 0xE86C90E49284EB15 0x3086D221A7D46BCD
def glvG2 : Nat := limbs256
  0x1571B4AE8AC47F71 0x221208AC9DF506C6 0x6F547FA90ABFE4C4 0xE4437ED6010E8828

structure SignedScalar where
  negative : Bool
  magnitude : Nat

def glvSigned (value : Nat) : SignedScalar :=
  if value > n / 2 then ⟨true, n - value⟩ else ⟨false, value⟩

def glvSplit (k : Nat) : SignedScalar × SignedScalar :=
  let c1 := (k * glvG1 + 2 ^ 383) / 2 ^ 384
  let c2 := (k * glvG2 + 2 ^ 383) / 2 ^ 384
  let r2 := ((c1 * glvMinusB1 % n) + n - (c2 * glvB2 % n)) % n
  let r1 := ((k % n) + n - (r2 * glvLambda % n)) % n
  (glvSigned r1, glvSigned r2)

def glvPhi (point : Point) : Point := ⟨glvBeta * point.x % p, point.y⟩

def glvSignedPoint (point : Point) (negative : Bool) : Point :=
  if negative then ⟨point.x, if point.y == 0 then 0 else p - point.y⟩
  else point

def glvFourTable (points : Array Point) : Array Jacobian := Id.run do
  let mut table : Array Jacobian := #[]
  for mask in [0:16] do
    let mut entry := jacobianZero
    for bit in [0:4] do
      if (mask / (2 ^ bit)) % 2 == 1 then
        entry := jacobianAdd entry
          (jacobianOfAffine (points.getD bit generator))
    table := table.push entry
  return table

/-- Reuse each lower-bit prefix, requiring 15 Jacobian additions rather than 32. -/
def glvFourTableDP (points : Array Point) : Array Jacobian := Id.run do
  let mut table : Array Jacobian := #[jacobianZero]
  for mask in [1:16] do
    let (bit, previous) :=
      if mask ≥ 8 then (3, mask - 8)
      else if mask ≥ 4 then (2, mask - 4)
      else if mask ≥ 2 then (1, mask - 2)
      else (0, 0)
    let entry := jacobianAdd (table.getD previous jacobianZero)
      (jacobianOfAffine (points.getD bit generator))
    table := table.push entry
  return table

theorem glvFourTableDP_eq_glvFourTable (points : Array Point) :
    glvFourTableDP points = glvFourTable points := by
  simp [glvFourTableDP, glvFourTable, List.range', List.forIn_cons]

def jacobianGlvFourLoop (a b c d : Nat) (table : Array Jacobian) : Jacobian :=
  if _h : a + b + c + d = 0 then jacobianZero
  else
    let high := jacobianGlvFourLoop (a / 2) (b / 2) (c / 2) (d / 2) table
    let doubled := jacobianDouble high
    let digit := a % 2 + 2 * (b % 2) + 4 * (c % 2) + 8 * (d % 2)
    if digit == 0 then doubled
    else jacobianAdd doubled (table.getD digit jacobianZero)
termination_by a + b + c + d
decreasing_by omega

def jacobianJointMulGlv (a b : Nat) (q : Point) : Jacobian :=
  let (g1, g2) := glvSplit a
  let (q1, q2) := glvSplit b
  let points := #[
    glvSignedPoint generator g1.negative,
    glvSignedPoint (glvPhi generator) g2.negative,
    glvSignedPoint q q1.negative,
    glvSignedPoint (glvPhi q) q2.negative,
  ]
  jacobianGlvFourLoop g1.magnitude g2.magnitude q1.magnitude q2.magnitude
    (glvFourTable points)

def jacobianJointMulGlvDP (a b : Nat) (q : Point) : Jacobian :=
  let (g1, g2) := glvSplit a
  let (q1, q2) := glvSplit b
  let points := #[
    glvSignedPoint generator g1.negative,
    glvSignedPoint (glvPhi generator) g2.negative,
    glvSignedPoint q q1.negative,
    glvSignedPoint (glvPhi q) q2.negative,
  ]
  jacobianGlvFourLoop g1.magnitude g2.magnitude q1.magnitude q2.magnitude
    (glvFourTableDP points)

theorem jacobianJointMulGlvDP_eq (a b : Nat) (q : Point) :
    jacobianJointMulGlvDP a b q = jacobianJointMulGlv a b q := by
  simp [jacobianJointMulGlvDP, jacobianJointMulGlv,
    glvFourTableDP_eq_glvFourTable]

def jacobianAffineX? (point : Jacobian) : Option Nat :=
  if point.z == 0 then none
  else
    let iz := inverse point.z p
    some (point.x * iz % p * iz % p)

def verifyWith (invFn : Nat → Nat → Nat) (q : Point) (z : Nat) : Bool := Id.run do
  if q.x ≥ p || q.y ≥ p || q.y * q.y % p != (q.x * q.x % p * q.x + 7) % p then
    return false
  if sigR == 0 || sigR ≥ n || sigS == 0 || sigS ≥ n || sigS > n / 2 then return false
  let w := invFn sigS n
  let u₁ := z * w % n
  let u₂ := sigR * w % n
  match addWith invFn (mulWith invFn u₁ generator) (mulWith invFn u₂ q) with
  | none => return false
  | some result => return result.x % n == sigR

def verify := verifyWith inverse

def verifyJacobian (q : Point) (z : Nat) : Bool := Id.run do
  if sigR == 0 || sigR ≥ n || sigS == 0 || sigS ≥ n || sigS > n / 2 then return false
  let w := inverse sigS n
  let u₁ := z * w % n
  let u₂ := sigR * w % n
  match jacobianAffineX? (jacobianAdd (jacobianMul u₁ generator) (jacobianMul u₂ q)) with
  | none => return false
  | some x => return x % n == sigR

def verifyJointJacobian (q : Point) (z : Nat) : Bool := Id.run do
  if sigR == 0 || sigR ≥ n || sigS == 0 || sigS ≥ n || sigS > n / 2 then return false
  let w := inverse sigS n
  let u₁ := z * w % n
  let u₂ := sigR * w % n
  match jacobianAffineX? (jacobianJointMul u₁ u₂ q) with
  | none => return false
  | some x => return x % n == sigR

def verifyJointGlv (q : Point) (z : Nat) : Bool := Id.run do
  if sigR == 0 || sigR ≥ n || sigS == 0 || sigS ≥ n || sigS > n / 2 then return false
  let w := inverse sigS n
  let u₁ := z * w % n
  let u₂ := sigR * w % n
  match jacobianAffineX? (jacobianJointMulGlv u₁ u₂ q) with
  | none => return false
  | some x => return x % n == sigR

def verifyJointGlvDP (q : Point) (z : Nat) : Bool := Id.run do
  if sigR == 0 || sigR ≥ n || sigS == 0 || sigS ≥ n || sigS > n / 2 then return false
  let w := inverse sigS n
  let u₁ := z * w % n
  let u₂ := sigR * w % n
  match jacobianAffineX? (jacobianJointMulGlvDP u₁ u₂ q) with
  | none => return false
  | some x => return x % n == sigR

theorem verifyJointGlvDP_eq (q : Point) (z : Nat) :
    verifyJointGlvDP q z = verifyJointGlv q z := by
  simp [verifyJointGlvDP, verifyJointGlv, jacobianJointMulGlvDP_eq]

end NativeSecpVerify

def main : IO Unit := do
  let some q := NativeSecpVerify.decompressOdd NativeSecpVerify.pubX
    | throw (IO.userError "invalid pinned public key")
  let count := ((← IO.getEnv "ECDSA_VERIFY_COUNT").getD "1").toNat!
  let tampered := (← IO.getEnv "ECDSA_VERIFY_TAMPERED") == some "1"
  let impl ← IO.getEnv "ECDSA_VERIFY_IMPL"
  let projective := impl == some "jacobian"
  let joint := impl == some "joint"
  let glv := impl == some "glv"
  let euclid := impl == some "euclid"
  let z := if tampered then NativeSecpVerify.digest + 1 else NativeSecpVerify.digest
  let mut valid := 0
  for _ in [0:count] do
    let ok := if glv then NativeSecpVerify.verifyJointGlvDP q z
      else if joint then NativeSecpVerify.verifyJointJacobian q z
      else if projective then NativeSecpVerify.verifyJacobian q z
      else if euclid then
        NativeSecpVerify.verifyWith NativeSecpVerify.inverseEuclid q z
      else NativeSecpVerify.verify q z
    if ok then valid := valid + 1
  IO.println valid
