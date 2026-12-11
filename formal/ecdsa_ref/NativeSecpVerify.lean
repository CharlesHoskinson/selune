module

public import FixedField9

@[expose] public section

/-! Simple affine secp256k1 verification against the frozen Silverfire vector.
    `EcdsaRef.AffineBridge` proves its result equals the Mathlib point check
    for canonical, on-curve public keys. -/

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

def mulLoopWith (invFn : Nat → Nat → Nat) (k : Nat)
    (acc base : Option Point) : Option Point :=
  if hk : k = 0 then acc
  else mulLoopWith invFn (k / 2)
    (if k % 2 == 1 then addWith invFn acc base else acc)
    (addWith invFn base base)
termination_by k
decreasing_by exact Nat.div_lt_self (Nat.pos_of_ne_zero hk) (by decide)

def mulWith (invFn : Nat → Nat → Nat) (scalar : Nat)
    (point : Point) : Option Point :=
  mulLoopWith invFn scalar none (some point)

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

def jacobianAffineX? (point : Jacobian) : Option Nat :=
  if point.z == 0 then none
  else
    let iz := inverse point.z p
    some (point.x * iz % p * iz % p)

def affineRCheck : Option Point → Bool
  | none => false
  | some point => point.x % n == sigR

def affineRCheckFor (r : Nat) : Option Point → Bool
  | none => false
  | some point => point.x % n == r

def verifyWith (invFn : Nat → Nat → Nat) (q : Point) (z : Nat) : Bool :=
  if q.x ≥ p || q.y ≥ p || q.y * q.y % p != (q.x * q.x % p * q.x + 7) % p then
    false
  else if sigR == 0 || sigR ≥ n || sigS == 0 || sigS ≥ n || sigS > n / 2 then
    false
  else
    let w := invFn sigS n
    let u₁ := z * w % n
    let u₂ := sigR * w % n
    affineRCheck
      (addWith invFn (mulWith invFn u₁ generator) (mulWith invFn u₂ q))

def verify := verifyWith inverse

/-- General-signature affine verifier; `verify` above is the frozen-vector
    benchmark entry point. -/
def verifyWithFor (invFn : Nat → Nat → Nat) (r s : Nat)
    (q : Point) (z : Nat) : Bool :=
  if q.x ≥ p || q.y ≥ p || q.y * q.y % p != (q.x * q.x % p * q.x + 7) % p then
    false
  else if r == 0 || r ≥ n || s == 0 || s ≥ n || s > n / 2 then
    false
  else
    let w := invFn s n
    let u₁ := z * w % n
    let u₂ := r * w % n
    affineRCheckFor r
      (addWith invFn (mulWith invFn u₁ generator) (mulWith invFn u₂ q))

def verifyFor (r s : Nat) (q : Point) (z : Nat) : Bool :=
  verifyWithFor inverse r s q z

/-- Parse one fixed-width, unsigned hexadecimal input for core differential checks. -/
def parseHex? (hex : String) (digits : Nat) : Option Nat := Id.run do
  let chars := hex.toList
  if chars.length != digits then return none
  let mut value := 0
  for ch in chars do
    let code := ch.toNat
    let some digit :=
      if 48 ≤ code && code ≤ 57 then some (code - 48)
      else if 97 ≤ code && code ≤ 102 then some (code - 97 + 10)
      else if 65 ≤ code && code ≤ 70 then some (code - 65 + 10)
      else none | return none
    value := 16 * value + digit
  return some value

/-- Core verifier for a compressed public key, 32-byte digest, and raw `(r,s)`. -/
def verifyCoreHex (pubHex digestHex rHex sHex : String) : Bool := Id.run do
  let chars := pubHex.toList
  if chars.length != 66 then return false
  let odd := chars.take 2 == ['0', '3']
  if !odd && chars.take 2 != ['0', '2'] then return false
  let some x := parseHex? (String.ofList (chars.drop 2)) 64 | return false
  let some z := parseHex? digestHex 64 | return false
  let some r := parseHex? rHex 64 | return false
  let some s := parseHex? sHex 64 | return false
  let some oddPoint := decompressOdd x | return false
  let q := if odd then oddPoint else
    { oddPoint with y := if oddPoint.y == 0 then 0 else p - oddPoint.y }
  return verifyFor r s q z

theorem verifyFor_frozen (q : Point) (z : Nat) :
    verifyFor sigR sigS q z = verify q z := rfl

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

namespace Fixed9

open FixedField9

structure Jacobian where
  x : Elem
  y : Elem
  z : Elem
