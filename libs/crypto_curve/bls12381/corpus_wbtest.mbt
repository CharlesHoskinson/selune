///|
/// A value of the small evaluator that runs the Plutus corpus cases against
/// this package.
priv enum Cv {
  CInt(@bigint.BigInt)
  CBytes(Bytes)
  CBool(Bool)
  CG1(G1)
  CG2(G2)
  CMl(MlResult)
  CList(Array[Cv])
}

///|
priv struct CorpusReader {
  src : String
  mut pos : Int
  /// Decoded points for `(uncompress #n)`, by builtin and constant index. The
  /// corpus uses 195 constants in about 800 places.
  g1_cache : Map[Int, Result[G1, String]]
  g2_cache : Map[Int, Result[G2, String]]
}

///|
fn CorpusReader::peek(self : CorpusReader) -> Int {
  if self.pos < self.src.length() {
    self.src[self.pos].to_int()
  } else {
    -1
  }
}

///|
fn CorpusReader::skip_ws(self : CorpusReader) -> Unit {
  while self.peek() == 32 {
    self.pos = self.pos + 1
  }
}

///|
/// The characters up to the next space, `)` or `]`.
fn CorpusReader::token(self : CorpusReader) -> String {
  let start = self.pos
  while true {
    let c = self.peek()
    if c == -1 || c == 32 || c == 41 || c == 93 {
      break
    }
    self.pos = self.pos + 1
  }
  self.src.unsafe_substring(start~, end=self.pos)
}

///|
fn parse_decimal(s : String) -> @bigint.BigInt {
  let mut acc = tb_zero
  let mut neg = false
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c == 45 {
      neg = true
    } else {
      acc = acc * tb_int(10) + tb_int(c - 48)
    }
  }
  if neg {
    tb_zero - acc
  } else {
    acc
  }
}

///|
fn parse_index(s : String) -> Int {
  let mut acc = 0
  for i = 0; i < s.length(); i = i + 1 {
    acc = acc * 10 + (s[i].to_int() - 48)
  }
  acc
}

///|
fn cv_ints(l : Array[Cv]) -> Array[@bigint.BigInt] {
  l.map(fn(v) {
    match v {
      CInt(k) => k
      _ => abort("corpus: expected an integer in a list")
    }
  })
}

///|
/// The reference implementation of `multiScalarMul` fails if a scalar is
/// outside `[-2^4095, 2^4095 - 1]`. This rule is part of the builtin, not of
/// `g1_multi_scalar_mul`, which accepts every integer. The evaluator applies
/// the rule to every scalar of the list. The corpus does not show if the
/// reference also applies it to a scalar that has no matching point.
fn msm_scalars_in_range(ks : Array[Cv]) -> Bool {
  let bound = tb_one << 4095
  for v in ks {
    match v {
      CInt(k) => if k >= bound || k < tb_zero - bound { return false }
      _ => ()
    }
  }
  true
}

///|
/// The largest and the smallest integer literal of a corpus program.
fn corpus_int_extremes(program : String) -> (@bigint.BigInt, @bigint.BigInt) {
  let mut hi = tb_zero
  let mut lo = tb_zero
  let n = program.length()
  let mut i = 0
  while i < n {
    let c = program[i].to_int()
    let prev = if i == 0 { 32 } else { program[i - 1].to_int() }
    if c == 105 && (prev == 32 || prev == 91) {
      let mut j = i + 1
      while j < n &&
            (program[j].to_int() == 45 ||
            (program[j].to_int() >= 48 && program[j].to_int() <= 57)) {
        j = j + 1
      }
      let v = parse_decimal(program.unsafe_substring(start=i + 1, end=j))
      if v > hi {
        hi = v
      }
      if v < lo {
        lo = v
      }
      i = j
    } else {
      i = i + 1
    }
  }
  (hi, lo)
}

///|
test "corpus: the scalar bound of multiScalarMul is 2^4095" {
  let bound = tb_one << 4095
  let mut seen = 0
  for entry in corpus_cases {
    let (name, program, expected) = entry
    let (hi, lo) = corpus_int_extremes(program)
    if name.has_suffix("multiScalarMul-13a") {
      assert_eq(hi, bound - tb_one)
      assert_true(expected != "FAIL")
      seen = seen + 1
    } else if name.has_suffix("multiScalarMul-13b") {
      assert_eq(hi, bound)
      assert_eq(expected, "FAIL")
      seen = seen + 1
    } else if name.has_suffix("multiScalarMul-13c") {
      assert_eq(lo, tb_zero - bound)
      assert_true(expected != "FAIL")
      seen = seen + 1
    } else if name.has_suffix("multiScalarMul-13d") {
      assert_eq(lo, tb_zero - bound - tb_one)
      assert_eq(expected, "FAIL")
      seen = seen + 1
    }
  }
  assert_eq(seen, 8)
}

