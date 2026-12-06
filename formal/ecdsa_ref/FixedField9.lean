module

@[expose] public section

/-! Experimental nine-by-29-bit secp256k1 field arithmetic. The experimental
    verifier can select this implementation; its refinement is not yet proved. -/

namespace FixedField9

def modulus : Nat := 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEFFFFFC2F
def mask29 : UInt64 := 0x1FFFFFFF
def mask24 : UInt64 := 0xFFFFFF

structure Elem where
  l0 : UInt64
  l1 : UInt64
  l2 : UInt64
  l3 : UInt64
  l4 : UInt64
  l5 : UInt64
  l6 : UInt64
  l7 : UInt64
  l8 : UInt64
deriving Inhabited, BEq, ReflBEq, LawfulBEq

def ofNat (value : Nat) : Elem := Id.run do
  let mut x := value % modulus
  let l0 := UInt64.ofNat (x % 0x20000000)
  x := x / 0x20000000
  let l1 := UInt64.ofNat (x % 0x20000000)
  x := x / 0x20000000
  let l2 := UInt64.ofNat (x % 0x20000000)
  x := x / 0x20000000
  let l3 := UInt64.ofNat (x % 0x20000000)
  x := x / 0x20000000
  let l4 := UInt64.ofNat (x % 0x20000000)
  x := x / 0x20000000
  let l5 := UInt64.ofNat (x % 0x20000000)
  x := x / 0x20000000
  let l6 := UInt64.ofNat (x % 0x20000000)
  x := x / 0x20000000
  let l7 := UInt64.ofNat (x % 0x20000000)
  x := x / 0x20000000
  let l8 := UInt64.ofNat (x % 0x20000000)
  x := x / 0x20000000
  return ⟨l0, l1, l2, l3, l4, l5, l6, l7, l8⟩

def toNat (a : Elem) : Nat :=
  a.l0.toNat * 2 ^ 0 +
  a.l1.toNat * 2 ^ 29 +
  a.l2.toNat * 2 ^ 58 +
  a.l3.toNat * 2 ^ 87 +
  a.l4.toNat * 2 ^ 116 +
  a.l5.toNat * 2 ^ 145 +
  a.l6.toNat * 2 ^ 174 +
  a.l7.toNat * 2 ^ 203 +
  a.l8.toNat * 2 ^ 232

@[inline] def canon (r0 r1 r2 r3 r4 r5 r6 r7 r8 : UInt64) : Elem := Id.run do
  let u0 := r0 + 977
  let s0 := u0 &&& mask29
  let u1 := r1 + (8 : UInt64) + (u0 >>> (29 : UInt64))
  let s1 := u1 &&& mask29
  let u2 := r2 + (u1 >>> 29)
  let s2 := u2 &&& mask29
  let u3 := r3 + (u2 >>> 29)
  let s3 := u3 &&& mask29
  let u4 := r4 + (u3 >>> 29)
  let s4 := u4 &&& mask29
  let u5 := r5 + (u4 >>> 29)
  let s5 := u5 &&& mask29
  let u6 := r6 + (u5 >>> 29)
  let s6 := u6 &&& mask29
  let u7 := r7 + (u6 >>> 29)
  let s7 := u7 &&& mask29
  let u8 := r8 + (u7 >>> 29)
  let s8 := u8 &&& mask24
  if u8 >>> 24 != 0 then
    return ⟨s0, s1, s2, s3, s4, s5, s6, s7, s8⟩
  else
    return ⟨r0, r1, r2, r3, r4, r5, r6, r7, r8⟩