deriving Inhabited

def zero : Jacobian := ⟨ofNat 0, ofNat 1, ofNat 0⟩
def ofAffine (point : Point) : Jacobian :=
  ⟨ofNat point.x, ofNat point.y, ofNat 1⟩

def double (a : Jacobian) : Jacobian := Id.run do
  if isZero a.z || isZero a.y then return zero
  let yy := sqr a.y
  let yyyy := sqr yy
  let xyy := a.x * yy
  let twiceXyy := xyy + xyy
  let s := twiceXyy + twiceXyy
  let xx := sqr a.x
  let m := xx + xx + xx
  let x := sqr m - (s + s)
  let twiceYYYY := yyyy + yyyy
  let fourYYYY := twiceYYYY + twiceYYYY
  let eightYYYY := fourYYYY + fourYYYY
  let y := m * (s - x) - eightYYYY
  let yz := a.y * a.z
  let z := yz + yz
  return ⟨x, y, z⟩

def add (a b : Jacobian) : Jacobian := Id.run do
  if isZero a.z then return b
  if isZero b.z then return a
  let z1z1 := sqr a.z
  let z2z2 := sqr b.z
  let u1 := a.x * z2z2
  let u2 := b.x * z1z1
  let s1 := (a.y * b.z) * z2z2
  let s2 := (b.y * a.z) * z1z1
  if u1 == u2 then
    if s1 == s2 then return double a
    else return zero
  let h := u2 - u1
  let r := s2 - s1
  let hh := sqr h
  let hhh := hh * h
  let u1hh := u1 * hh
  let x := (sqr r - hhh) - (u1hh + u1hh)
  let y := r * (u1hh - x) - (s1 * hhh)
  let z := (h * a.z) * b.z
  return ⟨x, y, z⟩

structure Affine9 where
  x : Elem
  y : Elem
deriving Inhabited

/-- Add an affine field point to a Jacobian point. -/
def addAffine (a : Jacobian) (b : Affine9) : Jacobian := Id.run do
  if isZero a.z then return ⟨b.x, b.y, ofNat 1⟩
  let z1z1 := sqr a.z
  let u2 := b.x * z1z1
  let s2 := (b.y * a.z) * z1z1
  if a.x == u2 then
    if a.y == s2 then return double a
    else return zero
  let h := u2 - a.x
  let r := s2 - a.y
  let hh := sqr h
  let hhh := hh * h
  let u1hh := a.x * hh
  let x := (sqr r - hhh) - (u1hh + u1hh)
  let y := r * (u1hh - x) - (a.y * hhh)
  let z := h * a.z
  return ⟨x, y, z⟩

def fourTable (points : Array Point) : Array Jacobian := Id.run do
  let mut table : Array Jacobian := #[]
  for mask in [0:16] do
    let mut entry := zero
    for bit in [0:4] do
      if (mask / (2 ^ bit)) % 2 == 1 then
        entry := add entry (ofAffine (points.getD bit generator))
    table := table.push entry
  return table

def fourTableDP (points : Array Point) : Array Jacobian := Id.run do
  let mut table : Array Jacobian := #[zero]
  for mask in [1:16] do
    let bit := if mask % 2 == 1 then 0
      else if mask % 4 == 2 then 1
      else if mask % 8 == 4 then 2
      else 3
    let base := table.getD (mask - 2 ^ bit) zero
    let point := ofAffine (points.getD bit generator)
    table := table.push (add base point)
  return table

def fourLoop (a b c d : Nat) (table : Array Jacobian) : Jacobian :=
  if _h : a + b + c + d = 0 then zero
  else
    let high := fourLoop (a / 2) (b / 2) (c / 2) (d / 2) table
    let doubled := double high
    let digit := a % 2 + 2 * (b % 2) + 4 * (c % 2) + 8 * (d % 2)
    if digit == 0 then doubled
    else add doubled (table.getD digit zero)
termination_by a + b + c + d
decreasing_by omega

def glvPoint (a b : Nat) (q : Point) : Jacobian :=
  let (g1, g2) := glvSplit a
  let (q1, q2) := glvSplit b
  let points := #[
    glvSignedPoint generator g1.negative,
    glvSignedPoint (glvPhi generator) g2.negative,
    glvSignedPoint q q1.negative,
    glvSignedPoint (glvPhi q) q2.negative,
  ]
  fourLoop g1.magnitude g2.magnitude q1.magnitude q2.magnitude (fourTable points)

