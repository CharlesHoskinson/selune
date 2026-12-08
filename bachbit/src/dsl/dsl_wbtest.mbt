///|
test "lex_wzr preserves unicode comments and exact UTF-8 byte spans" {
  let src = "// café 🎵\ntempo 124\nkick: s(\"bd*4\").gain(0.9)\n"
  let (tokens, diags) = lex_wzr(src)
  assert_eq(diags.length(), 0)
  let buf = StringBuilder()
  for t in tokens {
    buf.write_string(t.text)
    assert_eq(slice_span(src, t.span), t.text)
  }
  assert_eq(buf.to_string(), src)
}

///|
test "parse_double_str handles ints, decimals, and negative numbers" {
  assert_eq(parse_double_str("124"), Some(124.0))
  assert_eq(parse_double_str("-1.5"), Some(-1.5))
  assert_eq(parse_double_str("0.25"), Some(0.25))
  assert_eq(parse_double_str("abc"), None)
  assert_eq(parse_double_str(""), None)
}

///|
test "euclid_hits computes tresillo (3,8) and cinquillo (5,8)" {
  let t = euclid_hits(3, 8, 0)
  assert_eq(t.length(), 8)
  let mut count = 0
  for h in t {
    if h {
      count = count + 1
    }
  }
  assert_eq(count, 3)
  let c = euclid_hits(5, 8, 0)
  let mut c_count = 0
  for h in c {
    if h {
      c_count = c_count + 1
    }
  }
  assert_eq(c_count, 5)
}

///|
test "levenshtein_distance and suggest_control_name match close typos" {
  assert_eq(levenshtein_distance("lpf", "lfp"), 2)
  assert_eq(levenshtein_distance("gain", "gaim"), 1)
  assert_eq(suggest_control_name("gaim"), Some("gain"))
  assert_eq(suggest_control_name("resonnance"), Some("resonance"))
  assert_eq(suggest_control_name("zzzzzzzzzz"), None)
}

///|
test "cst lossless round-trip on valid and broken buffers" {
  let samples = [
    "tempo 128\nbars 4\nmaster { ceiling: -1.0, drive: 0.2 }\nkick: s(\"bd*4\").gain(0.9)\n",
    "// broken paren & string\nkick: s(\"bd*4).gain(0.9\n$$$ stray\nbass: note(\"<c2 g1>\").lpf(600)\n",
    "/* block comment */\nlead: chord(\"<Cm7 Fm7>\")\n  .voicing()\n  // chain comment\n  .room(0.4)\n",
  ]
  for src in samples {
    let parsed = parse_cst(src)
    assert_eq(cst_print(parsed.root), src)
  }
}