@[inline] def reduce
    (d0 d1 d2 d3 d4 d5 d6 d7 d8 : UInt64)
    (d9 d10 d11 d12 d13 d14 d15 d16 : UInt64) : Elem := Id.run do
  let s0 := d0 &&& mask29
  let x1 := d1 + (d0 >>> 29)
  let s1 := x1 &&& mask29
  let x2 := d2 + (x1 >>> 29)
  let s2 := x2 &&& mask29
  let x3 := d3 + (x2 >>> 29)
  let s3 := x3 &&& mask29
  let x4 := d4 + (x3 >>> 29)
  let s4 := x4 &&& mask29
  let x5 := d5 + (x4 >>> 29)
  let s5 := x5 &&& mask29
  let x6 := d6 + (x5 >>> 29)
  let s6 := x6 &&& mask29
  let x7 := d7 + (x6 >>> 29)
  let s7 := x7 &&& mask29
  let x8 := d8 + (x7 >>> 29)
  let s8 := x8 &&& mask29
  let cMid := x8 >>> 29
  let h0 := d9 &&& mask29
  let y10 := d10 + (d9 >>> 29)
  let h1 := y10 &&& mask29
  let y11 := d11 + (y10 >>> 29)
  let h2 := y11 &&& mask29
  let y12 := d12 + (y11 >>> 29)
  let h3 := y12 &&& mask29
  let y13 := d13 + (y12 >>> 29)
  let h4 := y13 &&& mask29
  let y14 := d14 + (y13 >>> 29)
  let h5 := y14 &&& mask29
  let y15 := d15 + (y14 >>> 29)
  let h6 := y15 &&& mask29
  let y16 := d16 + (y15 >>> 29)
  let h7 := y16 &&& mask29
  let h8 := y16 >>> 29
  let h0Tot := h0 + cMid
  let scale : UInt64 := 31264
  let t0 := s0 + h0Tot * scale
  let t1 := s1 + h1 * scale + (h0Tot <<< 8)
  let t2 := s2 + h2 * scale + (h1 <<< 8)
  let t3 := s3 + h3 * scale + (h2 <<< 8)
  let t4 := s4 + h4 * scale + (h3 <<< 8)
  let t5 := s5 + h5 * scale + (h4 <<< 8)
  let t6 := s6 + h6 * scale + (h5 <<< 8)
  let t7 := s7 + h7 * scale + (h6 <<< 8)
  let t8 := s8 + h8 * scale + (h7 <<< 8)
  let u0 := t0 &&& mask29
  let u1 := (t1 &&& mask29) + (t0 >>> 29)
  let u2 := (t2 &&& mask29) + (t1 >>> 29)
  let u3 := (t3 &&& mask29) + (t2 >>> 29)
  let u4 := (t4 &&& mask29) + (t3 >>> 29)
  let u5 := (t5 &&& mask29) + (t4 >>> 29)
  let u6 := (t6 &&& mask29) + (t5 >>> 29)
  let u7 := (t7 &&& mask29) + (t6 >>> 29)
  let u8 := t8 + (t7 >>> 29)
  let cHi := (h8 <<< 13) + (u8 >>> 24)
  let v0 := u0 + cHi * (977 : UInt64)
  let v1 := u1 + (cHi <<< 3) + (v0 >>> 29)
  let v2 := u2 + (v1 >>> 29)
  let v3 := u3 + (v2 >>> 29)
  let v4 := u4 + (v3 >>> 29)
  let v5 := u5 + (v4 >>> 29)
  let v6 := u6 + (v5 >>> 29)
  let v7 := u7 + (v6 >>> 29)
  let v8 := (u8 &&& mask24) + (v7 >>> 29)
  return canon (v0 &&& mask29) (v1 &&& mask29) (v2 &&& mask29) (v3 &&& mask29) (v4 &&& mask29) (v5 &&& mask29) (v6 &&& mask29) (v7 &&& mask29) v8

@[inline] def add (a b : Elem) : Elem :=
  reduce (a.l0 + b.l0) (a.l1 + b.l1) (a.l2 + b.l2) (a.l3 + b.l3) (a.l4 + b.l4) (a.l5 + b.l5) (a.l6 + b.l6) (a.l7 + b.l7) (a.l8 + b.l8) 0 0 0 0 0 0 0 0

@[inline] def sub (a b : Elem) : Elem :=
  reduce (a.l0 + (0x40000000 : UInt64) - 1954 - b.l0)
    (a.l1 + (0x40000000 : UInt64) - 18 - b.l1)
    (a.l2 + (0x40000000 : UInt64) - 2 - b.l2)
    (a.l3 + (0x40000000 : UInt64) - 2 - b.l3)
    (a.l4 + (0x40000000 : UInt64) - 2 - b.l4)
    (a.l5 + (0x40000000 : UInt64) - 2 - b.l5)
    (a.l6 + (0x40000000 : UInt64) - 2 - b.l6)
    (a.l7 + (0x40000000 : UInt64) - 2 - b.l7)
    (a.l8 + (0x2000000 : UInt64) - 2 - b.l8)
    0 0 0 0 0 0 0 0

