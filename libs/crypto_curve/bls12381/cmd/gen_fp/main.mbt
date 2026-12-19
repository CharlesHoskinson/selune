///|
/// Generator of `fp_unrolled.mbt`, the arithmetic of GF(p) with the loops
/// over the 12 limbs written out.
///
/// Run, from `libs/crypto_curve`:
/// `moon run --target wasm-gc bls12381/cmd/gen_fp > bls12381/fp_unrolled.mbt`
/// The program takes no input. Its output depends only on the modulus below.
const P_HEX : String = "1a0111ea397fe69a4b1ba7b6434bacd764774b84f38512bf6730d2a0f6b0f6241eabfffeb153ffffb9feffffffffaaab"

///|
/// Limb `i` of the modulus: bits `32 i` to `32 i + 31`.
fn p_limb(i : Int) -> UInt {
  // The string has 96 digits. Limb `i` is the 8 digits that end `8 i` digits
  // before the end.
  let end = P_HEX.length() - 8 * i
  let mut v = 0U
  for k = end - 8; k < end; k = k + 1 {
    let c = P_HEX[k].to_int()
    let d = if c >= 97 { c - 87 } else { c - 48 }
    v = (v << 4) | d.reinterpret_as_uint()
  }
  v
}

///|
/// The low 16 bits as 4 hexadecimal digits, lower case.
fn hex4(v : UInt) -> String {
  let digits = "0123456789abcdef"
  let sb = StringBuilder()
  for i = 3; i >= 0; i = i - 1 {
    sb.write_char(digits[((v >> (4 * i)) & 15U).reinterpret_as_int()].unsafe_to_char())
  }
  sb.to_string()
}

///|
/// The last subtraction: `t0 .. t11` hold a value below `2p`.
fn emit_final(o : StringBuilder) -> Unit {
  o.write_string("  let d0 = t0 - FP_P0\n")
  for j = 1; j < 12; j = j + 1 {
    o.write_string("  let d\{j} = t\{j} - FP_P\{j} - (d\{j - 1} >> 63)\n")
  }
  o.write_string("  if (d11 >> 63) == 0UL {\n    [\n")
  for j = 0; j < 12; j = j + 1 {
    o.write_string("      d\{j}.to_uint(),\n")
  }
  o.write_string("    ]\n  } else {\n    [\n")
  for j = 0; j < 12; j = j + 1 {
    o.write_string("      t\{j}.to_uint(),\n")
  }
  o.write_string("    ]\n  }\n")
}

///|
fn emit_mul(o : StringBuilder) -> Unit {
  let text =
    #|///|
    #|/// Montgomery multiplication: returns `a * b / R mod p`, fully reduced.
    #|///
    #|/// `b` must be below `p`. `a` can be any integer below `2^384`; the result is
    #|/// still fully reduced, because the value before the last subtraction is below
    #|/// `(2^384 * p + 2^384 * p) / 2^384 = 2p`. `fp_from_raw` uses this.
    #|///
    #|/// Each of the 12 rounds interleaves the multiplication by one limb of `b`
    #|/// with one Montgomery reduction step. The two carry chains stay separate.
    #|/// Overflow margin: `t + a * b + c1 <= (2^32 - 1) + (2^32 - 1)^2 + (2^32 - 1)
    #|/// = 2^64 - 1`, and the same bound holds for the reduction chain.
    #|fn fp_mul(a : Fp, b : Fp) -> Fp {
    #|
  o.write_string(text)
  for j = 0; j < 12; j = j + 1 {
    o.write_string("  let a\{j} = a[\{j}].to_uint64()\n")
  }
  for j = 0; j < 12; j = j + 1 {
    o.write_string("  let mut t\{j} = 0UL\n")
  }
  for v in ["top", "bi", "s", "m", "r", "c1", "c2"] {
    o.write_string("  let mut \{v} = 0UL\n")
  }
  for i = 0; i < 12; i = i + 1 {
    o.write_string("  bi = b[\{i}].to_uint64()\n")
    o.write_string("  s = t0 + a0 * bi\n")
    o.write_string("  m = (s.to_uint() * FP_N0).to_uint64()\n")
    o.write_string("  r = (s & M32) + m * FP_P0\n")
    o.write_string("  c1 = s >> 32\n  c2 = r >> 32\n")
    for j = 1; j < 12; j = j + 1 {
      o.write_string("  s = t\{j} + a\{j} * bi + c1\n")
      o.write_string("  c1 = s >> 32\n")
      o.write_string("  r = (s & M32) + m * FP_P\{j} + c2\n")
      o.write_string("  c2 = r >> 32\n")
      o.write_string("  t\{j - 1} = r & M32\n")
    }
    o.write_string("  s = top + c1 + c2\n  t11 = s & M32\n  top = s >> 32\n")
  }
  o.write_string(
    "  // The value is below 2p < 2^382, so `top` is 0 here.\n  ignore(top)\n",
  )
  emit_final(o)
  o.write_string("}\n\n")
}