def glvPointDP (a b : Nat) (q : Point) : Jacobian :=
  let (g1, g2) := glvSplit a
  let (q1, q2) := glvSplit b
  let points := #[
    glvSignedPoint generator g1.negative,
    glvSignedPoint (glvPhi generator) g2.negative,
    glvSignedPoint q q1.negative,
    glvSignedPoint (glvPhi q) q2.negative,
  ]
  fourLoop g1.magnitude g2.magnitude q1.magnitude q2.magnitude (fourTableDP points)

/-- Smallest width the wNAF recoders accept. At width 1 the recoding of an odd
    scalar never terminates (digit `-1` maps `1` back to `1`), and at width 0
    every digit is zero. -/
def wnafMinWidth : Nat := 2

/-- Least-significant digit first, with nonzero signed odd digits.
    Returns `none` when `width < wnafMinWidth`. -/
def wnafDigits? (width scalar : Nat) : Option (Array Int) :=
  if width < wnafMinWidth then none else some <| Id.run do
  let mut k := scalar
  let mut digits : Array Int := #[]
  let radix := 2 ^ width
  let half := 2 ^ (width - 1)
  while k > 0 do
    if k % 2 == 1 then
      let residue := k % radix
      let digit : Int := if residue ≥ half then
        (residue : Int) - (radix : Int)
      else (residue : Int)
      digits := digits.push digit
      if digit < 0 then k := k + (-digit).toNat
      else k := k - digit.toNat
    else
      digits := digits.push 0
    k := k / 2
  return digits

/-- Bounded wNAF recoding using two machine words for a scalar below 2^128.
    Returns `none` when `width < wnafMinWidth`. -/
def wnafDigitsWord? (width scalar : Nat) : Option (Array Int) :=
  if width < 5 || width > 8 || scalar ≥ 2 ^ 128 then wnafDigits? width scalar
  else some <| Id.run do
    let radix := 2 ^ width
    let half := radix / 2
    let mask := UInt64.ofNat (radix - 1)
    let mut lo := UInt64.ofNat (scalar % (2 ^ 64))
    let mut hi := UInt64.ofNat (scalar / (2 ^ 64))
    let mut top : UInt64 := 0
    let mut digits : Array Int := #[]
    while lo != 0 || hi != 0 || top != 0 do
      if lo &&& 1 == 1 then
        let residue := (lo &&& mask).toNat
        let digit : Int := if residue ≥ half then
          (residue : Int) - (radix : Int)
        else residue
        digits := digits.push digit
        if digit < 0 then
          let oldLo := lo
          lo := lo + UInt64.ofNat ((-digit).toNat)
          if lo < oldLo then
            let oldHi := hi
            hi := hi + 1
            if hi < oldHi then top := 1
        else
          lo := lo - UInt64.ofNat digit.toNat
      else
        digits := digits.push 0
      lo := (lo >>> 1) + (hi <<< 63)
      hi := (hi >>> 1) + (top <<< 63)
      top := 0
    return digits

def wnafDigits5? (scalar : Nat) : Option (Array Int) := wnafDigitsWord? 5 scalar

def wnafDigitsFast? (width scalar : Nat) : Option (Array Int) :=
  if 5 ≤ width && width ≤ 8 then wnafDigitsWord? width scalar
  else wnafDigits? width scalar

def wnafOddTable (point : Point) (width : Nat) : Array Jacobian := Id.run do
  let first := ofAffine point
  let twice := double first
  let mut table := #[first]
  for _ in [1:2 ^ (width - 2)] do
    table := table.push (add (table.getD (table.size - 1) zero) twice)
  return table

def negateJacobian (point : Jacobian) : Jacobian :=
  ⟨point.x, ofNat 0 - point.y, point.z⟩

def wnafAddDigit (acc : Jacobian) (table : Array Jacobian) (digit : Int) : Jacobian :=
  if digit == 0 then acc
  else
    let magnitude := if digit < 0 then (-digit).toNat else digit.toNat
    let entry := table[((magnitude - 1) / 2)]!
    add acc (if digit < 0 then negateJacobian entry else entry)