@[inline] def mul (a b : Elem) : Elem := Id.run do
  let d0 := a.l0 * b.l0
  let d1 := a.l0 * b.l1 + a.l1 * b.l0
  let d2 := a.l0 * b.l2 + a.l1 * b.l1 + a.l2 * b.l0
  let d3 := a.l0 * b.l3 + a.l1 * b.l2 + a.l2 * b.l1 + a.l3 * b.l0
  let d4 := a.l0 * b.l4 + a.l1 * b.l3 + a.l2 * b.l2 + a.l3 * b.l1 + a.l4 * b.l0
  let d5 := a.l0 * b.l5 + a.l1 * b.l4 + a.l2 * b.l3 + a.l3 * b.l2 + a.l4 * b.l1 + a.l5 * b.l0
  let d6 := a.l0 * b.l6 + a.l1 * b.l5 + a.l2 * b.l4 + a.l3 * b.l3 + a.l4 * b.l2 + a.l5 * b.l1 + a.l6 * b.l0
  let d7 := a.l0 * b.l7 + a.l1 * b.l6 + a.l2 * b.l5 + a.l3 * b.l4 + a.l4 * b.l3 + a.l5 * b.l2 + a.l6 * b.l1 + a.l7 * b.l0
  let d8 := a.l0 * b.l8 + a.l1 * b.l7 + a.l2 * b.l6 + a.l3 * b.l5 + a.l4 * b.l4 + a.l5 * b.l3 + a.l6 * b.l2 + a.l7 * b.l1 + a.l8 * b.l0
  let d9 := a.l1 * b.l8 + a.l2 * b.l7 + a.l3 * b.l6 + a.l4 * b.l5 + a.l5 * b.l4 + a.l6 * b.l3 + a.l7 * b.l2 + a.l8 * b.l1
  let d10 := a.l2 * b.l8 + a.l3 * b.l7 + a.l4 * b.l6 + a.l5 * b.l5 + a.l6 * b.l4 + a.l7 * b.l3 + a.l8 * b.l2
  let d11 := a.l3 * b.l8 + a.l4 * b.l7 + a.l5 * b.l6 + a.l6 * b.l5 + a.l7 * b.l4 + a.l8 * b.l3
  let d12 := a.l4 * b.l8 + a.l5 * b.l7 + a.l6 * b.l6 + a.l7 * b.l5 + a.l8 * b.l4
  let d13 := a.l5 * b.l8 + a.l6 * b.l7 + a.l7 * b.l6 + a.l8 * b.l5
  let d14 := a.l6 * b.l8 + a.l7 * b.l7 + a.l8 * b.l6
  let d15 := a.l7 * b.l8 + a.l8 * b.l7
  let d16 := a.l8 * b.l8
  return reduce d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16

@[inline] def sqr (a : Elem) : Elem := Id.run do
  let d0 := a.l0 * a.l0
  let d1 := (2 : UInt64) * a.l0 * a.l1
  let d2 := (2 : UInt64) * a.l0 * a.l2 + a.l1 * a.l1
  let d3 := (2 : UInt64) * a.l0 * a.l3 + (2 : UInt64) * a.l1 * a.l2
  let d4 := (2 : UInt64) * a.l0 * a.l4 + (2 : UInt64) * a.l1 * a.l3 + a.l2 * a.l2
  let d5 := (2 : UInt64) * a.l0 * a.l5 + (2 : UInt64) * a.l1 * a.l4 + (2 : UInt64) * a.l2 * a.l3
  let d6 := (2 : UInt64) * a.l0 * a.l6 + (2 : UInt64) * a.l1 * a.l5 + (2 : UInt64) * a.l2 * a.l4 + a.l3 * a.l3
  let d7 := (2 : UInt64) * a.l0 * a.l7 + (2 : UInt64) * a.l1 * a.l6 + (2 : UInt64) * a.l2 * a.l5 + (2 : UInt64) * a.l3 * a.l4
  let d8 := (2 : UInt64) * a.l0 * a.l8 + (2 : UInt64) * a.l1 * a.l7 + (2 : UInt64) * a.l2 * a.l6 + (2 : UInt64) * a.l3 * a.l5 + a.l4 * a.l4
  let d9 := (2 : UInt64) * a.l1 * a.l8 + (2 : UInt64) * a.l2 * a.l7 + (2 : UInt64) * a.l3 * a.l6 + (2 : UInt64) * a.l4 * a.l5
  let d10 := (2 : UInt64) * a.l2 * a.l8 + (2 : UInt64) * a.l3 * a.l7 + (2 : UInt64) * a.l4 * a.l6 + a.l5 * a.l5
  let d11 := (2 : UInt64) * a.l3 * a.l8 + (2 : UInt64) * a.l4 * a.l7 + (2 : UInt64) * a.l5 * a.l6
  let d12 := (2 : UInt64) * a.l4 * a.l8 + (2 : UInt64) * a.l5 * a.l7 + a.l6 * a.l6
  let d13 := (2 : UInt64) * a.l5 * a.l8 + (2 : UInt64) * a.l6 * a.l7
  let d14 := (2 : UInt64) * a.l6 * a.l8 + a.l7 * a.l7
  let d15 := (2 : UInt64) * a.l7 * a.l8
  let d16 := a.l8 * a.l8
  return reduce d0 d1 d2 d3 d4 d5 d6 d7 d8 d9 d10 d11 d12 d13 d14 d15 d16

def pow (base : Elem) (exponent : Nat) : Elem := Id.run do
  let mut e := exponent
  let mut result := ofNat 1
  let mut power := base
  while e > 0 do
    if e % 2 == 1 then result := mul result power
    e := e / 2
    if e > 0 then power := sqr power
  return result

def inverse (a : Elem) : Elem := pow a (modulus - 2)

def isZero (a : Elem) : Bool :=
  a.l0 == 0 && a.l1 == 0 && a.l2 == 0 && a.l3 == 0 && a.l4 == 0 &&
  a.l5 == 0 && a.l6 == 0 && a.l7 == 0 && a.l8 == 0

instance : Add Elem := ⟨add⟩
instance : Sub Elem := ⟨sub⟩
instance : Mul Elem := ⟨mul⟩

end FixedField9