///|
fn bytes_concat(a : Bytes, b : Bytes) -> Bytes {
  let out : FixedArray[Byte] = FixedArray::make(a.length() + b.length(), b'\x00')
  for i = 0; i < a.length(); i = i + 1 {
    out[i] = a[i]
  }
  for i = 0; i < b.length(); i = i + 1 {
    out[a.length() + i] = b[i]
  }
  Bytes::from_array(out)
}

///|
/// Apply one builtin. `Err` is an evaluation failure.
fn corpus_apply(name : String, args : Array[Cv]) -> Result[Cv, String] {
  match (name, args) {
    (
      "bls12_381_G1_multiScalarMul"
      | "bls12_381_G2_multiScalarMul",
      [CList(ks), CList(_)],
    ) if !msm_scalars_in_range(ks) =>
      Err("multiScalarMul: a scalar is outside the 4096-bit signed range")
    ("bls12_381_G1_add", [CG1(a), CG1(b)]) => Ok(CG1(g1_add(a, b)))
    ("bls12_381_G1_neg", [CG1(a)]) => Ok(CG1(g1_neg(a)))
    ("bls12_381_G1_scalarMul", [CInt(k), CG1(a)]) =>
      Ok(CG1(g1_scalar_mul(k, a)))
    ("bls12_381_G1_equal", [CG1(a), CG1(b)]) => Ok(CBool(g1_equal(a, b)))
    ("bls12_381_G1_compress", [CG1(a)]) => Ok(CBytes(g1_compress(a)))
    ("bls12_381_G1_uncompress", [CBytes(b)]) => g1_uncompress(b).map(fn(p) { CG1(p) })
    ("bls12_381_G1_hashToGroup", [CBytes(msg), CBytes(dst)]) =>
      g1_hash_to_group(msg, dst).map(fn(p) { CG1(p) })
    ("bls12_381_G1_multiScalarMul", [CList(ks), CList(ps)]) =>
      Ok(
        CG1(
          g1_multi_scalar_mul(
            cv_ints(ks),
            ps.map(fn(v) {
              match v {
                CG1(p) => p
                _ => abort("corpus: expected a G1 element in a list")
              }
            }),
          ),
        ),
      )
    ("bls12_381_G2_add", [CG2(a), CG2(b)]) => Ok(CG2(g2_add(a, b)))
    ("bls12_381_G2_neg", [CG2(a)]) => Ok(CG2(g2_neg(a)))
    ("bls12_381_G2_scalarMul", [CInt(k), CG2(a)]) =>
      Ok(CG2(g2_scalar_mul(k, a)))
    ("bls12_381_G2_equal", [CG2(a), CG2(b)]) => Ok(CBool(g2_equal(a, b)))
    ("bls12_381_G2_compress", [CG2(a)]) => Ok(CBytes(g2_compress(a)))
    ("bls12_381_G2_uncompress", [CBytes(b)]) => g2_uncompress(b).map(fn(p) { CG2(p) })
    ("bls12_381_G2_hashToGroup", [CBytes(msg), CBytes(dst)]) =>
      g2_hash_to_group(msg, dst).map(fn(p) { CG2(p) })
    ("bls12_381_G2_multiScalarMul", [CList(ks), CList(ps)]) =>
      Ok(
        CG2(
          g2_multi_scalar_mul(
            cv_ints(ks),
            ps.map(fn(v) {
              match v {
                CG2(p) => p
                _ => abort("corpus: expected a G2 element in a list")
              }
            }),
          ),
        ),
      )
    ("bls12_381_millerLoop", [CG1(p), CG2(q)]) => Ok(CMl(miller_loop(p, q)))
    ("bls12_381_mulMlResult", [CMl(a), CMl(b)]) => Ok(CMl(ml_mul(a, b)))
    ("bls12_381_finalVerify", [CMl(a), CMl(b)]) =>
      Ok(CBool(final_verify(a, b)))
    ("mkCons", [v, CList(l)]) => {
      let out : Array[Cv] = [v]
      for x in l {
        out.push(x)
      }
      Ok(CList(out))
    }
    ("equalsByteString", [CBytes(a), CBytes(b)]) => Ok(CBool(a == b))
    ("appendByteString", [CBytes(a), CBytes(b)]) =>
      Ok(CBytes(bytes_concat(a, b)))
    ("addInteger", [CInt(a), CInt(b)]) => Ok(CInt(a + b))
    ("multiplyInteger", [CInt(a), CInt(b)]) => Ok(CInt(a * b))
    ("sha2_256", [CBytes(a)]) => Ok(CBytes(sha256(a)))
    _ => abort("corpus: unsupported builtin or argument types: " + name)
  }
}

