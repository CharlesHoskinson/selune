///|
test "interface-digest CLI without coherence matches library digest" {
  let sig = "pub fn f(x : Int) -> Int"
  let got = compute_interface_digest_cli(["identity-cli", "interface-digest", sig])
  let expected = @id.compute_interface_digest(sig).to_string()
  assert_eq(got, Ok(expected))
  assert_true(expected.has_prefix("if:sha256:"))
}

///|
test "interface-digest CLI with --coherence supports multiple and repeated flags" {
  let sig = "pub fn f(x : Int) -> Int"
  let plain = compute_interface_digest_cli(["identity-cli", "interface-digest", sig])
  let with_coh_multi = compute_interface_digest_cli([
    "identity-cli", "interface-digest", sig, "--coherence", "impl Show for Token",
    "impl Eq for Token",
  ])
  let with_coh_repeated = compute_interface_digest_cli([
    "identity-cli", "interface-digest", sig, "--coherence", "impl Eq for Token",
    "--coherence", "impl Show for Token",
  ])
  let expected = @id.compute_interface_digest(
    sig,
    trait_coherence_set=["impl Show for Token", "impl Eq for Token"],
  ).to_string()
  assert_eq(with_coh_multi, Ok(expected))
  assert_eq(with_coh_repeated, Ok(expected))
  assert_true(plain != with_coh_multi)
}

///|
test "interface-digest CLI rejects malformed arguments" {
  assert_true(
    compute_interface_digest_cli([
      "identity-cli", "interface-digest", "pub fn f(x : Int) -> Int", "--coherence",
    ])
    is Err(_),
  )
  assert_true(
    compute_interface_digest_cli([
      "identity-cli", "interface-digest", "--coherence", "impl Show for Token",
    ])
    is Err(_),
  )
  assert_true(
    compute_interface_digest_cli([
      "identity-cli", "interface-digest", "pub fn f(x : Int) -> Int", "extra",
    ])
    is Err(_),
  )
}