///|
fn emit_add(o : StringBuilder) -> Unit {
  o.write_string("///|\nfn fp_add(a : Fp, b : Fp) -> Fp {\n")
  o.write_string("  let t0 = a[0].to_uint64() + b[0].to_uint64()\n")
  for j = 1; j < 12; j = j + 1 {
    o.write_string(
      "  let t\{j} = a[\{j}].to_uint64() + b[\{j}].to_uint64() + (t\{j - 1} >> 32)\n",
    )
  }
  o.write_string(
    "  // a + b < 2p < 2^382, so there is no carry out of limb 11.\n",
  )
  for j = 0; j < 12; j = j + 1 {
    o.write_string("  let t\{j} = t\{j} & M32\n")
  }
  emit_final(o)
  o.write_string("}\n\n")
}

///|
fn emit_sub(o : StringBuilder) -> Unit {
  o.write_string("///|\nfn fp_sub(a : Fp, b : Fp) -> Fp {\n")
  o.write_string("  let d0 = a[0].to_uint64() - b[0].to_uint64()\n")
  for j = 1; j < 12; j = j + 1 {
    o.write_string(
      "  let d\{j} = a[\{j}].to_uint64() - b[\{j}].to_uint64() - (d\{j - 1} >> 63)\n",
    )
  }
  o.write_string("  if (d11 >> 63) == 0UL {\n    [\n")
  for j = 0; j < 12; j = j + 1 {
    o.write_string("      d\{j}.to_uint(),\n")
  }
  o.write_string("    ]\n  } else {\n    let s0 = (d0 & M32) + FP_P0\n")
  for j = 1; j < 12; j = j + 1 {
    o.write_string(
      "    let s\{j} = (d\{j} & M32) + FP_P\{j} + (s\{j - 1} >> 32)\n",
    )
  }
  o.write_string("    [\n")
  for j = 0; j < 12; j = j + 1 {
    o.write_string("      s\{j}.to_uint(),\n")
  }
  o.write_string("    ]\n  }\n}\n")
}