def glvPointWnafWithBase (width : Nat)
    (gTable phiGTable : Array Jacobian) (a b : Nat) (q : Point) : Jacobian := Id.run do
  let (g1, g2) := glvSplit a
  let (q1, q2) := glvSplit b
  -- An unsupported width yields infinity, which every verifier rejects.
  let some d0 := wnafDigitsFast? width g1.magnitude | return zero
  let some d1 := wnafDigitsFast? width g2.magnitude | return zero
  let some d2 := wnafDigitsFast? width q1.magnitude | return zero
  let some d3 := wnafDigitsFast? width q2.magnitude | return zero
  let t2 := wnafOddTable (glvSignedPoint q q1.negative) width
  let t3 := wnafOddTable (glvSignedPoint (glvPhi q) q2.negative) width
  let maxLen := max (max d0.size d1.size) (max d2.size d3.size)
  let mut acc := zero
  for offset in [0:maxLen] do
    let bit := maxLen - 1 - offset
    acc := double acc
    let gDigit := d0.getD bit 0
    let phiGDigit := d1.getD bit 0
    acc := wnafAddDigit acc gTable (if g1.negative then -gDigit else gDigit)
    acc := wnafAddDigit acc phiGTable (if g2.negative then -phiGDigit else phiGDigit)
    acc := wnafAddDigit acc t2 (d2.getD bit 0)
    acc := wnafAddDigit acc t3 (d3.getD bit 0)
  return acc

def glvPointWnaf (width : Nat) (a b : Nat) (q : Point) : Jacobian :=
  glvPointWnafWithBase width (wnafOddTable generator width)
    (wnafOddTable (glvPhi generator) width) a b q

/-- Convert a Jacobian table with one field inversion for the whole table. -/
def jacobianTableToAffineBatch? (table : Array Jacobian) : Option (Array Affine9) := Id.run do
  let mut prefixes : Array Elem := #[]
  let mut product := ofNat 1
  for entry in table do
    if isZero entry.z then return none
    prefixes := prefixes.push product
    product := product * entry.z
  let mut inverseProduct := FixedField9.inverse product
  let mut result : Array Affine9 :=
    Array.replicate table.size ⟨ofNat 0, ofNat 0⟩
  for offset in [0:table.size] do
    let idx := table.size - 1 - offset
    let entry := table[idx]!
    let iz := inverseProduct * prefixes[idx]!
    inverseProduct := inverseProduct * entry.z
    let z2 := sqr iz
    result := result.set! idx ⟨entry.x * z2, entry.y * z2 * iz⟩
  return some result

def wnafAffineTable? (point : Point) (width : Nat) : Option (Array Affine9) :=
  jacobianTableToAffineBatch? (wnafOddTable point width)

def wnafAddDigitAffine (acc : Jacobian) (table : Array Affine9)
    (digit : Int) : Jacobian :=
  if digit == 0 then acc
  else
    let magnitude := if digit < 0 then (-digit).toNat else digit.toNat
    let entry := table[((magnitude - 1) / 2)]!
    let signed := if digit < 0 then
      { entry with y := ofNat 0 - entry.y }
    else entry
    addAffine acc signed

def glvPointWnafMixedGWithWidths (gWidth qWidth : Nat)
    (gTable phiGTable : Array Affine9) (a b : Nat) (q : Point) : Jacobian := Id.run do
  let (g1, g2) := glvSplit a
  let (q1, q2) := glvSplit b
  -- An unsupported width yields infinity, which every verifier rejects.
  let some d0 := wnafDigitsFast? gWidth g1.magnitude | return zero
  let some d1 := wnafDigitsFast? gWidth g2.magnitude | return zero
  let some d2 := wnafDigitsFast? qWidth q1.magnitude | return zero
  let some d3 := wnafDigitsFast? qWidth q2.magnitude | return zero
  let t2 := wnafOddTable q qWidth
  -- The GLV map sends Jacobian (X, Y, Z) to (beta * X, Y, Z).
  let beta := ofNat glvBeta
  let t3 := t2.map fun point => { point with x := beta * point.x }
  let maxLen := max (max d0.size d1.size) (max d2.size d3.size)
  let mut acc := zero
  for offset in [0:maxLen] do
    let bit := maxLen - 1 - offset
    acc := double acc
    let gDigit := d0.getD bit 0
    let phiGDigit := d1.getD bit 0
    acc := wnafAddDigitAffine acc gTable (if g1.negative then -gDigit else gDigit)
    acc := wnafAddDigitAffine acc phiGTable (if g2.negative then -phiGDigit else phiGDigit)
    let qDigit := d2.getD bit 0
    let phiQDigit := d3.getD bit 0
    acc := wnafAddDigit acc t2 (if q1.negative then -qDigit else qDigit)
    acc := wnafAddDigit acc t3 (if q2.negative then -phiQDigit else phiQDigit)
  return acc