///|
fn CorpusReader::eval(self : CorpusReader) -> Result[Cv, String] {
  self.skip_ws()
  let c = self.peek()
  if c == 40 {
    // '(' name arg* ')'
    self.pos = self.pos + 1
    let name = self.token()
    // `(uncompress #n)` with a cache.
    self.skip_ws()
    if self.peek() == 35 &&
      (name == "bls12_381_G1_uncompress" || name == "bls12_381_G2_uncompress") {
      self.pos = self.pos + 1
      let idx = parse_index(self.token())
      self.skip_ws()
      self.pos = self.pos + 1
      let b = bytes_from_hex(corpus_bytes[idx])
      if name == "bls12_381_G1_uncompress" {
        let r = match self.g1_cache.get(idx) {
          Some(r) => r
          None => {
            let r = g1_uncompress(b)
            self.g1_cache[idx] = r
            r
          }
        }
        return r.map(fn(p) { CG1(p) })
      } else {
        let r = match self.g2_cache.get(idx) {
          Some(r) => r
          None => {
            let r = g2_uncompress(b)
            self.g2_cache[idx] = r
            r
          }
        }
        return r.map(fn(p) { CG2(p) })
      }
    }
    let args : Array[Cv] = []
    while true {
      self.skip_ws()
      if self.peek() == 41 {
        self.pos = self.pos + 1
        break
      }
      match self.eval() {
        Ok(v) => args.push(v)
        Err(e) => return Err(e)
      }
    }
    corpus_apply(name, args)
  } else if c == 91 {
    // '[' item* ']'
    self.pos = self.pos + 1
    let items : Array[Cv] = []
    while true {
      self.skip_ws()
      if self.peek() == 93 {
        self.pos = self.pos + 1
        break
      }
      match self.eval() {
        Ok(v) => items.push(v)
        Err(e) => return Err(e)
      }
    }
    Ok(CList(items))
  } else {
    let t = self.token()
    if t == "true" {
      Ok(CBool(true))
    } else if t == "false" {
      Ok(CBool(false))
    } else if t.has_prefix("#") {
      Ok(
        CBytes(
          bytes_from_hex(
            corpus_bytes[parse_index(t.unsafe_substring(start=1, end=t.length()))],
          ),
        ),
      )
    } else if t.has_prefix("x") {
      Ok(CBytes(bytes_from_hex(t.unsafe_substring(start=1, end=t.length()))))
    } else if t.has_prefix("i") {
      Ok(CInt(parse_decimal(t.unsafe_substring(start=1, end=t.length()))))
    } else {
      abort("corpus: unexpected token " + t)
    }
  }
}

///|
fn cv_show(v : Result[Cv, String]) -> String {
  match v {
    Err(_) => "FAIL"
    Ok(CBool(b)) => if b { "true" } else { "false" }
    Ok(CBytes(b)) => "bytes:" + hex_of(b)
    Ok(CInt(k)) => "int:" + k.to_string()
    Ok(CG1(p)) => "g1:" + g1_hex(p)
    Ok(CG2(p)) => "g2:" + g2_hex(p)
    Ok(CMl(_)) => "ml"
    Ok(CList(_)) => "list"
  }
}

///|
test "corpus: every bls12_381 case of the Plutus conformance suite" {
  let g1_cache : Map[Int, Result[G1, String]] = Map([])
  let g2_cache : Map[Int, Result[G2, String]] = Map([])
  let wrong : Array[String] = []
  let mut failures_expected = 0
  for entry in corpus_cases {
    let (name, program, expected) = entry
    let got = cv_show(
      ({ src: program, pos: 0, g1_cache, g2_cache } : CorpusReader).eval(),
    )
    let want = if expected == "FAIL" {
      failures_expected = failures_expected + 1
      "FAIL"
    } else {
      cv_show(
        ({ src: expected, pos: 0, g1_cache, g2_cache } : CorpusReader).eval(),
      )
    }
    if got != want {
      wrong.push(name + ": got " + got + ", want " + want)
    }
  }
  assert_eq(corpus_cases.length(), 153)
  assert_eq(failures_expected, 28)
  assert_eq(wrong, [])
}

///|
test "corpus: textual G1 and G2 constants decode as the reference parser does" {
  assert_eq(corpus_parser_cases.length(), 26)
  let mut accepted = 0
  for entry in corpus_parser_cases {
    let (name, group, literal, verdict) = entry
    if !literal.has_prefix("0x") {
      // A syntax error, which is outside this package.
      assert_eq(verdict, "error")
      continue
    }
    let hex = literal.unsafe_substring(start=2, end=literal.length())
    let got = if group == "1" {
      match g1_uncompress(bytes_from_hex(hex)) {
        Ok(p) => {
          // The reference prints the same literal.
          assert_eq(g1_hex(p), hex)
          "ok"
        }
        Err(_) => "error"
      }
    } else {
      match g2_uncompress(bytes_from_hex(hex)) {
        Ok(p) => {
          assert_eq(g2_hex(p), hex)
          "ok"
        }
        Err(_) => "error"
      }
    }
    if got != verdict {
      fail("parser case " + name + ": got " + got + ", want " + verdict)
    }
    if got == "ok" {
      accepted = accepted + 1
    }
  }
  assert_eq(accepted, 6)
}