///|
fn emit_sq(o : StringBuilder) -> Unit {
  let text =
    #|
    #|///|
    #|/// Montgomery squaring: returns `a * a / R mod p`, fully reduced, for
    #|/// `a` below `p`.
    #|///
    #|/// 1. The 66 products `a[i] * a[j]` with `i < j` go to the limbs
    #|///    `r0 .. r23`. 2. The function doubles that sum and adds the 12 squares
    #|///    `a[i]^2`. 3. 12 Montgomery reduction steps divide by `R`.
    #|/// The square is below `p^2`, so the value before the last subtraction is
    #|/// below `(p^2 + 2^384 * p) / 2^384 < 2p`.
    #|fn fp_sq(a : Fp) -> Fp {
    #|
  o.write_string(text)
  for j = 0; j < 12; j = j + 1 {
    o.write_string("  let a\{j} = a[\{j}].to_uint64()\n")
  }
  for j = 0; j < 24; j = j + 1 {
    o.write_string("  let mut r\{j} = 0UL\n")
  }
  o.write_string("  let mut s = 0UL\n  let mut c = 0UL\n  let mut m = 0UL\n")
  for i = 0; i < 11; i = i + 1 {
    o.write_string("  c = 0UL\n")
    for j = i + 1; j < 12; j = j + 1 {
      o.write_string("  s = r\{i + j} + a\{i} * a\{j} + c\n")
      o.write_string("  r\{i + j} = s & M32\n  c = s >> 32\n")
    }
    o.write_string("  r\{i + 12} = c\n")
  }
  for k = 23; k >= 1; k = k - 1 {
    o.write_string("  r\{k} = ((r\{k} << 1) | (r\{k - 1} >> 31)) & M32\n")
  }
  o.write_string("  c = 0UL\n")
  for i = 0; i < 12; i = i + 1 {
    o.write_string("  m = a\{i} * a\{i}\n")
    o.write_string("  s = r\{2 * i} + (m & M32) + c\n")
    o.write_string("  r\{2 * i} = s & M32\n")
    o.write_string("  s = r\{2 * i + 1} + (m >> 32) + (s >> 32)\n")
    o.write_string("  r\{2 * i + 1} = s & M32\n  c = s >> 32\n")
  }
  o.write_string("  let mut e = 0UL\n")
  for i = 0; i < 12; i = i + 1 {
    o.write_string("  m = (r\{i}.to_uint() * FP_N0).to_uint64()\n")
    o.write_string("  c = (r\{i} + m * FP_P0) >> 32\n")
    for j = 1; j < 12; j = j + 1 {
      o.write_string("  s = r\{i + j} + m * FP_P\{j} + c\n")
      o.write_string("  r\{i + j} = s & M32\n  c = s >> 32\n")
    }
    o.write_string("  s = r\{i + 12} + c + e\n")
    o.write_string("  r\{i + 12} = s & M32\n  e = s >> 32\n")
  }
  o.write_string(
    "  // The value is below 2p < 2^382, so `e` is 0 here.\n  ignore(e)\n",
  )
  for j = 0; j < 12; j = j + 1 {
    o.write_string("  let t\{j} = r\{j + 12}\n")
  }
  emit_final(o)
  o.write_string("}")
}

///|
fn main {
  let o = StringBuilder()
  let text =
    #|// Generated by `cmd/gen_fp`. Do not edit by hand.
    #|//
    #|// Unrolled arithmetic of GF(p). The limbs of an operand are in local
    #|// variables of type `UInt64`, each below `2^32`. The functions have the
    #|// same contracts as the loops in `fp_js.mbt`; `field_wbtest.mbt` compares
    #|// them with `BigInt` arithmetic.
    #|
    #|///|
    #|const M32 : UInt64 = 0xFFFF_FFFFUL
    #|
    #|
  o.write_string(text)
  for i = 0; i < 12; i = i + 1 {
    let hi = hex4(p_limb(i) >> 16)
    let lo = hex4(p_limb(i))
    o.write_string("///|\nconst FP_P\{i} : UInt64 = 0x\{hi}_\{lo}UL\n\n")
  }
  // -p^-1 mod 2^32, by Newton iteration.
  let p0 = p_limb(0)
  let mut inv = 1U
  for i = 0; i < 6; i = i + 1 {
    inv = inv * (2U - p0 * inv)
  }
  let n0 = hex4((0U - inv) >> 16) + hex4(0U - inv)
  o.write_string("///|\n/// `-p^-1 mod 2^32`.\nconst FP_N0 : UInt = 0x\{n0}U\n\n")
  emit_mul(o)
  emit_add(o)
  emit_sub(o)
  emit_sq(o)
  println(o.to_string())
}