def glvPointWnafMixedG (width : Nat)
    (gTable phiGTable : Array Affine9) (a b : Nat) (q : Point) : Jacobian :=
  glvPointWnafMixedGWithWidths width width gTable phiGTable a b q

def affineX? (point : Jacobian) : Option Nat :=
  if isZero point.z then none
  else
    let iz := FixedField9.inverse point.z
    some (FixedField9.toNat (point.x * sqr iz))

def verifyGlv (q : Point) (z : Nat) : Bool := Id.run do
  if sigR == 0 || sigR ≥ n || sigS == 0 || sigS ≥ n || sigS > n / 2 then return false
  let w := inverse sigS n
  let u₁ := z * w % n
  let u₂ := sigR * w % n
  match affineX? (glvPoint u₁ u₂ q) with
  | none => return false
  | some x => return x % n == sigR

def checkProjectiveR (r : Nat) (point : Jacobian) : Bool :=
  if isZero point.z then false
  else
    let z2 := sqr point.z
    if point.x == ofNat r * z2 then true
    else if r + n < p then point.x == ofNat (r + n) * z2
    else false

def verifyGlvProjective (q : Point) (z : Nat) : Bool := Id.run do
  if sigR == 0 || sigR ≥ n || sigS == 0 || sigS ≥ n || sigS > n / 2 then return false
  let w := inverse sigS n
  let u₁ := z * w % n
  let u₂ := sigR * w % n
  return checkProjectiveR sigR (glvPoint u₁ u₂ q)

def verifyGlvProjectiveDP (q : Point) (z : Nat) : Bool := Id.run do
  if sigR == 0 || sigR ≥ n || sigS == 0 || sigS ≥ n || sigS > n / 2 then return false
  let w := inverse sigS n
  let u₁ := z * w % n
  let u₂ := sigR * w % n
  return checkProjectiveR sigR (glvPointDP u₁ u₂ q)

def verifyGlvProjectiveDPEuclid (q : Point) (z : Nat) : Bool := Id.run do
  if sigR == 0 || sigR ≥ n || sigS == 0 || sigS ≥ n || sigS > n / 2 then return false
  let w := inverseEuclid sigS n
  let u₁ := z * w % n
  let u₂ := sigR * w % n
  return checkProjectiveR sigR (glvPointDP u₁ u₂ q)

def verifyGlvProjectiveWnaf (width : Nat) (q : Point) (z : Nat) : Bool := Id.run do
  if sigR == 0 || sigR ≥ n || sigS == 0 || sigS ≥ n || sigS > n / 2 then return false
  let w := inverse sigS n
  let u₁ := z * w % n
  let u₂ := sigR * w % n
  return checkProjectiveR sigR (glvPointWnaf width u₁ u₂ q)

def verifyGlvProjectiveWnafWithBase (width : Nat)
    (gTable phiGTable : Array Jacobian) (q : Point) (z : Nat) : Bool := Id.run do
  if sigR == 0 || sigR ≥ n || sigS == 0 || sigS ≥ n || sigS > n / 2 then return false
  let w := inverse sigS n
  let u₁ := z * w % n
  let u₂ := sigR * w % n
  return checkProjectiveR sigR
    (glvPointWnafWithBase width gTable phiGTable u₁ u₂ q)

def verifyGlvProjectiveWnafMixedGWithWidths (gWidth qWidth : Nat)
    (gTable phiGTable : Array Affine9) (q : Point) (z : Nat) : Bool := Id.run do
  if sigR == 0 || sigR ≥ n || sigS == 0 || sigS ≥ n || sigS > n / 2 then return false
  let w := inverse sigS n
  let u₁ := z * w % n
  let u₂ := sigR * w % n
  return checkProjectiveR sigR
    (glvPointWnafMixedGWithWidths gWidth qWidth gTable phiGTable u₁ u₂ q)

def verifyGlvProjectiveWnafMixedG (width : Nat)
    (gTable phiGTable : Array Affine9) (q : Point) (z : Nat) : Bool :=
  verifyGlvProjectiveWnafMixedGWithWidths width width gTable phiGTable q z

def matchesNatAffine (reference : NativeSecpVerify.Jacobian)
    (candidate : Jacobian) : Bool :=
  if reference.z == 0 then isZero candidate.z
  else if isZero candidate.z then false
  else
    let izNat := NativeSecpVerify.inverse reference.z p
    let xNat := reference.x * izNat % p * izNat % p
    let yNat := reference.y * izNat % p * izNat % p * izNat % p
    let iz := FixedField9.inverse candidate.z
    let z2 := sqr iz
    let x := FixedField9.toNat (candidate.x * z2)
    let y := FixedField9.toNat (candidate.y * z2 * iz)
    xNat == x && yNat == y

def checkDifferential (q : Point) (count : Nat) : IO Unit := do
  let recodeEdges : Array Nat := #[
    0, 1, 15, 16, 31, 32, 2 ^ 64 - 1, 2 ^ 64, 2 ^ 64 + 1,
    2 ^ 128 - 32, 2 ^ 128 - 1, 2 ^ 128, 2 ^ 128 + 1]
  -- Widths below two must be rejected, not loop or emit zero digits.
  for width in [0, 1] do
    for scalar in [0, 1, 2, 3, 2 ^ 64 + 1, 2 ^ 128 + 1] do
      if (wnafDigits? width scalar).isSome || (wnafDigitsWord? width scalar).isSome ||
          (wnafDigitsFast? width scalar).isSome then
        throw <| IO.userError s!"width-{width} wNAF recoding accepted scalar {scalar}"
  -- Width two is accepted: 1 = 1 and 3 = -1 + 4, least-significant digit first.
  if wnafDigits? 2 1 != some #[1] || wnafDigitsFast? 2 3 != some #[-1, 0, 1] then
    throw <| IO.userError "width-2 wNAF recoding rejected or wrong"
  -- Widths 2 to 8 reconstruct the scalar from odd digits below 2^(width-1).
  for width in [2:9] do
    for i in [0:4096 + recodeEdges.size] do
      let scalar := recodeEdges.getD i
        (((i * 0x9E3779B97F4A7C15) % (2 ^ 64)) * (2 ^ 64) +
          ((i * 0xD6E8FEB86659FD93) % (2 ^ 64)))
      let some digits := wnafDigitsFast? width scalar
        | throw <| IO.userError s!"width-{width} wNAF recoding rejected scalar {scalar}"
      let mut total : Int := 0
      for j in [0:digits.size] do
        let d := digits[digits.size - 1 - j]!
        if d != 0 && (d % 2 == 0 || d.natAbs ≥ 2 ^ (width - 1)) then
          throw <| IO.userError s!"width-{width} wNAF digit {d} out of range at {scalar}"
        total := 2 * total + d
      if total != (scalar : Int) then
        throw <| IO.userError s!"width-{width} wNAF reconstruction mismatch at {scalar}"
  for width in [5:9] do
    for scalar in recodeEdges do
      if wnafDigitsWord? width scalar != wnafDigits? width scalar then
        throw <| IO.userError s!"width-{width} wNAF recoding mismatch at edge {scalar}"
    for i in [0:4096] do
      let scalar := ((i * 0x9E3779B97F4A7C15) % (2 ^ 64)) * (2 ^ 64) +
        ((i * 0xD6E8FEB86659FD93) % (2 ^ 64))
      if wnafDigitsWord? width scalar != wnafDigits? width scalar then
        throw <| IO.userError s!"width-{width} wNAF recoding mismatch at sample {i}"
  let smallR := 1
  let scale := ofNat 7
  let z2 := sqr scale
  let first : Jacobian := ⟨ofNat smallR * z2, ofNat 0, scale⟩
  let second : Jacobian := ⟨ofNat (smallR + n) * z2, ofNat 0, scale⟩
  let wrong : Jacobian := ⟨ofNat (smallR + n + 1) * z2, ofNat 0, scale⟩
  if !(smallR + n < p) || !checkProjectiveR smallR first ||
      !checkProjectiveR smallR second || checkProjectiveR smallR wrong ||
      checkProjectiveR smallR zero then
    throw <| IO.userError "Fe9 projective r candidate boundary mismatch"
  let w := NativeSecpVerify.inverse sigS n
  let gTable := wnafOddTable generator 5
  let phiGTable := wnafOddTable (glvPhi generator) 5
  let some gAffineTable := wnafAffineTable? generator 5
    | throw <| IO.userError "failed to prepare affine G table"
  let some phiGAffineTable := wnafAffineTable? (glvPhi generator) 5
    | throw <| IO.userError "failed to prepare affine phi(G) table"
  let some g6 := wnafAffineTable? generator 6
    | throw <| IO.userError "failed to prepare width-six G table"
  let some phiG6 := wnafAffineTable? (glvPhi generator) 6
    | throw <| IO.userError "failed to prepare width-six phi(G) table"
  let some g7 := wnafAffineTable? generator 7
    | throw <| IO.userError "failed to prepare width-seven G table"
  let some phiG7 := wnafAffineTable? (glvPhi generator) 7
    | throw <| IO.userError "failed to prepare width-seven phi(G) table"
  let some g8 := wnafAffineTable? generator 8
    | throw <| IO.userError "failed to prepare width-eight G table"
  let some phiG8 := wnafAffineTable? (glvPhi generator) 8
    | throw <| IO.userError "failed to prepare width-eight phi(G) table"
  for i in [0:count] do
    let z := (digest + i * 0x9E3779B97F4A7C15) % n
    let u₁ := z * w % n
    let u₂ := sigR * w % n
    let reference := jacobianJointMulGlv u₁ u₂ q
    let candidate := glvPoint u₁ u₂ q
    if !matchesNatAffine reference candidate then
      throw <| IO.userError s!"Fe9 point mismatch at digest index {i}"
    if verifyJointGlv q z != verifyGlv q z then
      throw <| IO.userError s!"Fe9 verifier mismatch at digest index {i}"
    if verifyJointGlv q z != verifyGlvProjective q z then
      throw <| IO.userError s!"Fe9 projective verifier mismatch at digest index {i}"
    if !matchesNatAffine reference (glvPointDP u₁ u₂ q) ||
        verifyJointGlv q z != verifyGlvProjectiveDP q z then
      throw <| IO.userError s!"Fe9 DP table mismatch at digest index {i}"
    if verifyJointGlv q z != verifyGlvProjectiveDPEuclid q z then
      throw <| IO.userError s!"Fe9 Euclid inverse mismatch at digest index {i}"
    for width in [4:6] do
      if !matchesNatAffine reference (glvPointWnaf width u₁ u₂ q) ||
          verifyJointGlv q z != verifyGlvProjectiveWnaf width q z then
        throw <| IO.userError s!"Fe9 wNAF-{width} mismatch at digest index {i}"
      let variedU₂ := (u₂ + i * 0xD6E8FEB86659FD93) % n
      let variedReference := jacobianJointMulGlv u₁ variedU₂ q
      if !matchesNatAffine variedReference (glvPointWnaf width u₁ variedU₂ q) then
        throw <| IO.userError s!"Fe9 wNAF-{width} varied-scalar mismatch at index {i}"
    if !matchesNatAffine reference
        (glvPointWnafWithBase 5 gTable phiGTable u₁ u₂ q) ||
        verifyJointGlv q z != verifyGlvProjectiveWnafWithBase 5 gTable phiGTable q z then
      throw <| IO.userError s!"Fe9 prepared wNAF-5 mismatch at index {i}"
    if !matchesNatAffine reference
        (glvPointWnafMixedG 5 gAffineTable phiGAffineTable u₁ u₂ q) ||
        verifyJointGlv q z != verifyGlvProjectiveWnafMixedG 5
          gAffineTable phiGAffineTable q z then
      throw <| IO.userError s!"Fe9 mixed-G wNAF-5 mismatch at index {i}"
    let variedU₂Mixed := (u₂ + i * 0xD6E8FEB86659FD93) % n
    if !matchesNatAffine (jacobianJointMulGlv u₁ variedU₂Mixed q)
        (glvPointWnafMixedG 5 gAffineTable phiGAffineTable u₁ variedU₂Mixed q) then
      throw <| IO.userError s!"Fe9 mixed-G varied-scalar mismatch at index {i}"
    for width in [6:9] do
      let (gt, pgt) := if width == 6 then (g6, phiG6)
        else if width == 7 then (g7, phiG7)
        else (g8, phiG8)
      if !matchesNatAffine reference
          (glvPointWnafMixedGWithWidths width 5 gt pgt u₁ u₂ q) ||
          verifyJointGlv q z != verifyGlvProjectiveWnafMixedGWithWidths width 5 gt pgt q z then
        throw <| IO.userError s!"Fe9 mixed-G width-{width} mismatch at index {i}"
  IO.println s!"Fe9 and Nat GLV points and verdicts match on {count} varied digests"

end Fixed9

end NativeSecpVerify

def main (args : List String) : IO Unit := do
  match args with
  | ["--core-case", pubHex, digestHex, rHex, sHex] =>
      IO.println (if NativeSecpVerify.verifyCoreHex pubHex digestHex rHex sHex then "1" else "0")
      return
  | [] => pure ()
  | _ => throw (IO.userError "expected --core-case PUB DIGEST R S")
  let some q := NativeSecpVerify.decompressOdd NativeSecpVerify.pubX
    | throw (IO.userError "invalid pinned public key")
  let count := ((← IO.getEnv "ECDSA_VERIFY_COUNT").getD "1").toNat!
  if (← IO.getEnv "ECDSA_VERIFY_DIFFERENTIAL") == some "1" then
    NativeSecpVerify.Fixed9.checkDifferential q count
    return
  let tampered := (← IO.getEnv "ECDSA_VERIFY_TAMPERED") == some "1"
  let impl ← IO.getEnv "ECDSA_VERIFY_IMPL"
  let projective := impl == some "jacobian"
  let joint := impl == some "joint"
  let glv := impl == some "glv"
  let fe9 := impl == some "fe9"
  let fe9Projective := impl == some "fe9projective"
  let fe9ProjectiveDP := impl == some "fe9projectivedp"
  let fe9ProjectiveDPEuclid := impl == some "fe9projectivedpeuclid"
  let fe9Wnaf4 := impl == some "fe9wnaf4"
  let fe9Wnaf5 := impl == some "fe9wnaf5"
  let fe9Wnaf5Prepared := impl == some "fe9wnaf5prepared"
  let fe9Wnaf5MixedG := impl == some "fe9wnaf5mixedg" ||
    impl == some "fe9wnaf5mixedg6" || impl == some "fe9wnaf5mixedg7" ||
    impl == some "fe9wnaf5mixedg8"
  let gWidth := if impl == some "fe9wnaf5mixedg6" then 6
    else if impl == some "fe9wnaf5mixedg7" then 7
    else if impl == some "fe9wnaf5mixedg8" then 8
    else 5
  let euclid := impl == some "euclid"
  let wnafTables := if fe9Wnaf5Prepared then
    some (NativeSecpVerify.Fixed9.wnafOddTable NativeSecpVerify.generator 5,
      NativeSecpVerify.Fixed9.wnafOddTable
        (NativeSecpVerify.glvPhi NativeSecpVerify.generator) 5)
    else none
  let mixedTables ← if fe9Wnaf5MixedG then
    match NativeSecpVerify.Fixed9.wnafAffineTable? NativeSecpVerify.generator gWidth,
      NativeSecpVerify.Fixed9.wnafAffineTable?
        (NativeSecpVerify.glvPhi NativeSecpVerify.generator) gWidth with
    | some gTable, some phiGTable => pure (gTable, phiGTable)
    | _, _ => throw (IO.userError "failed to prepare mixed-G wNAF tables")
    else pure (#[], #[])
  let z := if tampered then NativeSecpVerify.digest + 1 else NativeSecpVerify.digest
  let varied := (← IO.getEnv "ECDSA_VERIFY_VARIED") == some "1"
  let mut valid := 0
  for i in [0:count] do
    let currentZ := if varied then
      (z + i * 0x9E3779B97F4A7C15) % NativeSecpVerify.n
    else z
    let ok := if fe9Wnaf5MixedG then
        NativeSecpVerify.Fixed9.verifyGlvProjectiveWnafMixedGWithWidths gWidth 5
          mixedTables.1 mixedTables.2 q currentZ
      else if fe9Wnaf5Prepared then
        match wnafTables with
        | some (gTable, phiGTable) =>
            NativeSecpVerify.Fixed9.verifyGlvProjectiveWnafWithBase 5 gTable phiGTable q currentZ
        | none => false
      else if fe9Wnaf4 then NativeSecpVerify.Fixed9.verifyGlvProjectiveWnaf 4 q currentZ
      else if fe9Wnaf5 then NativeSecpVerify.Fixed9.verifyGlvProjectiveWnaf 5 q currentZ
      else if fe9ProjectiveDPEuclid then NativeSecpVerify.Fixed9.verifyGlvProjectiveDPEuclid q currentZ
      else if fe9ProjectiveDP then NativeSecpVerify.Fixed9.verifyGlvProjectiveDP q currentZ
      else if fe9Projective then NativeSecpVerify.Fixed9.verifyGlvProjective q currentZ
      else if fe9 then NativeSecpVerify.Fixed9.verifyGlv q currentZ
      else if glv then NativeSecpVerify.verifyJointGlv q currentZ
      else if joint then NativeSecpVerify.verifyJointJacobian q currentZ
      else if projective then NativeSecpVerify.verifyJacobian q currentZ
      else if euclid then
        NativeSecpVerify.verifyWith NativeSecpVerify.inverseEuclid q currentZ
      else NativeSecpVerify.verify q currentZ
    if ok then valid := valid + 1
  IO.println valid
