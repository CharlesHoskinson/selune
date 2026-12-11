///| V032-H-039..041 and V032-H-043..046 unit & negative-control whitebox tests.

///|
test "V032-H-039 WD-DRIFT-001 auto-discovers proof scopes, normalizes length-prefixed body tokens, and catches drift/parse/ambiguity" {
  // 1. Comment & whitespace edits keep length-prefixed token digest bit-identical
  let prod_v1 =
    #|pub fn clamp_epoch(epoch : Int64) -> Int64 {
    #|  if epoch < 0L {
    #|    0L
    #|  } else {
    #|    epoch + 1L
    #|  }
    #|}
    #|
  let proof_v1_reformatted =
    #|/// @mirror-of libs/demo/epoch.mbt::clamp_epoch
    #|// Leading comment
    #|pub fn clamp_epoch(epoch : Int64) -> Int64 where {
    #|  proof_ensure: res => res >= 0L,
    #|} {
    #|  /* block comment */
    #|  if   epoch<0L { 0L } else { epoch + 1L } // inline comment
    #|}
    #|
  let d1 = normalize_mbt_fn_body_digest(prod_v1, "clamp_epoch", false)
  let d2 = normalize_mbt_fn_body_digest(proof_v1_reformatted, "clamp_epoch", false)
  assert_true(d1.ok)
  assert_true(d2.ok)
  assert_eq(d1.sha256, d2.sha256)
  assert_eq(d1.canonical_tokens, d2.canonical_tokens)
  assert_true(d1.canonical_tokens.contains("ID:5:epoch\n"))
  assert_true(d1.canonical_tokens.contains("LIT:2:1L\n"))
  assert_true(d1.canonical_tokens.contains("OP:1:+\n"))

  let prod_map : Map[String, String] = Map([])
  prod_map["libs/demo/epoch.mbt"] = prod_v1
  let clean_files : Array[ProofScopeFile] = [
    {
      path: "proofs/demo/epoch_mirror.mbt",
      content: proof_v1_reformatted,
      pkg_moon_pkg: "proof_enabled = true\n",
    },
    {
      path: "proofs/demo/model_only.mbt",
      content: "/// @proof-scope model-only\npub fn lemma(x : Int) -> Int { x }\n",
      pkg_moon_pkg: "proof_enabled = true\n",
    },
    {
      path: "libs/cardano_ledger/kernels/conway_kernels.mbt",
      content: "pub fn add_ok(a : Int64, b : Int64) -> Int64 { a + b }\n",
      pkg_moon_pkg: "proof_enabled = true\n",
    },
  ]
  assert_eq(check_proof_mirror_auto_registration(clean_files, prod_map).length(), 0)

  // 2. Negative control: semantic 1-token edit (literal `1L` -> `2L`, operator `<` -> `<=`, ident `epoch` -> `other`) => HIGH WD-DRIFT-001
  let drifted_prod_lit =
    #|pub fn clamp_epoch(epoch : Int64) -> Int64 {
    #|  if epoch < 0L { 0L } else { epoch + 2L }
    #|}
    #|
  let prod_drift : Map[String, String] = Map([])
  prod_drift["libs/demo/epoch.mbt"] = drifted_prod_lit
  let f_drift = check_proof_mirror_auto_registration([clean_files[0]], prod_drift)
  assert_eq(f_drift.length(), 1)
  assert_eq(f_drift[0].id, "WD-DRIFT-001")
  assert_eq(f_drift[0].severity, Severity::High)
  assert_true(f_drift[0].evidence.contains("libs/demo/epoch.mbt::clamp_epoch"))
  assert_true(f_drift[0].evidence.contains("proofs/demo/epoch_mirror.mbt::clamp_epoch"))

  // 3. Negative control: missing proof-scope declaration in proofs/* and libs/*/kernels => HIGH WD-DRIFT-001
  let untagged : Array[ProofScopeFile] = [
    {
      path: "proofs/crypto/untagged.mbt",
      content: "pub fn f(x : Int) -> Int { x }\n",
      pkg_moon_pkg: "proof_enabled = true\n",
    },
    {
      path: "libs/demo/kernels/untagged.mbt",
      content: "pub fn g(x : Int) -> Int { x }\n",
      pkg_moon_pkg: "",
    },
  ]
  let f_untag = check_proof_mirror_auto_registration(untagged, prod_map)
  assert_eq(f_untag.length(), 2)
  assert_eq(f_untag[0].id, "WD-DRIFT-001")
  assert_eq(f_untag[1].id, "WD-DRIFT-001")

  // 4. Negative control: parse failure (unterminated string / unbalanced brace) => HIGH WD-DRIFT-001
  let broken_prod : Map[String, String] = Map([])
  broken_prod["libs/demo/epoch.mbt"] = "pub fn clamp_epoch(epoch : Int64) -> Int64 { let s = \"unterminated\n }\n"
  let f_parse = check_proof_mirror_auto_registration([clean_files[0]], broken_prod)
  assert_eq(f_parse.length(), 1)
  assert_eq(f_parse[0].id, "WD-DRIFT-001")
  assert_true(f_parse[0].title.contains("parse-error"))

  // 5. Negative control: ambiguous duplicate symbol => HIGH WD-DRIFT-001
  let dup_src =
    #|pub fn clamp_epoch(epoch : Int64) -> Int64 { if epoch < 0L { 0L } else { epoch + 1L } }
    #|pub fn clamp_epoch(epoch : Int64) -> Int64 { if epoch < 0L { 0L } else { epoch + 1L } }
    #|
  let dup_prod : Map[String, String] = Map([])
  dup_prod["libs/demo/epoch.mbt"] = dup_src
  let f_ambig = check_proof_mirror_auto_registration([clean_files[0]], dup_prod)
  assert_eq(f_ambig.length(), 1)
  assert_eq(f_ambig[0].id, "WD-DRIFT-001")
  assert_true(f_ambig[0].title.contains("ambiguous-symbol"))

  // 6. Negative control: unresolved mirror target => HIGH WD-DRIFT-001
  let f_unres = check_proof_mirror_auto_registration([clean_files[0]], Map([]))
  assert_eq(f_unres.length(), 1)
  assert_eq(f_unres[0].id, "WD-DRIFT-001")
  assert_true(f_unres[0].evidence.contains("clamp_epoch"))

  // 7. R1-21: Discovered file-level `MIRROR_SOURCE_SHA256` pin passes on match,
  //    and raises HIGH WD-DRIFT-001 on production drift, missing target, or invalid digest
  let file_prod_src = "pub fn pure_add(a : Int, b : Int) -> Int { a + b }\n"
  let file_prod_sha = sha256_utf8_hex(file_prod_src)
  let file_mirror_pf : ProofScopeFile = {
    path: "proofs/demo/new_file_mirror.mbt",
    content: "/// MIRROR_SOURCE_SHA256 libs/demo/new_prod.mbt " +
    file_prod_sha +
    "\npub fn pure_add(a : Int, b : Int) -> Int { a + b }\n",
    pkg_moon_pkg: "proof_enabled = true\n",
  }
  let fm_ok_map : Map[String, String] = Map([])
  fm_ok_map["libs/demo/new_prod.mbt"] = file_prod_src
  assert_eq(
    check_proof_mirror_auto_registration([file_mirror_pf], fm_ok_map).length(),
    0,
  )

  // Production drift on newly discovered file-level mirror => HIGH WD-DRIFT-001
  let fm_drift_map : Map[String, String] = Map([])
  fm_drift_map["libs/demo/new_prod.mbt"] = "pub fn pure_add(a : Int, b : Int) -> Int { a - b }\n"
  let f_fm_drift = check_proof_mirror_auto_registration(
    [file_mirror_pf],
    fm_drift_map,
  )
  assert_eq(f_fm_drift.length(), 1)
  assert_eq(f_fm_drift[0].id, "WD-DRIFT-001")
  assert_eq(f_fm_drift[0].severity, Severity::High)
  assert_true(f_fm_drift[0].evidence.contains("libs/demo/new_prod.mbt"))

  // Missing/unresolved production target for discovered file-level mirror => HIGH WD-DRIFT-001
  let f_fm_missing = check_proof_mirror_auto_registration(
    [file_mirror_pf],
    Map([]),
  )
  assert_eq(f_fm_missing.length(), 1)
  assert_eq(f_fm_missing[0].id, "WD-DRIFT-001")
  assert_true(f_fm_missing[0].title.contains("Unresolved production file"))

  // Invalid non-64-hex pin in discovered MIRROR_SOURCE_SHA256 => HIGH WD-DRIFT-001
  let bad_pin_pf : ProofScopeFile = {
    path: "proofs/demo/bad_pin.mbt",
    content: "/// MIRROR_SOURCE_SHA256 libs/demo/new_prod.mbt not-a-sha256\n",
    pkg_moon_pkg: "proof_enabled = true\n",
  }
  let f_fm_badpin = check_proof_mirror_auto_registration([bad_pin_pf], fm_ok_map)
  assert_eq(f_fm_badpin.length(), 1)
  assert_eq(f_fm_badpin[0].id, "WD-DRIFT-001")

  // 8. R1-21: Two failed digests NEVER compare equal (even when both sides fail identically)
  let fail_a = normalize_mbt_fn_body_digest("pub fn other() -> Int { 1 }", "missing_fn", false)
  let fail_b = normalize_mbt_fn_body_digest("pub fn other() -> Int { 1 }", "missing_fn", false)
  assert_true(!fail_a.ok)
  assert_true(!fail_b.ok)
  assert_true(!body_digests_equal(fail_a, fail_b))
  let both_missing_pf : ProofScopeFile = {
    path: "proofs/demo/both_broken.mbt",
    content: "/// @mirror-of libs/demo/broken.mbt::nonexistent_sym\npub fn other() -> Int { 1 }\n",
    pkg_moon_pkg: "proof_enabled = true\n",
  }
  let both_broken_map : Map[String, String] = Map([])
  both_broken_map["libs/demo/broken.mbt"] = "pub fn other() -> Int { 1 }\n"
  let f_both_fail = check_proof_mirror_auto_registration(
    [both_missing_pf],
    both_broken_map,
  )
  assert_eq(f_both_fail.length(), 2)
  assert_eq(f_both_fail[0].id, "WD-DRIFT-001")
  assert_eq(f_both_fail[1].id, "WD-DRIFT-001")

  // 9. Alpha-renaming cannot capture a shadowed body local or `.field` access
  let alpha_a =
    #|pub fn f(x : Int) -> Int {
    #|  let y = 1
    #|  x + y
    #|}
  let alpha_b_shadow =
    #|pub fn f(y : Int) -> Int {
    #|  let y = 1
    #|  y + y
    #|}
  let da = normalize_mbt_fn_body_digest(alpha_a, "f", true)
  let db = normalize_mbt_fn_body_digest(alpha_b_shadow, "f", true)
  assert_true(da.ok)
  assert_true(db.ok)
  assert_true(da.sha256 != db.sha256)

  // Genuine parameter rename without local capture still matches cleanly
  let alpha_a2 =
    #|pub fn f(x : Int) -> Int {
    #|  let local_v = x + 1
    #|  local_v
    #|}
  let alpha_b2 =
    #|pub fn f(renamed_param : Int) -> Int {
    #|  let local_v = renamed_param + 1
    #|  local_v
    #|}
  let da2 = normalize_mbt_fn_body_digest(alpha_a2, "f", true)
  let db2 = normalize_mbt_fn_body_digest(alpha_b2, "f", true)
  assert_true(body_digests_equal(da2, db2))

  // 1-token operator mutation control (`<` -> `<=`)
  let op_mut = replace_ascii_substr(prod_v1, "epoch < 0L", "epoch <= 0L")
  let dop = normalize_mbt_fn_body_digest(op_mut, "clamp_epoch", false)
  assert_true(dop.ok)
  assert_true(!body_digests_equal(d1, dop))

  // 10. R2B-N2: Statement-end `let` shadowing and loop-body `for` binding (all 4 shapes)
  // Shape 1: `let p =\n  p + 1\n  p` — RHS `p` on next line after `=` is still param `$P0`;
  // following statement `p` IS shadowed and stays `p`.
  let r2bn2_s1_a =
    #|pub fn f(p : Int) -> Int {
    #|  let p =
    #|    p + 1
    #|  p
    #|}
  let r2bn2_s1_b =
    #|pub fn f(q : Int) -> Int {
    #|  let p =
    #|    q + 1
    #|  p
    #|}
  let r2bn2_s1_global_drift =
    #|pub fn f(q : Int) -> Int {
    #|  let p =
    #|    p + 1
    #|  p
    #|}
  let ds1_a = normalize_mbt_fn_body_digest(r2bn2_s1_a, "f", true)
  let ds1_b = normalize_mbt_fn_body_digest(r2bn2_s1_b, "f", true)
  let ds1_drift = normalize_mbt_fn_body_digest(r2bn2_s1_global_drift, "f", true)
  assert_true(body_digests_equal(ds1_a, ds1_b))
  assert_true(!body_digests_equal(ds1_a, ds1_drift))
  assert_true(ds1_a.canonical_tokens.contains("ID:3:$P0\nOP:1:+\nLIT:1:1\nID:1:p\n"))

  // Shape 2: `let p = if c { 1 }\n  else { p }\n  p` — `else` continues initializer,
  // so `p` inside `else` is still param `$P0`, and `p` on the following line is shadowed.
  let r2bn2_s2_a =
    #|pub fn f(p : Int, c : Bool) -> Int {
    #|  let p = if c { 1 }
    #|  else { p }
    #|  p
    #|}
  let r2bn2_s2_b =
    #|pub fn f(q : Int, flag : Bool) -> Int {
    #|  let p = if flag { 1 }
    #|  else { q }
    #|  p
    #|}
  let r2bn2_s2_drift =
    #|pub fn f(q : Int, flag : Bool) -> Int {
    #|  let p = if flag { 1 }
    #|  else { p }
    #|  p
    #|}
  let ds2_a = normalize_mbt_fn_body_digest(r2bn2_s2_a, "f", true)
  let ds2_b = normalize_mbt_fn_body_digest(r2bn2_s2_b, "f", true)
  let ds2_drift = normalize_mbt_fn_body_digest(r2bn2_s2_drift, "f", true)
  assert_true(body_digests_equal(ds2_a, ds2_b))
  assert_true(!body_digests_equal(ds2_a, ds2_drift))

  // Shape 3: closure in `for` header — `for` binder attaches strictly to loop-body `{`,
  // NEVER to a closure `{ ... }` inside the header (`xs.map(fn(k) { ... })` or bare `fn(k) { ... }`).
  let r2bn2_s3_a =
    #|pub fn f(p : Int, xs : Array[Int]) -> Int {
    #|  let mut acc = 0
    #|  for p in xs.map(fn(k) { k + p }) {
    #|    acc = acc + p
    #|  }
    #|  acc + p
    #|}
  let r2bn2_s3_b =
    #|pub fn f(q : Int, ys : Array[Int]) -> Int {
    #|  let mut acc = 0
    #|  for p in ys.map(fn(k) { k + q }) {
    #|    acc = acc + p
    #|  }
    #|  acc + q
    #|}
  let r2bn2_s3_drift =
    #|pub fn f(q : Int, ys : Array[Int]) -> Int {
    #|  let mut acc = 0
    #|  for p in ys.map(fn(k) { k + p }) {
    #|    acc = acc + p
    #|  }
    #|  acc + q
    #|}
  let ds3_a = normalize_mbt_fn_body_digest(r2bn2_s3_a, "f", true)
  let ds3_b = normalize_mbt_fn_body_digest(r2bn2_s3_b, "f", true)
  let ds3_drift = normalize_mbt_fn_body_digest(r2bn2_s3_drift, "f", true)
  assert_true(body_digests_equal(ds3_a, ds3_b))
  assert_true(!body_digests_equal(ds3_a, ds3_drift))

  // Also test C-style `for` with a bare closure expression in clause 1 before `;`
  let r2bn2_s3c_a =
    #|pub fn f(p : Int, n : Int) -> Int {
    #|  let mut acc = 0
    #|  for p = 0, g = fn(k) { k + p }; p < n; p = p + 1 {
    #|    acc = acc + g(p)
    #|  }
    #|  acc + p
    #|}
  let r2bn2_s3c_b =
    #|pub fn f(q : Int, m : Int) -> Int {
    #|  let mut acc = 0
    #|  for p = 0, g = fn(k) { k + q }; p < m; p = p + 1 {
    #|    acc = acc + g(p)
    #|  }
    #|  acc + q
    #|}
  assert_true(
    body_digests_equal(
      normalize_mbt_fn_body_digest(r2bn2_s3c_a, "f", true),
      normalize_mbt_fn_body_digest(r2bn2_s3c_b, "f", true),
    ),
  )

  // Opus R3-B1 regression 1: `for x in xs { g(x) }; { h(x) }` — `;` after `for ... in` body
  // ends the body, so `x` is shadowed ONLY inside `{ g(x) }`, NEVER in `{ h(x) }`!
  let r2bn2_semi_a =
    #|pub fn f(x : Int, xs : Array[Int]) -> Int {
    #|  for x in xs { g(x) }; { h(x) }
    #|}
  let r2bn2_semi_b =
    #|pub fn f(y : Int, ys : Array[Int]) -> Int {
    #|  for x in ys { g(x) }; { h(y) }
    #|}
  let r2bn2_semi_drift =
    #|pub fn f(y : Int, ys : Array[Int]) -> Int {
    #|  for x in ys { g(y) }; { h(y) }
    #|}
  let d_semi_a = normalize_mbt_fn_body_digest(r2bn2_semi_a, "f", true)
  let d_semi_b = normalize_mbt_fn_body_digest(r2bn2_semi_b, "f", true)
  let d_semi_drift = normalize_mbt_fn_body_digest(r2bn2_semi_drift, "f", true)
  assert_true(body_digests_equal(d_semi_a, d_semi_b))
  assert_true(!body_digests_equal(d_semi_a, d_semi_drift))

  // Opus R3-B1 regression 2: `for x in xs { g(x) }\n{ h(x) }` — newline `{` is a separate
  // following block, NEVER part of the `for` header!
  let r2bn2_nlblk_a =
    #|pub fn f(x : Int, xs : Array[Int]) -> Int {
    #|  for x in xs { g(x) }
    #|  { h(x) }
    #|}
  let r2bn2_nlblk_b =
    #|pub fn f(y : Int, ys : Array[Int]) -> Int {
    #|  for x in ys { g(x) }
    #|  { h(y) }
    #|}
  let r2bn2_nlblk_drift =
    #|pub fn f(y : Int, ys : Array[Int]) -> Int {
    #|  for x in ys { g(y) }
    #|  { h(y) }
    #|}
  let d_nlblk_a = normalize_mbt_fn_body_digest(r2bn2_nlblk_a, "f", true)
  let d_nlblk_b = normalize_mbt_fn_body_digest(r2bn2_nlblk_b, "f", true)
  let d_nlblk_drift = normalize_mbt_fn_body_digest(r2bn2_nlblk_drift, "f", true)
  assert_true(body_digests_equal(d_nlblk_a, d_nlblk_b))
  assert_true(!body_digests_equal(d_nlblk_a, d_nlblk_drift))

  // Opus R3-B1 regression 3: `for x in xs { g(x) }\n(a).f()` — newline `(` is a new
  // statement, so `x` inside `{ g(x) }` stays shadowed while `(x).m()` after newline uses param!
  let r2bn2_nlp_a =
    #|pub fn f(x : Int, xs : Array[Int]) -> Int {
    #|  for x in xs { g(x) }
    #|  (x).m()
    #|}
  let r2bn2_nlp_b =
    #|pub fn f(y : Int, ys : Array[Int]) -> Int {
    #|  for x in ys { g(x) }
    #|  (y).m()
    #|}
  let r2bn2_nlp_drift =
    #|pub fn f(y : Int, ys : Array[Int]) -> Int {
    #|  for x in ys { g(y) }
    #|  (y).m()
    #|}
  let d_nlp_a = normalize_mbt_fn_body_digest(r2bn2_nlp_a, "f", true)
  let d_nlp_b = normalize_mbt_fn_body_digest(r2bn2_nlp_b, "f", true)
  let d_nlp_drift = normalize_mbt_fn_body_digest(r2bn2_nlp_drift, "f", true)
  assert_true(body_digests_equal(d_nlp_a, d_nlp_b))
  assert_true(!body_digests_equal(d_nlp_a, d_nlp_drift))

  // Opus R3-B1 regression 4: C-style `for i = { 0 }; i < n; i = i + 1 { ... }` —
  // block `{ 0 }` in clause 1 before 1st `;` is part of the header, NOT the loop body!
  let r2bn2_cblk_a =
    #|pub fn f(i : Int, n : Int) -> Int {
    #|  let mut acc = 0
    #|  for i = { i }; i < n; i = i + 1 {
    #|    acc = acc + i
    #|  }
    #|  acc + i
    #|}
  let r2bn2_cblk_b =
    #|pub fn f(k : Int, m : Int) -> Int {
    #|  let mut acc = 0
    #|  for i = { k }; i < m; i = i + 1 {
    #|    acc = acc + i
    #|  }
    #|  acc + k
    #|}
  let r2bn2_cblk_drift =
    #|pub fn f(k : Int, m : Int) -> Int {
    #|  let mut acc = 0
    #|  for i = { i }; i < m; i = i + 1 {
    #|    acc = acc + i
    #|  }
    #|  acc + k
    #|}
  let d_cblk_a = normalize_mbt_fn_body_digest(r2bn2_cblk_a, "f", true)
  let d_cblk_b = normalize_mbt_fn_body_digest(r2bn2_cblk_b, "f", true)
  let d_cblk_drift = normalize_mbt_fn_body_digest(r2bn2_cblk_drift, "f", true)
  assert_true(body_digests_equal(d_cblk_a, d_cblk_b))
  assert_true(!body_digests_equal(d_cblk_a, d_cblk_drift))

  // Shape 4: multi-line shadow across binary op, pipe `|>`, method chain `.`, and nested block
  let r2bn2_s4_a =
    #|pub fn f(p : Int) -> Int {
    #|  let p = p +
    #|    p
    #|    |> inc
    #|    .mix(p)
    #|  let y = {
    #|    let z = p
    #|    z
    #|  }
    #|  p + y
    #|}
  let r2bn2_s4_b =
    #|pub fn f(q : Int) -> Int {
    #|  let p = q +
    #|    q
    #|    |> inc
    #|    .mix(q)
    #|  let y = {
    #|    let z = p
    #|    z
    #|  }
    #|  p + y
    #|}
  let r2bn2_s4_drift =
    #|pub fn f(q : Int) -> Int {
    #|  let p = q +
    #|    q
    #|    |> inc
    #|    .mix(q)
    #|  let y = {
    #|    let z = q
    #|    z
    #|  }
    #|  p + y
    #|}
  let ds4_a = normalize_mbt_fn_body_digest(r2bn2_s4_a, "f", true)
  let ds4_b = normalize_mbt_fn_body_digest(r2bn2_s4_b, "f", true)
  let ds4_drift = normalize_mbt_fn_body_digest(r2bn2_s4_drift, "f", true)
  assert_true(body_digests_equal(ds4_a, ds4_b))
  assert_true(!body_digests_equal(ds4_a, ds4_drift))
}

///|
test "V032-H-040 WD-CAG-006 covers sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl including seeded omission negative control" {
  // 1. Seeded omission of sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl => HIGH WD-CAG-006
  let omitted_accel =
    #|static int mbcrypto_is_supported_curve_order_be32(const uint8_t order_be32[32]) {
    #|    return mbcrypto_ct_equal32(order_be32, CURVE_ORDER_SECP256K1.order_be32) |
    #|           mbcrypto_ct_equal32(order_be32, CURVE_ORDER_P256.order_be32);
    #|}
    #|static mbcrypto_status_t mbcrypto_rfc6979_sha256_derive_k_domain_impl(
    #|    const uint8_t order_be32[32], uint32_t retry_idx)
    #|{
    #|    if (!mbcrypto_is_supported_curve_order_be32(order_be32)) { return err; }
    #|    uint32_t fixed_steps = retry_idx + 1U + MBCRYPTO_RFC6979_FIXED_EXTRA_ROUNDS;
    #|    for (uint32_t step = 0U; step < fixed_steps; ++step) {
    #|        mbcrypto_rfc6979_select_candidate_ct(k_out, V, order, retry_idx, &accepted, &found_mask);
    #|    }
    #|    return ok;
    #|}
    #|
  let f_omit = check_rfc6979_ct_hygiene(
    "libs/crypto_ffi/csrc/mbcrypto.c",
    omitted_accel,
  )
  assert_eq(f_omit.length(), 1)
  assert_eq(f_omit[0].id, "WD-CAG-006")
  assert_true(
    f_omit[0].evidence.contains("missing sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl"),
  )

  // 2. Seeded secret-dependent branch and bypassed retry bound inside accelerator => HIGH WD-CAG-006
  let leaky_accel_suffix =
    #|static const mbcrypto_curve_order_t *mbcrypto_curve_order_for_id(uint32_t curve_id) {
    #|    if (curve_id == 1U) { return &CURVE_ORDER_SECP256K1; }
    #|    if (curve_id == 2U) { return &CURVE_ORDER_P256; }
    #|    return NULL;
    #|}
    #|static mbcrypto_status_t sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl(
    #|    uint32_t curve_id, uint32_t retry_idx)
    #|{
    #|    const mbcrypto_curve_order_t *curve = mbcrypto_curve_order_for_id(curve_id);
    #|    if (curve == NULL) { return err; }
    #|    uint32_t fixed_steps = retry_idx + 1U + MBCRYPTO_RFC6979_FIXED_EXTRA_ROUNDS;
    #|    for (uint32_t step = 0U; step < fixed_steps; ++step) {
    #|        if (valid == 1ULL) { break; }
    #|        mbcrypto_rfc6979_select_candidate_ct(k_be, V, curve->n, retry_idx, &accepted, &found_mask);
    #|    }
    #|    return ok;
    #|}
    #|
  let leaky_accel = omitted_accel + leaky_accel_suffix
  let f_leaky = check_rfc6979_ct_hygiene(
    "libs/crypto_ffi/csrc/mbcrypto.c",
    leaky_accel,
  )
  assert_eq(f_leaky.length(), 1)
  assert_eq(f_leaky[0].id, "WD-CAG-006")
  assert_true(f_leaky[0].evidence.contains("if (valid"))
  assert_true(f_leaky[0].evidence.contains("MBCRYPTO_RFC6979_MAX_RETRY_IDX"))
}

///|
test "V032-H-040 manifest-driven negative invariants catch omitted pkg, secret escape, error discard, stack escape, retry bypass, and unsafe pub type" {
  let schema = "{\"$schema\":\"https://json-schema.org/draft/2020-12/schema\"}"
  let mock_manifest =
    #|{
    #|  "schema_version": "selune.primitive-manifest.v1",
    #|  "manifest_id": "mock-ed25519",
    #|  "version": "0.3.2",
    #|  "primitive_family": "edwards",
    #|  "evidence_ceiling": "L2",
    #|  "owned_packages": ["libs/crypto_mock"],
    #|  "secret_api_rules": {
    #|    "mbti_paths": ["libs/crypto_mock/pkg.generated.mbti"],
    #|    "secret_handle_prefixes": ["VaultHandle"],
    #|    "forbidden_return_types": ["Bytes", "String"],
    #|    "redacted_scalar_files": ["libs/crypto_mock/scalar.mbt"],
    #|    "redacted_scalar_types": ["MockSecretScalar"],
    #|    "immutable_precomp_files": ["libs/crypto_mock/table.mbt"],
    #|    "immutable_precomp_structs": ["MockPrecomp"],
    #|    "immutable_precomp_element_types": ["TableOp"]
    #|  },
    #|  "error_propagation_rules": {
    #|    "mbt_no_discard": [
    #|      {"path_pattern": "libs/crypto_mock/arena.mbt", "call_needle": "ffi_secret_wipe", "label": "wipe status"}
    #|    ],
    #|    "c_no_discard": [
    #|      {"path": "libs/crypto_mock/fs.c", "fn_name": "ftruncate"}
    #|    ],
    #|    "makefile_checked_loops": []
    #|  },
    #|  "workspace_residency_rules": {
    #|    "header_path": "libs/crypto_mock/mock.h",
    #|    "slot_bytes_macro": "MOCK_SLOT_BYTES",
    #|    "min_slot_bytes": 768,
    #|    "source_path": "libs/crypto_mock/mock.c",
    #|    "guarded_c_fns": [
    #|      {"fn_name": "mock_sign_ct", "required": true, "required_ws_calls": ["mock_hmac_ws"], "forbidden_calls": ["sha256_update"]}
    #|    ],
    #|    "forbidden_stack_structs": ["sha256_ctx_t"],
    #|    "allowed_public_arrays": ["uint64_t order"]
    #|  },
    #|  "ct_hygiene_rules": [],
    #|  "retry_rules": [
    #|    {"language": "c11", "path": "libs/crypto_mock/mock.c", "fn_name": "mock_sign_ct", "bound_tokens": ["MOCK_MAX_RETRY"]}
    #|  ],
    #|  "bounds_safe_public_types": {
    #|    "scan_packages": ["libs/crypto_mock"],
    #|    "ban_pub_fixed_array": true,
    #|    "ban_unsafe_indexing": true,
    #|    "forbidden_pub_types": ["RawSecretBytes"]
    #|  }
    #|}
    #|
  let clean_repo : Map[String, String] = Map([])
  clean_repo["libs/crypto_mock/pkg.generated.mbti"] = "pub fn sign(VaultHandle) -> Int\n"
  clean_repo["libs/crypto_mock/scalar.mbt"] = "pub struct MockSecretScalar { v : UInt64 }\n"
  clean_repo["libs/crypto_mock/table.mbt"] = "pub struct MockPrecomp { priv ops : Array[TableOp] }\n"
  clean_repo["libs/crypto_mock/arena.mbt"] = "fn clean() -> Bool { ffi_secret_wipe(0) == 0 }\n"
  clean_repo["libs/crypto_mock/fs.c"] = "int f(int fd) { if (ftruncate(fd, 0) != 0) return -1; return 0; }\n"
  clean_repo["libs/crypto_mock/mock.h"] = "#define MOCK_SLOT_BYTES 768U\n"
  let clean_mock_c =
    #|static int mock_sign_ct(uint32_t retry_idx) {
    #|  if (retry_idx > MOCK_MAX_RETRY) { return -1; }
    #|  mock_hmac_ws();
    #|  return 0;
    #|}
    #|
  clean_repo["libs/crypto_mock/mock.c"] = clean_mock_c
  let manifests : Array[ManifestFileInput] = [
    { path: "docs/crypto-assurance/primitive-manifests/mock-ed25519.v1.json", content: mock_manifest },
  ]
  assert_eq(
    check_primitive_manifests_and_invariants(
      true,
      schema,
      manifests,
      ["libs/crypto_mock"],
      clean_repo,
    ).length(),
    0,
  )

  // Negative control 1: unregistered crypto package on disk => WD-MANIFEST-001
  let f_unreg = check_primitive_manifests_and_invariants(
    true,
    schema,
    manifests,
    ["libs/crypto_mock", "libs/crypto_unregistered"],
    clean_repo,
  )
  assert_eq(f_unreg.length(), 1)
  assert_eq(f_unreg[0].id, "WD-MANIFEST-001")
  assert_true(f_unreg[0].evidence.contains("libs/crypto_unregistered"))

  // Negative control 2: secret handle returning Bytes => WD-API-001
  let bad_api = clean_repo.copy()
  bad_api["libs/crypto_mock/pkg.generated.mbti"] = "pub fn dump(VaultHandle) -> Bytes\n"
  let f_api = check_primitive_manifests_and_invariants(
    true, schema, manifests, ["libs/crypto_mock"], bad_api,
  )
  assert_eq(f_api.length(), 1)
  assert_eq(f_api[0].id, "WD-API-001")

  // Negative control 3: discarded wipe status => WD-ERR-001
  let bad_err = clean_repo.copy()
  bad_err["libs/crypto_mock/arena.mbt"] = "fn clean() -> Unit { let _ = ffi_secret_wipe(0) }\n"
  let f_err = check_primitive_manifests_and_invariants(
    true, schema, manifests, ["libs/crypto_mock"], bad_err,
  )
  assert_eq(f_err.length(), 1)
  assert_eq(f_err[0].id, "WD-ERR-001")

  // Negative control 4: secret stack array in guarded C fn => WD-ARENA-001
  let bad_mock_c =
    #|static int mock_sign_ct(uint32_t retry_idx) {
    #|  uint8_t sk[32];
    #|  if (retry_idx > MOCK_MAX_RETRY) { return -1; }
    #|  mock_hmac_ws();
    #|  return 0;
    #|}
    #|
  let bad_arena = clean_repo.copy()
  bad_arena["libs/crypto_mock/mock.c"] = bad_mock_c
  let f_arena = check_primitive_manifests_and_invariants(
    true, schema, manifests, ["libs/crypto_mock"], bad_arena,
  )
  assert_eq(f_arena.length(), 1)
  assert_eq(f_arena[0].id, "WD-ARENA-001")

  // Negative control 5: retry rule bypassed => WD-CAG-006
  let bad_retry = clean_repo.copy()
  bad_retry["libs/crypto_mock/mock.c"] = "static int mock_sign_ct(uint32_t retry_idx) { mock_hmac_ws(); return 0; }\n"
  let f_retry = check_primitive_manifests_and_invariants(
    true, schema, manifests, ["libs/crypto_mock"], bad_retry,
  )
  assert_eq(f_retry.length(), 1)
  assert_eq(f_retry[0].id, "WD-CAG-006")

  // Negative control 6: unchecked public type => WD-API-001 / WD-CAG-004
  let bad_type = clean_repo.copy()
  bad_type["libs/crypto_mock/scalar.mbt"] = "pub fn leak(x : RawSecretBytes) -> Unit { let _ = x }\n"
  let f_type = check_primitive_manifests_and_invariants(
    true, schema, manifests, ["libs/crypto_mock"], bad_type,
  )
  assert_eq(f_type.length(), 1)
  assert_eq(f_type[0].id, "WD-API-001")
}

///|
test "V032-H-041 WD-QUINT-001 validates exact witness & control sets (incl. compaction & MTM1..MTM8), live hashes, and affected paths" {
  let h1 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let h2 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let h3 = "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
  let live_hashes : Map[String, String] = Map([])
  live_hashes["spec/CustodyWalAnchor.qnt"] = h1
  live_hashes["spec/VaultSplitFfiProtocol.qnt"] = h2
  live_hashes["models/quint/silverfire_multicore.qnt"] = h3

  let valid_rcpt =
    #|{
    #|  "schema_version": "selune.quint-controls.v1",
    #|  "evidence_ceiling": "L1",
    #|  "quint_version": "0.35.0",
    #|  "git_head": "0123456789abcdef0123456789abcdef01234567",
    #|  "git_tree_sha": "fedcba9876543210fedcba9876543210fedcba98",
    #|  "all_passed": true,
    #|  "changed_path_map": [
    #|    {"scope": "durable_custody", "paths": ["libs/crypto_custody/", "spec/CustodyWalAnchor.qnt"], "model_id": "CustodyWalAnchor"},
    #|    {"scope": "stateful_ffi", "paths": ["libs/crypto_ffi/", "ffi/c/", "spec/VaultSplitFfiProtocol.qnt"], "model_id": "VaultSplitFfiProtocol"},
    #|    {"scope": "worker_ownership", "paths": ["libs/silverfire_mt/", "models/quint/silverfire_multicore.qnt"], "model_id": "silverfire_multicore"}
    #|  ],
    #|  "models": [
    #|    {
    #|      "model_id": "CustodyWalAnchor",
    #|      "file": "spec/CustodyWalAnchor.qnt",
    #|      "sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    #|      "seed": "0x53454c01",
    #|      "max_samples": 2000,
    #|      "max_steps": 20,
    #|      "safe_status": "passed",
    #|      "witnesses": [
    #|        {"name": "WitCommitPair", "observed_traces": 400},
    #|        {"name": "WitTruncateOk", "observed_traces": 900},
    #|        {"name": "WitTruncateFailFenced", "observed_traces": 1500},
    #|        {"name": "WitAnchorWriteFailFenced", "observed_traces": 950},
    #|        {"name": "WitRollbackRejected", "observed_traces": 980},
    #|        {"name": "WitCleanReopenAfterCrash", "observed_traces": 710},
    #|        {"name": "WitWindowCrossedAndCompacted", "observed_traces": 120}
    #|      ],
    #|      "controls": [
    #|        {"module": "CustodyWalAnchorBuggyLag", "seed": "0x11", "refuted": true, "violation_matched": true, "steps": 1, "deterministic_tests_passed": 1},
    #|        {"module": "CustodyWalAnchorBuggyTruncate", "seed": "0x12", "refuted": true, "violation_matched": true, "steps": 2, "deterministic_tests_passed": 1}
    #|      ]
    #|    },
    #|    {
    #|      "model_id": "VaultSplitFfiProtocol",
    #|      "file": "spec/VaultSplitFfiProtocol.qnt",
    #|      "sha256": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
    #|      "seed": "0x53454c02",
    #|      "max_samples": 2000,
    #|      "max_steps": 20,
    #|      "safe_status": "passed",
    #|      "witnesses": [
    #|        {"name": "WitHonestRelease", "observed_traces": 1700},
    #|        {"name": "WitBlockedForgeDigest", "observed_traces": 1960},
    #|        {"name": "WitBlockedForgeR", "observed_traces": 1950},
    #|        {"name": "WitBlockedReplayK", "observed_traces": 1830},
    #|        {"name": "WitBlockedWrongD", "observed_traces": 1960},
    #|        {"name": "WitAllFourAttacksBlocked", "observed_traces": 1710}
    #|      ],
    #|      "controls": [
    #|        {"module": "VaultSplitFfiBuggyUnbound", "seed": "0x13", "refuted": true, "violation_matched": true, "steps": 4, "deterministic_tests_passed": 2}
    #|      ]
    #|    },
    #|    {
    #|      "model_id": "silverfire_multicore",
    #|      "file": "models/quint/silverfire_multicore.qnt",
    #|      "sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc",
    #|      "seed": "0x53454c03",
    #|      "max_samples": 2000,
    #|      "max_steps": 20,
    #|      "safe_status": "passed",
    #|      "witnesses": [
    #|        {"name": "witnessParallelCanonicalCommit", "observed_traces": 250},
    #|        {"name": "witnessTimeoutQuiescenceAndStaleDrop", "observed_traces": 1060},
    #|        {"name": "witnessWorkerCrashFailClosed", "observed_traces": 330},
    #|        {"name": "witnessWarmPoolMultiBatch", "observed_traces": 90},
    #|        {"name": "witnessLyingWorkerCaught", "observed_traces": 40},
    #|        {"name": "witnessReapRetryRecovered", "observed_traces": 420}
    #|      ],
    #|      "controls": [
    #|        {"module": "MTM1", "seed": "0x21", "refuted": true, "violation_matched": true, "steps": 2, "deterministic_tests_passed": 1},
    #|        {"module": "MTM2", "seed": "0x22", "refuted": true, "violation_matched": true, "steps": 3, "deterministic_tests_passed": 1},
    #|        {"module": "MTM3", "seed": "0x23", "refuted": true, "violation_matched": true, "steps": 5, "deterministic_tests_passed": 1},
    #|        {"module": "MTM4", "seed": "0x24", "refuted": true, "violation_matched": true, "steps": 4, "deterministic_tests_passed": 1},
    #|        {"module": "MTM5", "seed": "0x25", "scope": "le_5_transitions", "refuted": true, "violation_matched": true, "steps": 4, "deterministic_tests_passed": 2},
    #|        {"module": "MTM6", "seed": "0x26", "refuted": true, "violation_matched": true, "steps": 3, "deterministic_tests_passed": 1},
    #|        {"module": "MTM7", "seed": "0x27", "scope": "le_5_transitions", "refuted": true, "violation_matched": true, "steps": 2, "deterministic_tests_passed": 2},
    #|        {"module": "MTM8", "seed": "0x28", "refuted": true, "violation_matched": true, "steps": 5, "deterministic_tests_passed": 1}
    #|      ]
    #|    }
    #|  ]
    #|}
    #|
  let ok_paths = [
    "libs/crypto_custody/file_sink_native.mbt",
    "libs/crypto_ffi/csrc/mbcrypto.c",
    "libs/silverfire_mt/mt_native.mbt",
  ]
  assert_eq(
    check_quint_controls_receipt(true, valid_rcpt, live_hashes, ok_paths).length(),
    0,
  )

  // R1-22 negative control: MTM5 or MTM7 exceeding <= 5 transitions MUST FAIL HIGH!
  let mtm5_gt5 = replace_ascii_substr(
    valid_rcpt,
    "\"MTM5\", \"seed\": \"0x25\", \"scope\": \"le_5_transitions\", \"refuted\": true, \"violation_matched\": true, \"steps\": 4",
    "\"MTM5\", \"seed\": \"0x25\", \"scope\": \"le_5_transitions\", \"refuted\": true, \"violation_matched\": true, \"steps\": 6",
  )
  let f_mtm5_gt5 = check_quint_controls_receipt(true, mtm5_gt5, live_hashes, ok_paths)
  assert_eq(f_mtm5_gt5.length(), 1)
  assert_eq(f_mtm5_gt5[0].id, "WD-QUINT-001")
  assert_true(f_mtm5_gt5[0].evidence.contains("MTM5"))
  assert_true(f_mtm5_gt5[0].evidence.contains("limit <= 5"))

  let mtm7_gt5 = replace_ascii_substr(
    valid_rcpt,
    "\"MTM7\", \"seed\": \"0x27\", \"scope\": \"le_5_transitions\", \"refuted\": true, \"violation_matched\": true, \"steps\": 2",
    "\"MTM7\", \"seed\": \"0x27\", \"scope\": \"le_5_transitions\", \"refuted\": true, \"violation_matched\": true, \"steps\": 8",
  )
  let f_mtm7_gt5 = check_quint_controls_receipt(true, mtm7_gt5, live_hashes, ok_paths)
  assert_eq(f_mtm7_gt5.length(), 1)
  assert_eq(f_mtm7_gt5[0].id, "WD-QUINT-001")
  assert_true(f_mtm7_gt5[0].evidence.contains("MTM7"))

  // R1-22 negative control: missing live model hash lookup MUST fail closed
  let missing_hash_map : Map[String, String] = Map([])
  missing_hash_map["spec/CustodyWalAnchor.qnt"] = h1
  missing_hash_map["spec/VaultSplitFfiProtocol.qnt"] = h2
  let f_miss_hash = check_quint_controls_receipt(
    true, valid_rcpt, missing_hash_map, ok_paths,
  )
  assert_eq(f_miss_hash.length(), 1)
  assert_eq(f_miss_hash[0].id, "WD-QUINT-001")
  assert_true(f_miss_hash[0].evidence.contains("silverfire_multicore.qnt"))

  // R1-22 negative control: omitting MTM5 or MTM7 fails closed
  let omit_mtm5 = replace_ascii_substr(
    valid_rcpt,
    "{\"module\": \"MTM5\", \"seed\": \"0x25\", \"scope\": \"le_5_transitions\", \"refuted\": true, \"violation_matched\": true, \"steps\": 4, \"deterministic_tests_passed\": 2},",
    "",
  )
  let f_mtm5 = check_quint_controls_receipt(true, omit_mtm5, live_hashes, ok_paths)
  assert_eq(f_mtm5.length(), 1)
  assert_eq(f_mtm5[0].id, "WD-QUINT-001")
  assert_true(f_mtm5[0].evidence.contains("MTM5"))

  // B-07 negative control: omitting WitWindowCrossedAndCompacted witness fails closed
  let omit_compact_wit = replace_ascii_substr(
    valid_rcpt,
    ",\n        {\"name\": \"WitWindowCrossedAndCompacted\", \"observed_traces\": 120}",
    "",
  )
  let f_cwit = check_quint_controls_receipt(
    true, omit_compact_wit, live_hashes, ok_paths,
  )
  assert_eq(f_cwit.length(), 1)
  assert_eq(f_cwit[0].id, "WD-QUINT-001")
  assert_true(f_cwit[0].evidence.contains("WitWindowCrossedAndCompacted"))

  // Negative controls: unmapped path, empty affected_paths, steps > 5, unreached witness, missing seed, violation_matched false
  let f_unmapped = check_quint_controls_receipt(
    true, valid_rcpt, live_hashes, ["libs/crypto_new_ffi/x.c"],
  )
  assert_eq(f_unmapped.length(), 1)
  assert_eq(f_unmapped[0].id, "WD-QUINT-001")

  let f_empty_paths = check_quint_controls_receipt(true, valid_rcpt, live_hashes, [])
  assert_eq(f_empty_paths.length(), 1)
  assert_eq(f_empty_paths[0].id, "WD-QUINT-001")

  let bad_steps = replace_ascii_substr(
    valid_rcpt,
    "\"VaultSplitFfiBuggyUnbound\", \"seed\": \"0x13\", \"refuted\": true, \"violation_matched\": true, \"steps\": 4",
    "\"VaultSplitFfiBuggyUnbound\", \"seed\": \"0x13\", \"refuted\": true, \"violation_matched\": true, \"steps\": 6",
  )
  let f_steps = check_quint_controls_receipt(true, bad_steps, live_hashes, ok_paths)
  assert_eq(f_steps.length(), 1)
  assert_eq(f_steps[0].id, "WD-QUINT-001")
  assert_true(f_steps[0].evidence.contains("steps=6"))

  let bad_viol = replace_ascii_substr(
    valid_rcpt,
    "\"VaultSplitFfiBuggyUnbound\", \"seed\": \"0x13\", \"refuted\": true, \"violation_matched\": true",
    "\"VaultSplitFfiBuggyUnbound\", \"seed\": \"0x13\", \"refuted\": true, \"violation_matched\": false",
  )
  let f_viol = check_quint_controls_receipt(true, bad_viol, live_hashes, ok_paths)
  assert_eq(f_viol.length(), 1)
  assert_eq(f_viol[0].id, "WD-QUINT-001")

  let bad_wit = replace_ascii_substr(valid_rcpt, "\"observed_traces\": 400", "\"observed_traces\": 0")
  let f_wit = check_quint_controls_receipt(true, bad_wit, live_hashes, ok_paths)
  assert_eq(f_wit.length(), 1)
  assert_eq(f_wit[0].id, "WD-QUINT-001")

  let bad_seed = replace_ascii_substr(valid_rcpt, "\"seed\": \"0x53454c01\"", "\"seed\": \"\"")
  let f_seed = check_quint_controls_receipt(true, bad_seed, live_hashes, ok_paths)
  assert_eq(f_seed.length(), 1)
  assert_eq(f_seed[0].id, "WD-QUINT-001")

  // R1-22 bound verification: frozen base_sha, exact head/tree, runner_sha256,
  // clean include_dirty=false, deterministic_file_sha256, and checked_affected_paths!
  let base_sha = "1111111111111111111111111111111111111111"
  let head_sha = "0123456789abcdef0123456789abcdef01234567"
  let tree_sha = "fedcba9876543210fedcba9876543210fedcba98"
  let runner_sha = "dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd"
  let bound_rcpt =
    #|{
    #|  "schema_version": "selune.quint-controls.v1",
    #|  "evidence_ceiling": "L1",
    #|  "quint_version": "0.35.0",
    #|  "base_ref": "v0.3.1",
    #|  "base_sha": "1111111111111111111111111111111111111111",
    #|  "head_ref": "HEAD",
    #|  "git_head": "0123456789abcdef0123456789abcdef01234567",
    #|  "git_tree_sha": "fedcba9876543210fedcba9876543210fedcba98",
    #|  "include_dirty": false,
    #|  "runner_path": "spec/run_quint_controls.sh",
    #|  "runner_sha256": "dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd",
    #|  "all_passed": true,
    #|  "checked_affected_paths": [
    #|    {"path": "libs/crypto_custody/file_sink_native.mbt", "model_id": "CustodyWalAnchor"},
    #|    {"path": "libs/crypto_ffi/csrc/mbcrypto.c", "model_id": "VaultSplitFfiProtocol"},
    #|    {"path": "libs/silverfire_mt/mt_native.mbt", "model_id": "silverfire_multicore"}
    #|  ],
    #|  "changed_path_map": [
    #|    {"scope": "durable_custody", "paths": ["libs/crypto_custody/", "spec/CustodyWalAnchor.qnt"], "model_id": "CustodyWalAnchor"},
    #|    {"scope": "stateful_ffi", "paths": ["libs/crypto_ffi/", "ffi/c/", "spec/VaultSplitFfiProtocol.qnt"], "model_id": "VaultSplitFfiProtocol"},
    #|    {"scope": "worker_ownership", "paths": ["libs/silverfire_mt/", "models/quint/silverfire_multicore.qnt"], "model_id": "silverfire_multicore"}
    #|  ],
    #|  "models": [
    #|    {
    #|      "model_id": "CustodyWalAnchor",
    #|      "file": "spec/CustodyWalAnchor.qnt",
    #|      "sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    #|      "seed": "0x53454c01",
    #|      "max_samples": 2000,
    #|      "max_steps": 20,
    #|      "safe_status": "passed",
    #|      "witnesses": [
    #|        {"name": "WitCommitPair", "observed_traces": 400},
    #|        {"name": "WitTruncateOk", "observed_traces": 900},
    #|        {"name": "WitTruncateFailFenced", "observed_traces": 1500},
    #|        {"name": "WitAnchorWriteFailFenced", "observed_traces": 950},
    #|        {"name": "WitRollbackRejected", "observed_traces": 980},
    #|        {"name": "WitCleanReopenAfterCrash", "observed_traces": 710},
    #|        {"name": "WitWindowCrossedAndCompacted", "observed_traces": 120}
    #|      ],
    #|      "controls": [
    #|        {"module": "CustodyWalAnchorBuggyLag", "seed": "0x11", "deterministic_file": "spec/CustodyWalAnchor.qnt", "deterministic_file_sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", "refuted": true, "violation_matched": true, "steps": 1, "deterministic_tests_passed": 1},
    #|        {"module": "CustodyWalAnchorBuggyTruncate", "seed": "0x12", "deterministic_file": "spec/CustodyWalAnchor.qnt", "deterministic_file_sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", "refuted": true, "violation_matched": true, "steps": 2, "deterministic_tests_passed": 1}
    #|      ]
    #|    },
    #|    {
    #|      "model_id": "VaultSplitFfiProtocol",
    #|      "file": "spec/VaultSplitFfiProtocol.qnt",
    #|      "sha256": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
    #|      "seed": "0x53454c02",
    #|      "max_samples": 2000,
    #|      "max_steps": 20,
    #|      "safe_status": "passed",
    #|      "witnesses": [
    #|        {"name": "WitHonestRelease", "observed_traces": 1700},
    #|        {"name": "WitBlockedForgeDigest", "observed_traces": 1960},
    #|        {"name": "WitBlockedForgeR", "observed_traces": 1950},
    #|        {"name": "WitBlockedReplayK", "observed_traces": 1830},
    #|        {"name": "WitBlockedWrongD", "observed_traces": 1960},
    #|        {"name": "WitAllFourAttacksBlocked", "observed_traces": 1710}
    #|      ],
    #|      "controls": [
    #|        {"module": "VaultSplitFfiBuggyUnbound", "seed": "0x13", "deterministic_file": "spec/VaultSplitFfiProtocol.qnt", "deterministic_file_sha256": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", "refuted": true, "violation_matched": true, "steps": 4, "deterministic_tests_passed": 2}
    #|      ]
    #|    },
    #|    {
    #|      "model_id": "silverfire_multicore",
    #|      "file": "models/quint/silverfire_multicore.qnt",
    #|      "sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc",
    #|      "seed": "0x53454c03",
    #|      "max_samples": 2000,
    #|      "max_steps": 20,
    #|      "safe_status": "passed",
    #|      "witnesses": [
    #|        {"name": "witnessParallelCanonicalCommit", "observed_traces": 250},
    #|        {"name": "witnessTimeoutQuiescenceAndStaleDrop", "observed_traces": 1060},
    #|        {"name": "witnessWorkerCrashFailClosed", "observed_traces": 330},
    #|        {"name": "witnessWarmPoolMultiBatch", "observed_traces": 90},
    #|        {"name": "witnessLyingWorkerCaught", "observed_traces": 40},
    #|        {"name": "witnessReapRetryRecovered", "observed_traces": 420}
    #|      ],
    #|      "controls": [
    #|        {"module": "MTM1", "seed": "0x21", "deterministic_file": "models/quint/silverfire_multicore.qnt", "deterministic_file_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc", "refuted": true, "violation_matched": true, "steps": 2, "deterministic_tests_passed": 1},
    #|        {"module": "MTM2", "seed": "0x22", "deterministic_file": "models/quint/silverfire_multicore.qnt", "deterministic_file_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc", "refuted": true, "violation_matched": true, "steps": 3, "deterministic_tests_passed": 1},
    #|        {"module": "MTM3", "seed": "0x23", "deterministic_file": "models/quint/silverfire_multicore.qnt", "deterministic_file_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc", "refuted": true, "violation_matched": true, "steps": 5, "deterministic_tests_passed": 1},
    #|        {"module": "MTM4", "seed": "0x24", "deterministic_file": "models/quint/silverfire_multicore.qnt", "deterministic_file_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc", "refuted": true, "violation_matched": true, "steps": 4, "deterministic_tests_passed": 1},
    #|        {"module": "MTM5", "seed": "0x25", "deterministic_file": "models/quint/silverfire_multicore.qnt", "deterministic_file_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc", "refuted": true, "violation_matched": true, "steps": 4, "deterministic_tests_passed": 2},
    #|        {"module": "MTM6", "seed": "0x26", "deterministic_file": "models/quint/silverfire_multicore.qnt", "deterministic_file_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc", "refuted": true, "violation_matched": true, "steps": 3, "deterministic_tests_passed": 1},
    #|        {"module": "MTM7", "seed": "0x27", "deterministic_file": "models/quint/silverfire_multicore.qnt", "deterministic_file_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc", "refuted": true, "violation_matched": true, "steps": 2, "deterministic_tests_passed": 2},
    #|        {"module": "MTM8", "seed": "0x28", "deterministic_file": "models/quint/silverfire_multicore.qnt", "deterministic_file_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc", "refuted": true, "violation_matched": true, "steps": 5, "deterministic_tests_passed": 1}
    #|      ]
    #|    }
    #|  ]
    #|}
    #|
  // Exact bound match passes with 0 findings
  assert_eq(
    check_quint_controls_receipt_bound(
      true,
      bound_rcpt,
      live_hashes,
      ok_paths,
      base_sha,
      head_sha,
      tree_sha,
      runner_sha,
      tree_sha,
      true,
      [],
      true,
      false,
    ).length(),
    0,
  )
  // Exact head/tree mismatch under require_exact_head=true => HIGH
  let other_head = "9999999999999999999999999999999999999999"
  let other_tree = "8888888888888888888888888888888888888888"
  let f_head_mismatch = check_quint_controls_receipt_bound(
    true, bound_rcpt, live_hashes, ok_paths, base_sha, other_head, other_tree,
    runner_sha, tree_sha, true, [], true, false,
  )
  assert_eq(f_head_mismatch.length(), 1)
  assert_true(f_head_mismatch[0].title.contains("git_head/git_tree_sha"))

  // Clean receipt-commit successor (ancestor + matching tree + 0 governed drift) passes when require_exact_head=false
  assert_eq(
    check_quint_controls_receipt_bound(
      true, bound_rcpt, live_hashes, ok_paths, base_sha, other_head, other_tree,
      runner_sha, tree_sha, true, [], false, false,
    ).length(),
    0,
  )
  // Stale governed source change since receipt.git_head => HIGH even when require_exact_head=false
  let f_gov_drift = check_quint_controls_receipt_bound(
    true, bound_rcpt, live_hashes, ok_paths, base_sha, other_head, other_tree,
    runner_sha, tree_sha, true, ["libs/crypto_custody/journal.mbt"], false, false,
  )
  assert_eq(f_gov_drift.length(), 1)
  assert_true(f_gov_drift[0].evidence.contains("journal.mbt"))

  // Forged head/tree pair (repo tree != receipt.git_tree_sha) => HIGH
  let f_forged_tree = check_quint_controls_receipt_bound(
    true, bound_rcpt, live_hashes, ok_paths, base_sha, other_head, other_tree,
    runner_sha, other_tree, true, [], false, false,
  )
  assert_eq(f_forged_tree.length(), 1)
  assert_true(f_forged_tree[0].title.contains("git object"))

  // Runner hash drift => HIGH
  let f_runner_drift = check_quint_controls_receipt_bound(
    true, bound_rcpt, live_hashes, ok_paths, base_sha, head_sha, tree_sha,
    "eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee",
    tree_sha, true, [], true, false,
  )
  assert_eq(f_runner_drift.length(), 1)
  assert_true(f_runner_drift[0].title.contains("runner_sha256"))

  // Base SHA mismatch => HIGH
  let f_base_mismatch = check_quint_controls_receipt_bound(
    true, bound_rcpt, live_hashes, ok_paths, other_head, head_sha, tree_sha,
    runner_sha, tree_sha, true, [], true, false,
  )
  assert_eq(f_base_mismatch.length(), 1)
  assert_true(f_base_mismatch[0].title.contains("base_sha"))

  // Dirty receipt rejected when allow_dirty=false => HIGH
  let dirty_rcpt = replace_ascii_substr(bound_rcpt, "\"include_dirty\": false", "\"include_dirty\": true")
  let f_dirty_rcpt = check_quint_controls_receipt_bound(
    true, dirty_rcpt, live_hashes, ok_paths, base_sha, head_sha, tree_sha,
    runner_sha, tree_sha, true, [], true, false,
  )
  assert_eq(f_dirty_rcpt.length(), 1)
  assert_true(f_dirty_rcpt[0].evidence.contains("include_dirty=true"))

  // Frozen range affected path omitted from checked_affected_paths => HIGH
  let f_unchecked_path = check_quint_controls_receipt_bound(
    true,
    bound_rcpt,
    live_hashes,
    ["libs/crypto_custody/file_sink_native.mbt", "libs/crypto_custody/journal.mbt"],
    base_sha,
    head_sha,
    tree_sha,
    runner_sha,
    tree_sha,
    true,
    [],
    true,
    false,
  )
  assert_eq(f_unchecked_path.length(), 1)
  assert_true(f_unchecked_path[0].evidence.contains("journal.mbt"))
}

///|
test "V032-H-043 & V032-H-044 WD-BENCH-001 enforces separated historical vs schema>=3 candidate provenance and metric lock" {
  let valid_v3 =
    #|{
    #|  "schema_version": 3,
    #|  "provenance": {
    #|    "tree_sha": "0123456789abcdef0123456789abcdef01234567",
    #|    "git_dirty": false,
    #|    "executable_inputs": {
    #|      "c_bench_sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    #|    },
    #|    "loaded_libraries": [
    #|      {"name": "libcrypto.so.3", "path": "/usr/lib/libcrypto.so.3", "sha256": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}
    #|    ],
    #|    "compiler_flags": {"cc": "clang 23", "cflags": "-std=c11 -O3", "ldflags": "-lcrypto"},
    #|    "hardware": {"arch": "arm64", "cpu_model": "Spark"},
    #|    "toolchain": {"moon": "0.1", "openssl": "3.6.5"},
    #|    "dispatch": {
    #|      "silverfire_native": {"observed": true, "posture": "arm64_hybrid"},
    #|      "optional_probes": [{"probe_id": "p256_asm", "status": "unavailable_predeclared_probe", "claim_excluded": true}]
    #|    },
    #|    "blinding_posture": {"silverfire_native": "unblinded_mlocked_comb_v032"}
    #|  }
    #|}
    #|
  assert_eq(
    check_benchmark_receipt_provenance("receipts/bench-v3.json", valid_v3).length(),
    0,
  )

  // R1-24 negative control: schema_version < 3 (even with provenance!) => HIGH WD-BENCH-001
  let schema2_v3 = replace_ascii_substr(valid_v3, "\"schema_version\": 3", "\"schema_version\": 2")
  let f_s2 = check_benchmark_receipt_provenance("receipts/bench-v2.json", schema2_v3)
  assert_eq(f_s2.length(), 1)
  assert_eq(f_s2[0].id, "WD-BENCH-001")
  assert_true(f_s2[0].evidence.contains("schema_version=2"))

  // H-043 negative control: dirty tree => HIGH WD-BENCH-001
  let dirty_v3 = replace_ascii_substr(valid_v3, "\"git_dirty\": false", "\"git_dirty\": true")
  let f_dirty = check_benchmark_receipt_provenance("receipts/bench-v3.json", dirty_v3)
  assert_eq(f_dirty.length(), 1)
  assert_eq(f_dirty[0].id, "WD-BENCH-001")

  // H-043 negative control: claimed active backend without observation => HIGH WD-BENCH-001
  let fake_dispatch = replace_ascii_substr(
    valid_v3,
    "\"silverfire_native\": {\"observed\": true, \"posture\": \"arm64_hybrid\"}",
    "\"openssl\": {\"observed\": false, \"claimed_backend\": \"ecp_nistz256\"}",
  )
  let f_disp = check_benchmark_receipt_provenance("receipts/bench-v3.json", fake_dispatch)
  assert_true(f_disp.length() >= 1)
  assert_eq(f_disp[0].id, "WD-BENCH-001")
  assert_true(f_disp[0].title.contains("without observation"))

  // H-044 + R1-24 separated historical_baseline_lock vs candidate_release_lock
  let r_body =
    #|{"schema_version": 2, "engines": {"silverfire_native": {"ops": {"secp256k1_verify": {"median_us": 16.1333}}}, "libsecp256k1": {"ops": {"secp256k1_verify": {"median_us": 17.6545}}}}}
  let r_sha = sha256_utf8_hex(r_body)
  let cand_sha = sha256_utf8_hex(valid_v3)
  let lock_open =
    "{\"schema_version\":\"selune.rc-metrics-lock.v2\",\"historical_baseline_lock\":{\"release\":\"v0.3.1\",\"admits_candidate_release\":false,\"receipts\":[{\"id\":\"x86\",\"role\":\"historical_baseline\",\"path\":\"r/bench.json\",\"sha256\":\"" +
    r_sha +
    "\"}]},\"candidate_release_lock\":{\"release\":\"v0.3.2\",\"required_min_schema_version\":3,\"candidate_admission_state\":\"open_pending_rc_cut\",\"candidate_receipts\":[]},\"paired_metrics\":[{\"metric_id\":\"k1\",\"receipt_path\":\"r/bench.json\",\"op\":\"secp256k1_verify\",\"sf_engine\":\"silverfire_native\",\"ref_engine\":\"libsecp256k1\",\"denominator\":\"libsecp256k1 v0.8.0\",\"sf_median_us\":\"16.13\",\"ref_median_us\":\"17.65\",\"lower_side\":\"silverfire\"}],\"consumers\":[{\"path\":\"README.md\",\"required_full_digests\":[\"r/bench.json\"],\"required_substrings\":[\"**16.13** / 17.65\",\"libsecp256k1 v0.8.0\"]}],\"superseded_digests\":[\"1cc984d46f84008576ae3754c3a494ec86e36fe9c003a5d257ea4206d96b8997\"]}"

  let r_hashes : Map[String, String] = Map([])
  r_hashes["r/bench.json"] = r_sha
  let r_contents : Map[String, String] = Map([])
  r_contents["r/bench.json"] = r_body
  let consumers : Map[String, String] = Map([])
  consumers["README.md"] = "Verify: **16.13** / 17.65 vs libsecp256k1 v0.8.0 (" + r_sha + ")"
  assert_eq(
    check_benchmark_metric_lock(true, lock_open, r_hashes, r_contents, consumers).length(),
    0,
  )

  // R1-24 positive control: admitted lock with valid schema 3 candidate receipt passes
  let lock_admitted_ok = replace_ascii_substr(
    lock_open,
    "\"candidate_admission_state\":\"open_pending_rc_cut\",\"candidate_receipts\":[]",
    "\"candidate_admission_state\":\"admitted\",\"candidate_receipts\":[{\"id\":\"cand_arm64\",\"path\":\"receipts/cand-v032.json\",\"sha256\":\"" +
    cand_sha +
    "\"}]",
  )
  let cand_hashes = r_hashes.copy()
  cand_hashes["receipts/cand-v032.json"] = cand_sha
  let cand_contents = r_contents.copy()
  cand_contents["receipts/cand-v032.json"] = valid_v3
  assert_eq(
    check_benchmark_metric_lock(true, lock_admitted_ok, cand_hashes, cand_contents, consumers).length(),
    0,
  )

  // R1-24 negative control 1: historical baseline attempting admits_candidate_release=true => HIGH
  let bad_hist_admit = replace_ascii_substr(
    lock_open,
    "\"admits_candidate_release\":false",
    "\"admits_candidate_release\":true",
  )
  let f_hist_admit = check_benchmark_metric_lock(true, bad_hist_admit, r_hashes, r_contents, consumers)
  assert_eq(f_hist_admit.length(), 1)
  assert_eq(f_hist_admit[0].id, "WD-BENCH-001")

  // R1-24 negative control 2: admitted state with empty candidate_receipts[] => HIGH
  let bad_empty_admit = replace_ascii_substr(
    lock_open,
    "\"candidate_admission_state\":\"open_pending_rc_cut\"",
    "\"candidate_admission_state\":\"admitted\"",
  )
  let f_empty_admit = check_benchmark_metric_lock(true, bad_empty_admit, r_hashes, r_contents, consumers)
  assert_eq(f_empty_admit.length(), 1)
  assert_eq(f_empty_admit[0].id, "WD-BENCH-001")

  // R1-24 negative control 3: schema 2 receipt listed in candidate_receipts[] => HIGH
  let s2_cand_sha = sha256_utf8_hex(r_body)
  let lock_s2_cand = replace_ascii_substr(
    lock_open,
    "\"candidate_admission_state\":\"open_pending_rc_cut\",\"candidate_receipts\":[]",
    "\"candidate_admission_state\":\"admitted\",\"candidate_receipts\":[{\"id\":\"bad_s2\",\"path\":\"receipts/bad-s2.json\",\"sha256\":\"" +
    s2_cand_sha +
    "\"}]",
  )
  let s2_hashes = r_hashes.copy()
  s2_hashes["receipts/bad-s2.json"] = s2_cand_sha
  let s2_contents = r_contents.copy()
  s2_contents["receipts/bad-s2.json"] = r_body
  let f_s2_cand = check_benchmark_metric_lock(true, lock_s2_cand, s2_hashes, s2_contents, consumers)
  assert_true(f_s2_cand.length() >= 1)
  assert_eq(f_s2_cand[0].id, "WD-BENCH-001")
  assert_true(f_s2_cand[0].evidence.contains("schema_version=2"))

  // R1-24 negative control 4: missing candidate receipt on disk => HIGH
  let f_miss_cand = check_benchmark_metric_lock(true, lock_admitted_ok, r_hashes, r_contents, consumers)
  assert_true(f_miss_cand.length() >= 1)
  assert_eq(f_miss_cand[0].id, "WD-BENCH-001")

  // R1-24 negative control 5: malformed JSON candidate receipt => HIGH
  let bad_json_txt = "{not-valid-json"
  let bad_json_sha = sha256_utf8_hex(bad_json_txt)
  let lock_bad_json = replace_ascii_substr(
    lock_open,
    "\"candidate_admission_state\":\"open_pending_rc_cut\",\"candidate_receipts\":[]",
    "\"candidate_admission_state\":\"admitted\",\"candidate_receipts\":[{\"id\":\"malformed\",\"path\":\"receipts/malformed.json\",\"sha256\":\"" +
    bad_json_sha +
    "\"}]",
  )
  let mj_hashes = r_hashes.copy()
  mj_hashes["receipts/malformed.json"] = bad_json_sha
  let mj_contents = r_contents.copy()
  mj_contents["receipts/malformed.json"] = bad_json_txt
  let f_mj = check_benchmark_metric_lock(true, lock_bad_json, mj_hashes, mj_contents, consumers)
  assert_eq(f_mj.length(), 1)
  assert_eq(f_mj[0].id, "WD-BENCH-001")

  // Stale median in consumer => HIGH WD-BENCH-001
  let stale_cons : Map[String, String] = Map([])
  stale_cons["README.md"] = "Verify: **16.14** / 17.65 vs libsecp256k1 v0.8.0 (" + r_sha + ")"
  let f_stale = check_benchmark_metric_lock(true, lock_open, r_hashes, r_contents, stale_cons)
  assert_eq(f_stale.length(), 1)
  assert_eq(f_stale[0].id, "WD-BENCH-001")

  // Superseded digest lingering => HIGH WD-BENCH-001
  let sup_cons : Map[String, String] = Map([])
  sup_cons["README.md"] = consumers["README.md"] + " old=1cc984d46f84008576ae3754c3a494ec86e36fe9c003a5d257ea4206d96b8997"
  let f_sup = check_benchmark_metric_lock(true, lock_open, r_hashes, r_contents, sup_cons)
  assert_eq(f_sup.length(), 1)
  assert_eq(f_sup[0].id, "WD-BENCH-001")

  // Missing consumer => HIGH WD-BENCH-001
  let f_miss = check_benchmark_metric_lock(true, lock_open, r_hashes, r_contents, Map([]))
  assert_eq(f_miss.length(), 1)
  assert_eq(f_miss[0].id, "WD-BENCH-001")

  // R1-24 strict release-cut admission & live HEAD^{tree} negative controls
  let live_tree = "0123456789abcdef0123456789abcdef01234567"
  let other_tree = "fedcba9876543210fedcba9876543210fedcba98"
  let lock_open_scoped = replace_ascii_substr(
    lock_open,
    "\"metric_id\":\"k1\"",
    "\"metric_id\":\"k1\",\"release_scope\":\"historical_v031_baseline\"",
  )

  // R1-24 strict negative control 1: open_pending_rc_cut + empty candidate_receipts[] FAILS HIGH under --strict!
  let f_strict_pending = check_benchmark_metric_lock_bound(
    true,
    lock_open_scoped,
    r_hashes,
    r_contents,
    consumers,
    true,
    live_tree,
  )
  assert_true(f_strict_pending.length() >= 2)
  assert_eq(f_strict_pending[0].id, "WD-BENCH-001")
  assert_eq(f_strict_pending[0].severity, Severity::High)
  assert_true(f_strict_pending[0].title.contains("pending"))

  // R1-24 strict negative control 2: "pending" candidate_admission_state FAILS HIGH under --strict!
  let lock_pending_str = replace_ascii_substr(
    lock_open_scoped,
    "\"candidate_admission_state\":\"open_pending_rc_cut\"",
    "\"candidate_admission_state\":\"pending\"",
  )
  let f_strict_pending2 = check_benchmark_metric_lock_bound(
    true,
    lock_pending_str,
    r_hashes,
    r_contents,
    consumers,
    true,
    live_tree,
  )
  assert_true(f_strict_pending2.length() >= 2)
  assert_eq(f_strict_pending2[0].id, "WD-BENCH-001")

  // R1-24 strict negative control 3: candidate_receipts="pending" FAILS HIGH!
  let lock_rcpts_pending = replace_ascii_substr(
    lock_open_scoped,
    "\"candidate_receipts\":[]",
    "\"candidate_receipts\":\"pending\"",
  )
  let f_rcpts_pending = check_benchmark_metric_lock_bound(
    true,
    lock_rcpts_pending,
    r_hashes,
    r_contents,
    consumers,
    true,
    live_tree,
  )
  assert_true(f_rcpts_pending.length() >= 2)
  assert_eq(f_rcpts_pending[0].id, "WD-BENCH-001")

  // R1-24 strict positive control: admitted schema-3 candidate receipt matching live HEAD^{tree} PASSES!
  let lock_admitted_scoped = replace_ascii_substr(
    lock_open_scoped,
    "\"candidate_admission_state\":\"open_pending_rc_cut\",\"candidate_receipts\":[]",
    "\"candidate_admission_state\":\"admitted\",\"required_candidate_ids\":[\"cand_arm64\"],\"candidate_receipts\":[{\"id\":\"cand_arm64\",\"path\":\"receipts/cand-v032.json\",\"sha256\":\"" +
    cand_sha +
    "\"}]",
  )
  assert_eq(
    check_benchmark_metric_lock_bound(
      true,
      lock_admitted_scoped,
      cand_hashes,
      cand_contents,
      consumers,
      true,
      live_tree,
    ).length(),
    0,
  )

  // R1-24 strict negative control 4: valid 40-hex tree_sha NOT matching live HEAD^{tree} FAILS HIGH!
  let f_tree_mismatch = check_benchmark_metric_lock_bound(
    true,
    lock_admitted_scoped,
    cand_hashes,
    cand_contents,
    consumers,
    true,
    other_tree,
  )
  assert_eq(f_tree_mismatch.length(), 1)
  assert_eq(f_tree_mismatch[0].id, "WD-BENCH-001")
  assert_eq(f_tree_mismatch[0].severity, Severity::High)
  assert_true(f_tree_mismatch[0].title.contains("HEAD^{tree}"))

  // Also test direct check_benchmark_receipt_provenance_bound mismatch
  let f_prov_tree = check_benchmark_receipt_provenance_bound(
    "receipts/cand-v032.json",
    valid_v3,
    other_tree,
  )
  assert_eq(f_prov_tree.length(), 1)
  assert_eq(f_prov_tree[0].id, "WD-BENCH-001")
  assert_true(f_prov_tree[0].title.contains("HEAD^{tree}"))

  // R1-24 strict negative control 5: historical receipt mis-scoped as candidate_v032 FAILS HIGH!
  let bad_hist_scope = replace_ascii_substr(
    lock_admitted_scoped,
    "\"release_scope\":\"historical_v031_baseline\"",
    "\"release_scope\":\"candidate_v032\"",
  )
  let f_bad_scope = check_benchmark_metric_lock_bound(
    true,
    bad_hist_scope,
    cand_hashes,
    cand_contents,
    consumers,
    true,
    live_tree,
  )
  assert_eq(f_bad_scope.length(), 1)
  assert_eq(f_bad_scope[0].id, "WD-BENCH-001")
  assert_true(f_bad_scope[0].title.contains("historical_v031_baseline"))
}

///|
test "V032-H-045 WD-KG-001 & WD-DOC-001 catch >15 MiB graph, stale commit, missing package, .gitignored chapter, and broken fragments" {
  let ok_ont =
    #|{"ontology_version": 8, "source_rev": "v8-abc1234", "nodes": [{"id": "pkg:libs/warden", "class_id": "Package", "file_path": "libs/warden/checks.mbt"}]}
  let existing : Map[String, Bool] = Map([])
  existing["libs/warden/checks.mbt"] = true
  let greport = "# Graph Report\n- Built from commit: `abc1234`\n"

  assert_eq(
    check_graph_and_ontology_integrity(
      [("graphify-out/graph.json", 10485760L)],
      true,
      greport,
      "abc1234def5678",
      true,
      [("docs/architecture/selune-ontology.json", true, ok_ont)],
      ["libs/warden"],
      existing,
    ).length(),
    0,
  )

  // Negative control 1: > 15 MiB tracked graphify-out => HIGH WD-KG-001
  let f_big = check_graph_and_ontology_integrity(
    [("graphify-out/graph.json", 16777216L)],
    true, greport, "abc1234def5678", true,
    [("docs/architecture/selune-ontology.json", true, ok_ont)],
    ["libs/warden"], existing,
  )
  assert_eq(f_big.length(), 1)
  assert_eq(f_big[0].id, "WD-KG-001")
  assert_eq(f_big[0].severity, Severity::High)

  // Negative control 2: stale graph commit in strict mode => HIGH WD-KG-001
  let f_stale_g = check_graph_and_ontology_integrity(
    [("graphify-out/graph.json", 1024L)],
    true, greport, "deadbeef999999", true,
    [("docs/architecture/selune-ontology.json", true, ok_ont)],
    ["libs/warden"], existing,
  )
  assert_eq(f_stale_g.length(), 1)
  assert_eq(f_stale_g[0].id, "WD-KG-001")
  assert_eq(f_stale_g[0].severity, Severity::High)

  // Negative control 3: missing package in ontology => HIGH WD-KG-001
  let f_pkg = check_graph_and_ontology_integrity(
    [("graphify-out/graph.json", 1024L)],
    true, greport, "abc1234def5678", true,
    [("docs/architecture/selune-ontology.json", true, ok_ont)],
    ["libs/warden", "libs/crypto_missing"], existing,
  )
  assert_eq(f_pkg.length(), 1)
  assert_eq(f_pkg[0].id, "WD-KG-001")

  // Doc links, .gitignored chapters, fragments & Diataxis quadrants
  let mdocs : Map[String, String] = Map([])
  mdocs["docs/silverfire-manual/README.md"] =
    "# Manual\n[T](manual/tutorials.md#step-one) [H](manual/how-to-guides.md) [R](manual/reference.md) [E](manual/explanation.md)\n"
  mdocs["docs/silverfire-manual/manual/tutorials.md"] = "# Tutorials\n## Step One\n"
  mdocs["docs/silverfire-manual/manual/how-to-guides.md"] = "# How-To\n"
  mdocs["docs/silverfire-manual/manual/reference.md"] = "# Reference\n"
  mdocs["docs/silverfire-manual/manual/explanation.md"] = "# Explanation\n"
  let tracked : Map[String, Bool] = Map([])
  mdocs.each(fn(k, _) { tracked[k] = true })

  assert_eq(
    check_release_doc_integrity(mdocs, Map([]), tracked, Map([]), tracked, true, true).length(),
    0,
  )

  // Negative control 4: .gitignored chapter => HIGH WD-DOC-001
  let ignored : Map[String, Bool] = Map([])
  ignored["docs/silverfire-manual/manual/tutorials.md"] = true
  let f_ign = check_release_doc_integrity(mdocs, Map([]), tracked, ignored, tracked, true, true)
  assert_true(f_ign.length() >= 1)
  assert_eq(f_ign[0].id, "WD-DOC-001")
  assert_eq(f_ign[0].severity, Severity::High)

  // Negative control 5: unresolved heading fragment => HIGH WD-DOC-001
  let bad_frag_docs = mdocs.copy()
  bad_frag_docs["docs/silverfire-manual/README.md"] =
    "# Manual\n[T](manual/tutorials.md#missing-anchor) [H](manual/how-to-guides.md) [R](manual/reference.md) [E](manual/explanation.md)\n"
  let f_frag = check_release_doc_integrity(bad_frag_docs, Map([]), tracked, Map([]), tracked, true, true)
  assert_eq(f_frag.length(), 1)
  assert_eq(f_frag[0].id, "WD-DOC-001")
  assert_true(f_frag[0].evidence.contains("missing-anchor"))
}

///|
test "V032-H-046 WD-BOUNDARY-001 enforces frozen SHA-256 authority, 18-ID set equality, exact L0..L4 ranks, strict MARS framing/quotes, and blocks native scope model" {
  let block_txt =
    #|requirement JasminSf023:
    #|  status open
    #|  scope model
    #|  owner "Silverfire"
    #|  x-evidence.lane "NonUpgradableEvidence"
    #|  x-evidence.upgradable "false"
    #|end
  let block_sha = sha256_utf8_hex(block_txt)
  let ledger_clean = block_txt +
    "\n\nrequirement SafeGcdModel:\n  status open\n  scope model\n  owner \"Silverfire\"\n  x-evidence.lane \"lean4\"\n  x-evidence.ceiling \"L3\"\nend\n\n" +
    "requirement ImplRow:\n  status open\n  scope implementation\n  owner \"Silverfire\"\n  x-evidence.lane \"llvm-ct-smt\"\n  x-evidence.ceiling \"L2\"\nend\n"
  let baseline =
    "{\"schema_version\":\"selune.permanent-boundaries.v1\",\"native_implementation_max_ceiling\":\"L2\",\"pinned_boundaries\":[{\"kind\":\"requirement\",\"row_id\":\"JasminSf023\",\"owner_ledger\":\"openspec/changes/selune-jasmin-silverfire/obligations.mars\",\"status\":\"open\",\"scope\":\"model\",\"owner\":\"Silverfire\",\"evidence_lane\":\"NonUpgradableEvidence\",\"upgradable\":\"false\",\"block_sha256\":\"" +
    block_sha +
    "\",\"admission_policy\":\"permanent_non_upgradable_open_boundary\"}]}"
  let baseline_sha = sha256_utf8_hex(baseline)

  let ledgers : Map[String, String] = Map([])
  ledgers["openspec/changes/selune-jasmin-silverfire/obligations.mars"] = ledger_clean
  // Clean ledger with matching frozen authority & independent `scope model` L3 row passes with 0 findings!
  assert_eq(
    check_permanent_boundaries_core(
      true,
      baseline,
      ledgers,
      baseline_sha,
      ["JasminSf023"],
    ).length(),
    0,
  )

  // R1-20 negative control 1: public check_permanent_boundaries_and_l2_ceiling rejects
  // coordinated edit / incomplete 1-row inventory against compiled frozen SHA-256 & 18-ID authority!
  let f_r120_pub = check_permanent_boundaries_and_l2_ceiling(true, baseline, ledgers)
  assert_true(f_r120_pub.length() >= 18)
  assert_eq(f_r120_pub[0].id, "WD-BOUNDARY-001")
  assert_true(f_r120_pub[0].title.contains("frozen compiled SHA-256 authority"))

  // R1-20 negative control 2: dropping a required ID from pinned_boundaries => HIGH WD-BOUNDARY-001
  let f_drop_req = check_permanent_boundaries_core(
    true,
    baseline,
    ledgers,
    baseline_sha,
    ["JasminSf023", "JasminSf024"],
  )
  assert_eq(f_drop_req.length(), 1)
  assert_eq(f_drop_req[0].id, "WD-BOUNDARY-001")
  assert_true(f_drop_req[0].evidence.contains("JasminSf024"))

  // R1-20 negative control 3: duplicate row_id in pinned_boundaries => HIGH WD-BOUNDARY-001
  let dup_baseline =
    "{\"schema_version\":\"selune.permanent-boundaries.v1\",\"native_implementation_max_ceiling\":\"L2\",\"pinned_boundaries\":[{\"kind\":\"requirement\",\"row_id\":\"JasminSf023\",\"owner_ledger\":\"openspec/changes/selune-jasmin-silverfire/obligations.mars\",\"status\":\"open\",\"scope\":\"model\",\"owner\":\"Silverfire\",\"evidence_lane\":\"NonUpgradableEvidence\",\"upgradable\":\"false\",\"block_sha256\":\"" +
    block_sha +
    "\",\"admission_policy\":\"permanent_non_upgradable_open_boundary\"},{\"kind\":\"requirement\",\"row_id\":\"JasminSf023\",\"owner_ledger\":\"openspec/changes/selune-jasmin-silverfire/obligations.mars\",\"status\":\"open\",\"scope\":\"model\",\"owner\":\"Silverfire\",\"evidence_lane\":\"NonUpgradableEvidence\",\"upgradable\":\"false\",\"block_sha256\":\"" +
    block_sha +
    "\",\"admission_policy\":\"permanent_non_upgradable_open_boundary\"}]}"
  let f_dup_row = check_permanent_boundaries_core(
    true,
    dup_baseline,
    ledgers,
    sha256_utf8_hex(dup_baseline),
    ["JasminSf023"],
  )
  assert_eq(f_dup_row.length(), 1)
  assert_eq(f_dup_row[0].id, "WD-BOUNDARY-001")
  assert_true(f_dup_row[0].title.contains("Duplicate row_id"))

  // Negative control: tampering permanent row status open -> closed => HIGH WD-BOUNDARY-001
  let tampered_status : Map[String, String] = Map([])
  tampered_status["openspec/changes/selune-jasmin-silverfire/obligations.mars"] = replace_ascii_substr(
    ledger_clean,
    "status open\n  scope model\n  owner \"Silverfire\"\n  x-evidence.lane \"NonUpgradableEvidence\"",
    "status closed\n  scope model\n  owner \"Silverfire\"\n  x-evidence.lane \"NonUpgradableEvidence\"",
  )
  let f_st = check_permanent_boundaries_core(
    true, baseline, tampered_status, baseline_sha, ["JasminSf023"],
  )
  assert_true(f_st.length() >= 1)
  assert_eq(f_st[0].id, "WD-BOUNDARY-001")
  assert_eq(f_st[0].severity, Severity::High)

  // Negative control: omitting permanent row => HIGH WD-BOUNDARY-001
  let omitted : Map[String, String] = Map([])
  omitted["openspec/changes/selune-jasmin-silverfire/obligations.mars"] = "requirement Other:\n  status open\n  scope model\nend\n"
  let f_om = check_permanent_boundaries_core(
    true, baseline, omitted, baseline_sha, ["JasminSf023"],
  )
  assert_eq(f_om.length(), 1)
  assert_eq(f_om[0].id, "WD-BOUNDARY-001")
  assert_true(f_om[0].evidence.contains("JasminSf023"))

  // Negative control: raising native implementation row to L3 => HIGH WD-BOUNDARY-001
  let raised_impl : Map[String, String] = Map([])
  raised_impl["openspec/changes/selune-jasmin-silverfire/obligations.mars"] = replace_ascii_substr(
    ledger_clean,
    "scope implementation\n  owner \"Silverfire\"\n  x-evidence.lane \"llvm-ct-smt\"\n  x-evidence.ceiling \"L2\"",
    "scope implementation\n  owner \"Silverfire\"\n  x-evidence.lane \"llvm-ct-smt\"\n  x-evidence.ceiling \"L3\"",
  )
  let f_l3 = check_permanent_boundaries_core(
    true, baseline, raised_impl, baseline_sha, ["JasminSf023"],
  )
  assert_eq(f_l3.length(), 1)
  assert_eq(f_l3[0].id, "WD-BOUNDARY-001")
  assert_true(f_l3[0].evidence.contains("ImplRow"))
  assert_eq(filter_findings_by_scope(f_l3, "crypto").length(), 1)

  // B-01 negative controls: parse_evidence_rank ONLY accepts exact L0..L4 and fails closed on -1
  assert_eq(parse_evidence_rank("L0"), 0)
  assert_eq(parse_evidence_rank("L1"), 1)
  assert_eq(parse_evidence_rank("L2"), 2)
  assert_eq(parse_evidence_rank("L3"), 3)
  assert_eq(parse_evidence_rank("L4"), 4)
  assert_eq(parse_evidence_rank("L2+"), -1)
  assert_eq(parse_evidence_rank("L25"), -1)
  assert_eq(parse_evidence_rank("L10"), -1)
  assert_eq(parse_evidence_rank("L2-L4"), -1)
  assert_eq(parse_evidence_rank("L5"), -1)
  assert_eq(parse_evidence_rank("custom"), -1)

  for bad_rank in ["L2+", "L25", "L10", "L2-L4", "bogus"] {
    let bad_rank_ledgers : Map[String, String] = Map([])
    bad_rank_ledgers["openspec/changes/selune-jasmin-silverfire/obligations.mars"] = replace_ascii_substr(
      ledger_clean,
      "x-evidence.ceiling \"L2\"",
      "x-evidence.ceiling \"" + bad_rank + "\"",
    )
    let f_br = check_permanent_boundaries_core(
      true, baseline, bad_rank_ledgers, baseline_sha, ["JasminSf023"],
    )
    assert_eq(f_br.length(), 1)
    assert_eq(f_br[0].id, "WD-BOUNDARY-001")
    assert_true(f_br[0].evidence.contains(bad_rank))
  }

  // B-02 negative control (a): new block header while inside unclosed block (deleted `end`)
  let nested_hdr_ledgers : Map[String, String] = Map([])
  nested_hdr_ledgers["openspec/changes/selune-jasmin-silverfire/obligations.mars"] = block_txt +
    "\n\nrequirement UnclosedRow:\n  status open\n  scope implementation\nrequirement NextRow:\n  status open\n  scope implementation\n  x-evidence.ceiling \"L2\"\nend\n"
  let f_nested = check_permanent_boundaries_core(
    true, baseline, nested_hdr_ledgers, baseline_sha, ["JasminSf023"],
  )
  assert_true(f_nested.length() >= 1)
  assert_eq(f_nested[0].id, "WD-BOUNDARY-001")
  assert_true(f_nested[0].evidence.contains("NextRow"))

  // B-02 negative control (b): EOF reached while inside unclosed block
  let eof_ledgers : Map[String, String] = Map([])
  eof_ledgers["openspec/changes/selune-jasmin-silverfire/obligations.mars"] = block_txt +
    "\n\nrequirement TruncatedAtEof:\n  status open\n  scope implementation\n  x-evidence.ceiling \"L3\"\n"
  let f_eof = check_permanent_boundaries_core(
    true, baseline, eof_ledgers, baseline_sha, ["JasminSf023"],
  )
  assert_eq(f_eof.length(), 1)
  assert_eq(f_eof[0].id, "WD-BOUNDARY-001")
  assert_true(f_eof[0].evidence.contains("EOF"))

  // B-02 negative control (c): duplicate attribute key inside block (shadowing attempt)
  let dup_attr_ledgers : Map[String, String] = Map([])
  dup_attr_ledgers["openspec/changes/selune-jasmin-silverfire/obligations.mars"] = block_txt +
    "\n\nrequirement DupAttrRow:\n  status open\n  scope model\n  scope implementation\n  x-evidence.ceiling \"L2\"\nend\n"
  let f_dup_attr = check_permanent_boundaries_core(
    true, baseline, dup_attr_ledgers, baseline_sha, ["JasminSf023"],
  )
  assert_true(f_dup_attr.length() >= 1)
  assert_eq(f_dup_attr[0].id, "WD-BOUNDARY-001")
  assert_true(f_dup_attr[0].evidence.contains("duplicate attribute key 'scope'"))

  // B-16 negative control (d): unterminated double-quoted string (`end == len`)
  let unterminated_quote_ledgers : Map[String, String] = Map([])
  unterminated_quote_ledgers["openspec/changes/selune-jasmin-silverfire/obligations.mars"] = block_txt +
    "\n\nrequirement BadQuoteRow:\n  status open\n  scope implementation\n  owner \"Silverfire\n  x-evidence.ceiling \"L2\"\nend\n"
  let f_quote = check_permanent_boundaries_core(
    true, baseline, unterminated_quote_ledgers, baseline_sha, ["JasminSf023"],
  )
  assert_eq(f_quote.length(), 1)
  assert_eq(f_quote[0].id, "WD-BOUNDARY-001")
  assert_true(f_quote[0].evidence.contains("unterminated double-quoted string"))

  // B-02 negative control (e): native implementation row attempting to self-declare `scope model`
  let self_model_lane : Map[String, String] = Map([])
  self_model_lane["openspec/changes/selune-jasmin-silverfire/obligations.mars"] = block_txt +
    "\n\nrequirement SneakyNativeRow:\n  status open\n  scope model\n  owner \"Silverfire\"\n  x-evidence.lane \"llvm-ct-smt\"\n  x-evidence.ceiling \"L3\"\nend\n"
  let f_self_lane = check_permanent_boundaries_core(
    true, baseline, self_model_lane, baseline_sha, ["JasminSf023"],
  )
  assert_true(f_self_lane.length() >= 2)
  assert_eq(f_self_lane[0].id, "WD-BOUNDARY-001")
  assert_true(f_self_lane[0].title.contains("self-declares scope model"))

  let self_model_pin : Map[String, String] = Map([])
  self_model_pin["openspec/changes/selune-jasmin-silverfire/obligations.mars"] = block_txt +
    "\n\nrequirement SneakyPinnedRow:\n  status open\n  scope model\n  owner \"Silverfire\"\n  x-evidence.lane \"lean4\"\n  x-evidence.ceiling \"L3\"\n  code_pin \"../../../libs/crypto_ecdsa/sign.mbt\" sha256 \"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\" symbol \"sign\"\nend\n"
  let f_self_pin = check_permanent_boundaries_core(
    true, baseline, self_model_pin, baseline_sha, ["JasminSf023"],
  )
  assert_true(f_self_pin.length() >= 2)
  assert_eq(f_self_pin[0].id, "WD-BOUNDARY-001")
  assert_true(f_self_pin[0].evidence.contains("code_pin"))

  // R2B-N1: Allowlist inversion on is_native_code_pin_path — ONLY canonical
  // spec/ or models/ paths with explicit proof/model suffix (.lean, .qnt, .v, .tla)
  // are non-native; EVERY other path or traversal/absolute path is NATIVE!
  assert_true(!is_native_code_pin_path("spec/V032HardeningProofs.lean"))
  assert_true(!is_native_code_pin_path("./spec/sub/Proof.v"))
  assert_true(!is_native_code_pin_path("models/quint/silverfire_multicore.qnt"))
  assert_true(!is_native_code_pin_path("models/tla/Protocol.tla"))

  for native_cp in [
    "jasmin/x.jazz",
    "jasmin/common.jinc",
    "asm/fe_mul.s",
    "bindings/client.ts",
    "crates/signer/src/lib.rs",
    "csrc/mbcrypto.c",
    "libs/crypto_ecdsa/sign.mbt",
    "spec/run_quint_controls.sh",
    "spec/x.mbt",
    "models/helper.js",
    "spec/.lean",
    "spec/../libs/x.mbt",
    "./../x",
    "../spec/V032HardeningProofs.lean",
    "spec/a/../../../spec/V032HardeningProofs.lean",
    "/spec/V032HardeningProofs.lean",
    "",
  ] {
    assert_true(is_native_code_pin_path(native_cp))
  }

  // R2B-N1 end-to-end negative controls: scope model + L3 with .jazz, .jinc, .s,
  // .ts, spec/../libs/x.mbt, and ./../x MUST fail both scope-model & L2 ceiling!
  for bad_cp in [
    "jasmin/x.jazz",
    "jasmin/x.jinc",
    "asm/x.s",
    "src/x.ts",
    "spec/../libs/x.mbt",
    "./../x",
    "/spec/Foo.lean",
  ] {
    let bad_pin_ledgers : Map[String, String] = Map([])
    bad_pin_ledgers["openspec/changes/selune-jasmin-silverfire/obligations.mars"] = block_txt +
      "\n\nrequirement R2BN1Row:\n  status open\n  scope model\n  owner \"Silverfire\"\n  x-evidence.lane \"lean4\"\n  x-evidence.ceiling \"L3\"\n  code_pin \"" +
      bad_cp +
      "\" sha256 \"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\" symbol \"sym\"\nend\n"
    let f_r2bn1 = check_permanent_boundaries_core(
      true, baseline, bad_pin_ledgers, baseline_sha, ["JasminSf023"],
    )
    assert_true(f_r2bn1.length() >= 2)
    assert_eq(f_r2bn1[0].id, "WD-BOUNDARY-001")
    assert_true(f_r2bn1[0].title.contains("self-declares scope model"))
    assert_true(f_r2bn1[1].title.contains("exceeds L2 evidence ceiling"))
  }

  // R2B-N1 positive control: scope model + L3 with canonical spec/*.lean passes
  let ok_model_pin : Map[String, String] = Map([])
  ok_model_pin["openspec/changes/selune-jasmin-silverfire/obligations.mars"] = block_txt +
    "\n\nrequirement ValidModelPinRow:\n  status open\n  scope model\n  owner \"Silverfire\"\n  x-evidence.lane \"lean4\"\n  x-evidence.ceiling \"L3\"\n  code_pin \"spec/V032HardeningProofs.lean\" sha256 \"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\" symbol \"thm\"\nend\n"
  assert_eq(
    check_permanent_boundaries_core(
      true, baseline, ok_model_pin, baseline_sha, ["JasminSf023"],
    ).length(),
    0,
  )
}

///|
test "R1-22 & R1-24: Merkle-safe evidence-only successor commit passes WD-QUINT-001 and WD-BENCH-001 under --release-cut, while ANY 1-byte libs/spec/models/bin/bindings/examples edit fails HIGH" {
  // 1. Strict release-evidence-only allowlist verification
  for ok_ev in [
    "receipts/quint-controls-v032.json",
    "receipts/ecdsa-benchmarks-arm64-v032.json",
    "docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json",
    "openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json",
    "openspec/changes/selune-v032-hardening/obligations.mars",
    "graphify-out/GRAPH_REPORT.md",
    "graphify-out/graph.json",
    "docs/architecture/diagram.svg",
    "docs/warden/WARDEN-LOG.md",
    "llm-wiki/SIM.md",
  ] {
    assert_true(is_release_evidence_only_path(ok_ev))
  }
  for bad_ev in [
    "libs/crypto_field/fe.mbt",
    "libs/crypto_custody/file_sink_native.mbt",
    "libs/warden/v032_bench.mbt",
    "spec/CustodyWalAnchor.qnt",
    "spec/run_quint_controls.sh",
    "models/quint/silverfire_multicore.qnt",
    "bindings/c/selune.h",
    "bin/selune",
    "examples/oracles/ecdsa/bench/run_bench.mjs",
    "ffi/c/selune.c",
    "proofs/crypto/Main.lean",
    "docs/crypto-assurance/ct-gate-manifest.json",
    "openspec/changes/selune-ecdsa/spec.md",
    "openspec/changes//receipts/x.json",
    "receipts/../libs/crypto_field/fe.mbt",
    "/receipts/quint-controls-v032.json",
    "",
  ] {
    assert_false(is_release_evidence_only_path(bad_ev))
  }

  let freeze_commit = "1111111111111111111111111111111111111111"
  let freeze_tree = "2222222222222222222222222222222222222222"
  let followup_head = "3333333333333333333333333333333333333333"
  let followup_tree = "4444444444444444444444444444444444444444"
  let base_sha = "0000000000000000000000000000000000000001"
  let runner_sha = "dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd"
  let evidence_only_diff : Array[String] = [
    "receipts/quint-controls-v032.json",
    "receipts/ecdsa-benchmarks-arm64-v032.json",
    "docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json",
    "openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json",
    "openspec/changes/selune-v032-hardening/obligations.mars",
    "graphify-out/GRAPH_REPORT.md",
    "docs/architecture/release-map.md",
    "docs/warden/WARDEN-LOG.md",
    "llm-wiki/log.md",
  ]

  // 2. R1-22 WD-QUINT-001 Merkle-safe successor commit positive + negative controls
  let live_hashes : Map[String, String] = Map([])
  live_hashes["spec/CustodyWalAnchor.qnt"] = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  live_hashes["spec/VaultSplitFfiProtocol.qnt"] = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  live_hashes["models/quint/silverfire_multicore.qnt"] = "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
  let ok_paths = ["libs/crypto_custody/file_sink_native.mbt"]
  let quint_rcpt =
    #|{
    #|  "schema_version": "selune.quint-controls.v1",
    #|  "evidence_ceiling": "L1",
    #|  "quint_version": "0.35.0",
    #|  "base_sha": "0000000000000000000000000000000000000001",
    #|  "code_freeze_commit": "1111111111111111111111111111111111111111",
    #|  "git_head": "1111111111111111111111111111111111111111",
    #|  "git_tree_sha": "2222222222222222222222222222222222222222",
    #|  "include_dirty": false,
    #|  "runner_path": "spec/run_quint_controls.sh",
    #|  "runner_sha256": "dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd",
    #|  "all_passed": true,
    #|  "checked_affected_paths": [
    #|    {"path": "libs/crypto_custody/file_sink_native.mbt", "model_id": "CustodyWalAnchor"}
    #|  ],
    #|  "changed_path_map": [
    #|    {"model_id": "CustodyWalAnchor", "paths": ["libs/crypto_custody/"]},
    #|    {"model_id": "VaultSplitFfiProtocol", "paths": ["libs/crypto_ffi/"]},
    #|    {"model_id": "silverfire_multicore", "paths": ["libs/silverfire_mt/"]}
    #|  ],
    #|  "models": [
    #|    {
    #|      "model_id": "CustodyWalAnchor",
    #|      "file": "spec/CustodyWalAnchor.qnt",
    #|      "sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    #|      "seed": "0x53454c01",
    #|      "max_samples": 2000,
    #|      "max_steps": 20,
    #|      "safe_status": "passed",
    #|      "witnesses": [
    #|        {"name": "WitCommitPair", "observed_traces": 400},
    #|        {"name": "WitTruncateOk", "observed_traces": 900},
    #|        {"name": "WitTruncateFailFenced", "observed_traces": 1500},
    #|        {"name": "WitAnchorWriteFailFenced", "observed_traces": 950},
    #|        {"name": "WitRollbackRejected", "observed_traces": 980},
    #|        {"name": "WitCleanReopenAfterCrash", "observed_traces": 710},
    #|        {"name": "WitWindowCrossedAndCompacted", "observed_traces": 120}
    #|      ],
    #|      "controls": [
    #|        {"module": "CustodyWalAnchorBuggyLag", "seed": "0x9", "deterministic_file": "spec/CustodyWalAnchor.qnt", "deterministic_file_sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", "refuted": true, "violation_matched": true, "steps": 3, "deterministic_tests_passed": 1},
    #|        {"module": "CustodyWalAnchorBuggyTruncate", "seed": "0xa", "deterministic_file": "spec/CustodyWalAnchor.qnt", "deterministic_file_sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", "refuted": true, "violation_matched": true, "steps": 4, "deterministic_tests_passed": 1}
    #|      ]
    #|    },
    #|    {
    #|      "model_id": "VaultSplitFfiProtocol",
    #|      "file": "spec/VaultSplitFfiProtocol.qnt",
    #|      "sha256": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
    #|      "seed": "0x53454c02",
    #|      "max_samples": 2000,
    #|      "max_steps": 20,
    #|      "safe_status": "passed",
    #|      "witnesses": [
    #|        {"name": "WitHonestRelease", "observed_traces": 1700},
    #|        {"name": "WitBlockedForgeDigest", "observed_traces": 1960},
    #|        {"name": "WitBlockedForgeR", "observed_traces": 1950},
    #|        {"name": "WitBlockedReplayK", "observed_traces": 1830},
    #|        {"name": "WitBlockedWrongD", "observed_traces": 1960},
    #|        {"name": "WitAllFourAttacksBlocked", "observed_traces": 1710}
    #|      ],
    #|      "controls": [
    #|        {"module": "VaultSplitFfiBuggyUnbound", "seed": "0x12", "deterministic_file": "spec/VaultSplitFfiProtocol.qnt", "deterministic_file_sha256": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", "refuted": true, "violation_matched": true, "steps": 2, "deterministic_tests_passed": 1}
    #|      ]
    #|    },
    #|    {
    #|      "model_id": "silverfire_multicore",
    #|      "file": "models/quint/silverfire_multicore.qnt",
    #|      "sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc",
    #|      "seed": "0x53454c03",
    #|      "max_samples": 2000,
    #|      "max_steps": 20,
    #|      "safe_status": "passed",
    #|      "witnesses": [
    #|        {"name": "witnessParallelCanonicalCommit", "observed_traces": 250},
    #|        {"name": "witnessTimeoutQuiescenceAndStaleDrop", "observed_traces": 1060},
    #|        {"name": "witnessWorkerCrashFailClosed", "observed_traces": 330},
    #|        {"name": "witnessWarmPoolMultiBatch", "observed_traces": 90},
    #|        {"name": "witnessLyingWorkerCaught", "observed_traces": 40},
    #|        {"name": "witnessReapRetryRecovered", "observed_traces": 420}
    #|      ],
    #|      "controls": [
    #|        {"module": "MTM1", "seed": "0x21", "deterministic_file": "models/quint/silverfire_multicore.qnt", "deterministic_file_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc", "refuted": true, "violation_matched": true, "steps": 2, "deterministic_tests_passed": 1},
    #|        {"module": "MTM2", "seed": "0x22", "deterministic_file": "models/quint/silverfire_multicore.qnt", "deterministic_file_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc", "refuted": true, "violation_matched": true, "steps": 3, "deterministic_tests_passed": 1},
    #|        {"module": "MTM3", "seed": "0x23", "deterministic_file": "models/quint/silverfire_multicore.qnt", "deterministic_file_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc", "refuted": true, "violation_matched": true, "steps": 4, "deterministic_tests_passed": 1},
    #|        {"module": "MTM4", "seed": "0x24", "deterministic_file": "models/quint/silverfire_multicore.qnt", "deterministic_file_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc", "refuted": true, "violation_matched": true, "steps": 5, "deterministic_tests_passed": 1},
    #|        {"module": "MTM5", "seed": "0x25", "deterministic_file": "models/quint/silverfire_multicore.qnt", "deterministic_file_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc", "refuted": true, "violation_matched": true, "steps": 5, "deterministic_tests_passed": 1},
    #|        {"module": "MTM6", "seed": "0x26", "deterministic_file": "models/quint/silverfire_multicore.qnt", "deterministic_file_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc", "refuted": true, "violation_matched": true, "steps": 4, "deterministic_tests_passed": 1},
    #|        {"module": "MTM7", "seed": "0x27", "deterministic_file": "models/quint/silverfire_multicore.qnt", "deterministic_file_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc", "refuted": true, "violation_matched": true, "steps": 5, "deterministic_tests_passed": 1},
    #|        {"module": "MTM8", "seed": "0x28", "deterministic_file": "models/quint/silverfire_multicore.qnt", "deterministic_file_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc", "refuted": true, "violation_matched": true, "steps": 5, "deterministic_tests_passed": 1}
    #|      ]
    #|    }
    #|  ]
    #|}
    #|
  assert_eq(extract_quint_receipt_git_head(quint_rcpt), freeze_commit)
  // Evidence-only successor commit passes WD-QUINT-001 with 0 findings!
  assert_eq(
    check_quint_controls_receipt_bound(
      true,
      quint_rcpt,
      live_hashes,
      ok_paths,
      base_sha,
      followup_head,
      followup_tree,
      runner_sha,
      freeze_tree,
      true,
      evidence_only_diff,
      false,
      false,
    ).length(),
    0,
  )
  // Single 1-byte edit to ANY libs/*, spec/*, models/*, bindings/*, bin/*, or examples/* path FAILS HIGH!
  for bad_edit in [
    "libs/crypto_field/fe.mbt",
    "spec/CustodyWalAnchor.qnt",
    "models/quint/silverfire_multicore.qnt",
    "bindings/c/selune.h",
    "bin/selune",
    "examples/oracles/ecdsa/bench/run_bench.mjs",
  ] {
    let diff_with_code = evidence_only_diff.copy()
    diff_with_code.push(bad_edit)
    let fq = check_quint_controls_receipt_bound(
      true,
      quint_rcpt,
      live_hashes,
      ok_paths,
      base_sha,
      followup_head,
      followup_tree,
      runner_sha,
      freeze_tree,
      true,
      diff_with_code,
      false,
      false,
    )
    assert_eq(fq.length(), 1)
    assert_eq(fq[0].id, "WD-QUINT-001")
    assert_eq(fq[0].severity, Severity::High)
    assert_true(fq[0].evidence.contains(bad_edit))
  }
  // Non-ancestor commit FAILS HIGH!
  let fq_non_anc = check_quint_controls_receipt_bound(
    true, quint_rcpt, live_hashes, ok_paths, base_sha, followup_head, followup_tree,
    runner_sha, freeze_tree, false, evidence_only_diff, false, false,
  )
  assert_eq(fq_non_anc.length(), 1)
  assert_true(fq_non_anc[0].title.contains("not an ancestor"))

  // 3. R1-24 WD-BENCH-001 Merkle-safe successor commit positive + negative controls under release_cut_strict=true
  let hist_rcpt = "{\"schema_version\":2,\"engines\":{\"silverfire_native\":{\"ops\":{\"secp256k1_verify\":{\"median_us\":16.134}}},\"libsecp256k1\":{\"ops\":{\"secp256k1_verify\":{\"median_us\":17.648}}}}}"
  let hist_sha = sha256_hex(Bytes::from_array(to_fixed_bytes(hist_rcpt)[:]))
  let cand_rcpt =
    #|{
    #|  "schema_version": 3,
    #|  "code_freeze_commit": "1111111111111111111111111111111111111111",
    #|  "git_head": "1111111111111111111111111111111111111111",
    #|  "git_tree_sha": "2222222222222222222222222222222222222222",
    #|  "provenance": {
    #|    "code_freeze_commit": "1111111111111111111111111111111111111111",
    #|    "tree_sha": "2222222222222222222222222222222222222222",
    #|    "git_dirty": false,
    #|    "executable_inputs": {"c_bench": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},
    #|    "loaded_libraries": [{"name": "libcrypto.so.3", "path": "/usr/lib/libcrypto.so.3", "sha256": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}],
    #|    "compiler_flags": {"cc": "clang 20", "cflags": "-O3", "ldflags": "-lcrypto"},
    #|    "hardware": {"arch": "arm64", "cpu_model": "ARMv9"},
    #|    "toolchain": {"moon": "0.1.2026", "clang": "20.1"},
    #|    "dispatch": {"openssl": {"observed": true, "provider": "default"}},
    #|    "blinding_posture": {"silverfire_native": "unblinded_ct", "openssl": "randomized_default"}
    #|  },
    #|  "engines": {"silverfire_native": {"ops": {"secp256k1_verify": {"median_us": 16.00}}}}
    #|}
    #|
  let cand_sha = sha256_hex(Bytes::from_array(to_fixed_bytes(cand_rcpt)[:]))
  let lock_rc_cut = "{\"schema_version\":\"selune.rc-metrics-lock.v2\",\"historical_baseline_lock\":{\"release\":\"v0.3.1\",\"admits_candidate_release\":false,\"receipts\":[{\"id\":\"r1\",\"path\":\"openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json\",\"sha256\":\"" +
    hist_sha +
    "\"}]},\"candidate_release_lock\":{\"release\":\"v0.3.2\",\"required_min_schema_version\":3,\"candidate_admission_state\":\"admitted\",\"required_candidate_ids\":[\"cand_arm64\"],\"candidate_receipts\":[{\"id\":\"cand_arm64\",\"path\":\"receipts/ecdsa-benchmarks-arm64-v032.json\",\"sha256\":\"" +
    cand_sha +
    "\",\"code_freeze_commit\":\"" +
    freeze_commit +
    "\",\"git_tree_sha\":\"" +
    freeze_tree +
    "\"}]},\"paired_metrics\":[{\"metric_id\":\"k1\",\"release_scope\":\"historical_v031_baseline\",\"receipt_path\":\"openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json\",\"op\":\"secp256k1_verify\",\"sf_engine\":\"silverfire_native\",\"ref_engine\":\"libsecp256k1\",\"denominator\":\"libsecp256k1 v0.8.0\",\"sf_median_us\":\"16.13\",\"ref_median_us\":\"17.65\",\"lower_side\":\"silverfire\"}],\"superseded_digests\":[],\"consumers\":[{\"path\":\"README.md\",\"required_full_digests\":[\"openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json\"],\"required_substrings\":[\"16.13\"]}]}"
  let rcpt_hashes : Map[String, String] = Map([])
  rcpt_hashes["openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json"] = hist_sha
  rcpt_hashes["receipts/ecdsa-benchmarks-arm64-v032.json"] = cand_sha
  let rcpt_contents : Map[String, String] = Map([])
  rcpt_contents["openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json"] = hist_rcpt
  rcpt_contents["receipts/ecdsa-benchmarks-arm64-v032.json"] = cand_rcpt
  let consumers : Map[String, String] = Map([])
  consumers["README.md"] = "digest=" + hist_sha + " median=16.13"

  // Extract commits helper finds freeze_commit
  assert_eq(
    extract_benchmark_lock_candidate_commits(lock_rc_cut, rcpt_contents),
    [freeze_commit],
  )

  // Evidence-only successor commit PASSES under release_cut_strict=true (`--release-cut`)!
  let ok_bindings : Map[String, ReceiptCommitBinding] = Map([])
  ok_bindings[freeze_commit] = {
    commit_sha: freeze_commit,
    resolved_tree_sha: freeze_tree,
    is_ancestor_of_head: true,
    changed_paths_to_head: evidence_only_diff,
    diff_probe_ok: true,
  }
  assert_eq(
    check_benchmark_metric_lock_merkle(
      true,
      lock_rc_cut,
      rcpt_hashes,
      rcpt_contents,
      consumers,
      true,
      followup_head,
      followup_tree,
      ok_bindings,
    ).length(),
    0,
  )

  // Single 1-byte edit to ANY libs/* or spec/* or examples/* file FAILS HIGH under --release-cut!
  for bad_edit in [
    "libs/crypto_ecdsa/sign.mbt",
    "spec/CustodyWalAnchor.qnt",
    "models/quint/silverfire_multicore.qnt",
    "bindings/c/selune.h",
    "bin/selune",
    "examples/oracles/ecdsa/bench/run_bench.mjs",
  ] {
    let diff_with_code = evidence_only_diff.copy()
    diff_with_code.push(bad_edit)
    let bad_bindings : Map[String, ReceiptCommitBinding] = Map([])
    bad_bindings[freeze_commit] = {
      commit_sha: freeze_commit,
      resolved_tree_sha: freeze_tree,
      is_ancestor_of_head: true,
      changed_paths_to_head: diff_with_code,
      diff_probe_ok: true,
    }
    let fb = check_benchmark_metric_lock_merkle(
      true,
      lock_rc_cut,
      rcpt_hashes,
      rcpt_contents,
      consumers,
      true,
      followup_head,
      followup_tree,
      bad_bindings,
    )
    assert_true(fb.length() >= 1)
    assert_eq(fb[0].id, "WD-BENCH-001")
    assert_eq(fb[0].severity, Severity::High)
    assert_true(fb[0].evidence.contains(bad_edit))
  }

  // Non-ancestor commit, forged tree SHA, and failed diff probe ALL FAIL HIGH under --release-cut!
  let non_anc_bindings : Map[String, ReceiptCommitBinding] = Map([])
  non_anc_bindings[freeze_commit] = {
    commit_sha: freeze_commit,
    resolved_tree_sha: freeze_tree,
    is_ancestor_of_head: false,
    changed_paths_to_head: evidence_only_diff,
    diff_probe_ok: true,
  }
  let fb_non_anc = check_benchmark_metric_lock_merkle(
    true, lock_rc_cut, rcpt_hashes, rcpt_contents, consumers, true, followup_head,
    followup_tree, non_anc_bindings,
  )
  assert_true(fb_non_anc.length() >= 1)
  assert_true(fb_non_anc[0].title.contains("not an ancestor"))

  let forged_tree_bindings : Map[String, ReceiptCommitBinding] = Map([])
  forged_tree_bindings[freeze_commit] = {
    commit_sha: freeze_commit,
    resolved_tree_sha: followup_tree,
    is_ancestor_of_head: true,
    changed_paths_to_head: evidence_only_diff,
    diff_probe_ok: true,
  }
  let fb_forged = check_benchmark_metric_lock_merkle(
    true, lock_rc_cut, rcpt_hashes, rcpt_contents, consumers, true, followup_head,
    followup_tree, forged_tree_bindings,
  )
  assert_true(fb_forged.length() >= 1)
  assert_true(fb_forged[0].title.contains("git object"))

  let diff_err_bindings : Map[String, ReceiptCommitBinding] = Map([])
  diff_err_bindings[freeze_commit] = {
    commit_sha: freeze_commit,
    resolved_tree_sha: freeze_tree,
    is_ancestor_of_head: true,
    changed_paths_to_head: [],
    diff_probe_ok: false,
  }
  let fb_diff_err = check_benchmark_metric_lock_merkle(
    true, lock_rc_cut, rcpt_hashes, rcpt_contents, consumers, true, followup_head,
    followup_tree, diff_err_bindings,
  )
  assert_true(fb_diff_err.length() >= 1)
  assert_true(fb_diff_err[0].title.contains("Unable to verify changed paths"))
}

///| Helper sealing a raw SCQA receipt JSON object string with its canonical `receiptSelfSha256`.
fn seal_scqa_receipt_json(body_without_braces : String) -> String {
  let unsigned_json = "{" + body_without_braces + "}"
  let self_sha = compute_scqa_receipt_self_sha256(unsigned_json)
  "{" + body_without_braces + ",\"receiptSelfSha256\":\"" + self_sha + "\"}"
}

///| Helper producing a fully passing `ScqaSnapshot` with real SHA-256 digests
/// (zero placeholder digests) for `WD-SCQA-001` unit tests.
fn make_passing_scqa_snapshot() -> ScqaSnapshot {
  let manifest =
    #|{
    #|  "schema_version": "selune-skill-manifest.v1",
    #|  "summary": { "tracked_skills": 10, "core_skills": 7 },
    #|  "skills": [
    #|    {
    #|      "id": "selunecraftqa",
    #|      "status": "active",
    #|      "path": "skills/selunecraftqa/SKILL.md"
    #|    }
    #|  ]
    #|}
  let ci_yml =
    #|jobs:
    #|  sim-mcp-wiki-site:
    #|    steps:
    #|      - name: SeluneCraft QA master gate
    #|        run: |
    #|          node games/selunecraft/tests/run_selunecraftqa.mjs \
    #|            --strict-clean --no-write-canonical
  let games_tree = sha256_utf8_hex("git-tree:games/selunecraft:rc16")
    .clamped_view(start=0, end=40)
    .to_owned()
  let site_tree = sha256_utf8_hex("git-tree:site/play:rc16")
    .clamped_view(start=0, end=40)
    .to_owned()
  let jen_tree = sha256_utf8_hex("git-tree:libs/jenevelle:rc16")
    .clamped_view(start=0, end=40)
    .to_owned()
  let assets_tree = sha256_utf8_hex("git-tree:site/assets:rc16")
    .clamped_view(start=0, end=40)
    .to_owned()
  let verify_blob = sha256_utf8_hex("git-blob:scripts/verify-web-v3.mjs:rc16")
    .clamped_view(start=0, end=40)
    .to_owned()
  let rec_head = sha256_utf8_hex("git-commit:rc16-head")
    .clamped_view(start=0, end=40)
    .to_owned()

  let scripts : Array[(String, Bool, String)] = []
  let canonical_children : Array[(String, String, Bool, String, String)] = []
  let child_path_map : Map[String, String] = Map([])
  for cp in scqa_suite_canonical_child_map() {
    child_path_map[cp.0] = cp.1
  }
  let app_bundle_sha = sha256_utf8_hex("bundle:site/play/selunecraft_app_mbt.mjs:rc16")
  let suites_sb = StringBuilder()
  let digests_sb = StringBuilder()
  let orch_sha = sha256_utf8_hex("script-source:" + SCQA_ORCHESTRATOR_PATH)
  digests_sb.write_string("\"orchestrator\":\"")
  digests_sb.write_string(orch_sha)
  digests_sb.write_string("\"")

  let suite_pairs = scqa_suite_script_map()
  for i = 0; i < suite_pairs.length(); i = i + 1 {
    let suite_name = suite_pairs[i].0
    let script_path = suite_pairs[i].1
    let canon_child_path = match child_path_map.get(suite_name) {
      Some(p) => p
      None => SCQA_CHILDREN_DIR_PREFIX + suite_name + ".json"
    }
    let script_sha = sha256_utf8_hex("script-source:" + script_path)
    let child_json = if suite_name == "glb_59_audit" {
      "{\"schema_version\":\"selunecraft.glb_59_audit.v1\",\"overall_status\":\"passed\",\"total_models\":59,\"failed\":0}"
    } else if suite_name == "fault_suite_f1_f9" || suite_name == "playtest_bot" {
      "{\"overallPassed\":true,\"suite\":\"" +
      suite_name +
      "\",\"servedAppSha256\":\"" +
      app_bundle_sha +
      "\"}"
    } else if suite_name == "kernel_bypass" {
      "{\"passed\":true,\"suite\":\"" +
      suite_name +
      "\",\"servedAppSha256\":\"" +
      app_bundle_sha +
      "\"}"
    } else if is_browser_suite(suite_name) {
      "{\"ok\":true,\"suite\":\"" +
      suite_name +
      "\",\"servedAppSha256\":\"" +
      app_bundle_sha +
      "\"}"
    } else {
      "{\"ok\":true,\"suite\":\"" + suite_name + "\"}"
    }
    let child_rcpt_sha = sha256_utf8_hex(child_json)
    scripts.push((script_path, true, script_sha))
    canonical_children.push(
      (suite_name, canon_child_path, true, child_rcpt_sha, child_json),
    )
    digests_sb.write_string(",\"")
    digests_sb.write_string(suite_name)
    digests_sb.write_string("\":\"")
    digests_sb.write_string(script_sha)
    digests_sb.write_string("\"")
    if i > 0 {
      suites_sb.write_string(",")
    }
    suites_sb.write_string("\"")
    suites_sb.write_string(suite_name)
    suites_sb.write_string("\":{\"passed\":true,\"scriptSha256\":\"")
    suites_sb.write_string(script_sha)
    suites_sb.write_string("\",\"receiptSha256\":\"")
    suites_sb.write_string(child_rcpt_sha)
    suites_sb.write_string("\",\"sha256\":\"")
    suites_sb.write_string(child_rcpt_sha)
    suites_sb.write_string("\",\"canonicalReceiptPath\":\"")
    suites_sb.write_string(canon_child_path)
    suites_sb.write_string("\"")
    if is_browser_suite(suite_name) {
      suites_sb.write_string(",\"servedAppSha256\":\"")
      suites_sb.write_string(app_bundle_sha)
      suites_sb.write_string("\"")
    }
    if suite_name == "visual_world_mutants" {
      suites_sb.write_string(",\"killedCount\":10,\"liveMutantsKilled\":6")
    }
    suites_sb.write_string("}")
  }
  scripts.push((SCQA_ORCHESTRATOR_PATH, true, orch_sha))

  let receipt_body =
    "\"schemaVersion\":\"selunecraftqa.master.v1\"," +
    "\"ok\":true," +
    "\"strictClean\":true," +
    "\"gitDirty\":false," +
    "\"gitHead\":\"" +
    rec_head +
    "\"," +
    "\"servedAppSha256\":\"" +
    app_bundle_sha +
    "\"," +
    "\"blocksTested\":31," +
    "\"blockCoverage\":31," +
    "\"biomesTested\":5," +
    "\"biomeCoverage\":5," +
    "\"mutantsKilled\":10," +
    "\"liveMutantsKilled\":6," +
    "\"subtreeHashes\":{" +
    "\"games_selunecraft\":\"" +
    games_tree +
    "\"," +
    "\"site_play\":\"" +
    site_tree +
    "\"," +
    "\"libs_jenevelle\":\"" +
    jen_tree +
    "\"," +
    "\"site_assets\":\"" +
    assets_tree +
    "\"," +
    "\"scripts_verify_web_v3\":\"" +
    verify_blob +
    "\"" +
    "}," +
    "\"digests\":{" +
    digests_sb.to_string() +
    "}," +
    "\"suites\":{" +
    suites_sb.to_string() +
    "}"
  let receipt = seal_scqa_receipt_json(receipt_body)
  {
    skill_doc_exists: true,
    skill_doc_nonempty: true,
    manifest_exists: true,
    manifest_content: manifest,
    required_scripts: scripts,
    ci_yml_exists: true,
    ci_yml_content: ci_yml,
    receipt_exists: true,
    receipt_content: receipt,
    canonical_child_receipts: canonical_children,
    live_app_bundle_sha256: app_bundle_sha,
    live_games_selunecraft_tree: games_tree,
    live_site_play_tree: site_tree,
    live_libs_jenevelle_tree: jen_tree,
    live_site_assets_tree: assets_tree,
    live_verify_web_v3_blob: verify_blob,
    dirty_scqa_paths: [],
    rec_head_is_ancestor: true,
    rec_head_games_tree: games_tree,
    diff_games_since_rec_head_ok: true,
    diff_games_since_rec_head: [],
  }
}

///|
test "WD-SCQA-001 positive controls: direct match, canonical self-hash, and Merkle-safe receipts subtree successor pass cleanly" {
  // Cross-language canonical JSON vectors verified against Node.js `canonicalJson`:
  // Includes multi-length keys (`artifactsDir` < `ok` < `z`) to guard against shortlex sorting!
  let cross_lang_json = "{\"z\":[1,true,false,null,\"hi\\n\\\"\\\\\"],\"a\":{\"b\":31,\"a\":\"ok\"},\"receiptSelfSha256\":\"deadbeef\"}"
  assert_eq(
    compute_scqa_receipt_self_sha256(cross_lang_json),
    "98ead1fe0ed5f5a06ce00f13fcbcd538cb70f10250af6e58b1ceba0a99f5a414",
  )
  let multi_len_json = "{\"ok\":true,\"z\":1,\"artifactsDir\":\"x\",\"receiptSelfSha256\":\"ignored\"}"
  assert_eq(
    compute_scqa_receipt_self_sha256(multi_len_json),
    "2dcb532a698829030d8017fac4e8174c6a81f9a85d41aea21ec7cb98d2142cbb",
  )

  let clean = make_passing_scqa_snapshot()
  assert_eq(check_selunecraft_qa_gate(clean).length(), 0)
  assert_eq(
    extract_scqa_receipt_git_head(clean.receipt_content),
    sha256_utf8_hex("git-commit:rc16-head")
    .clamped_view(start=0, end=40)
    .to_owned(),
  )
  assert_eq(extract_scqa_child_receipt_paths(clean.receipt_content).length(), 9)

  // Merkle-safe successor: committing selunecraftqa-latest.json + all 9 children/*.json
  // under games/selunecraft/spec/receipts/ keeps the Merkle input hash invariant!
  let merkle_ok : ScqaSnapshot = {
    ..clean,
    live_games_selunecraft_tree: "9999999999999999999999999999999999999999",
    rec_head_is_ancestor: true,
    rec_head_games_tree: clean.live_games_selunecraft_tree,
    diff_games_since_rec_head_ok: true,
    diff_games_since_rec_head: [
      SCQA_RECEIPT_PATH,
      "games/selunecraft/spec/receipts/children/verify-web-v3.json",
      "games/selunecraft/spec/receipts/children/fault-suite.json",
      "games/selunecraft/spec/receipts/children/kernel-bypass.json",
      "games/selunecraft/spec/receipts/children/playtest-bot.json",
      "games/selunecraft/spec/receipts/children/visual-world.json",
      "games/selunecraft/spec/receipts/children/block-biome.json",
      "games/selunecraft/spec/receipts/children/visual-world-mutants.json",
      "games/selunecraft/spec/receipts/children/golden-parity.json",
      "games/selunecraft/spec/receipts/children/glb-59-audit.json",
      "docs/warden/WARDEN-LOG.md",
    ],
  }
  assert_eq(check_selunecraft_qa_gate(merkle_ok).length(), 0)
}

///|
test "WD-SCQA-001 negative controls: skill, manifest, 10 scripts, and strict CI invocation" {
  let base = make_passing_scqa_snapshot()

  // 1. Missing or empty skill doc
  let f_skill_missing = check_selunecraft_qa_gate({
    ..base,
    skill_doc_exists: false,
  })
  assert_eq(f_skill_missing.length(), 1)
  assert_eq(f_skill_missing[0].id, "WD-SCQA-001")
  assert_eq(f_skill_missing[0].severity, Severity::High)

  let f_skill_empty = check_selunecraft_qa_gate({
    ..base,
    skill_doc_nonempty: false,
  })
  assert_eq(f_skill_empty.length(), 1)

  // 2. Missing manifest, draft status, or unregistered skill
  let f_man_missing = check_selunecraft_qa_gate({
    ..base,
    manifest_exists: false,
  })
  assert_eq(f_man_missing.length(), 1)

  let f_man_draft = check_selunecraft_qa_gate({
    ..base,
    manifest_content: replace_ascii_substr(
      base.manifest_content,
      "\"status\": \"active\"",
      "\"status\": \"draft\"",
    ),
  })
  assert_eq(f_man_draft.length(), 1)
  assert_true(f_man_draft[0].evidence.contains("status_ok=false"))

  let f_man_unreg = check_selunecraft_qa_gate({
    ..base,
    manifest_content: "{\"summary\":{\"tracked_skills\":9},\"skills\":[]}",
  })
  assert_eq(f_man_unreg.length(), 1)
  assert_true(f_man_unreg[0].evidence.contains("found_id=false"))

  // 3. Missing one of the 10 required QA scripts
  let scripts_missing_one : Array[(String, Bool, String)] = []
  for entry in base.required_scripts {
    if entry.0 == "games/selunecraft/tests/glb_59_audit.mjs" {
      scripts_missing_one.push((entry.0, false, ""))
    } else {
      scripts_missing_one.push(entry)
    }
  }
  let f_script = check_selunecraft_qa_gate({
    ..base,
    required_scripts: scripts_missing_one,
  })
  assert_true(f_script.length() >= 1)
  assert_eq(f_script[0].id, "WD-SCQA-001")
  assert_true(f_script[0].evidence.contains("glb_59_audit.mjs"))

  // 4. CI missing run_selunecraftqa.mjs, missing --strict-clean, or commented out
  let f_ci_old_4suite = check_selunecraft_qa_gate({
    ..base,
    ci_yml_content: "steps:\n  - run: node games/selunecraft/tests/visual_world_suite.mjs --strict-clean\n",
  })
  assert_eq(f_ci_old_4suite.length(), 1)
  assert_eq(f_ci_old_4suite[0].id, "WD-SCQA-001")
  assert_true(f_ci_old_4suite[0].evidence.contains("run_selunecraftqa.mjs"))

  let f_ci_no_strict = check_selunecraft_qa_gate({
    ..base,
    ci_yml_content: "steps:\n  - run: node games/selunecraft/tests/run_selunecraftqa.mjs --no-write-canonical\n",
  })
  assert_eq(f_ci_no_strict.length(), 1)
  assert_true(f_ci_no_strict[0].evidence.contains("--strict-clean"))

  let f_ci_commented = check_selunecraft_qa_gate({
    ..base,
    ci_yml_content: "steps:\n  - run: |\n      # node games/selunecraft/tests/run_selunecraftqa.mjs --strict-clean\n      echo ok\n",
  })
  assert_eq(f_ci_commented.length(), 1)
}

///|
test "WD-SCQA-001 negative controls: self-hash, tampered script/receipt digests, coverage, mutants, and 5 pinned git inputs" {
  let base = make_passing_scqa_snapshot()

  // 1. Missing and malformed receipt
  assert_eq(
    check_selunecraft_qa_gate({ ..base, receipt_exists: false, receipt_content: "" }).length(),
    1,
  )
  assert_eq(
    check_selunecraft_qa_gate({ ..base, receipt_content: "{not valid json" }).length(),
    1,
  )

  // 2. Hand-edited receipt breaks canonical `receiptSelfSha256` (Seat 1 N9)
  let tampered_ok = replace_ascii_substr(
    base.receipt_content,
    "\"schemaVersion\":\"selunecraftqa.master.v1\"",
    "\"schemaVersion\":\"selunecraftqa.master.v2\"",
  )
  let f_self_hash = check_selunecraft_qa_gate({
    ..base,
    receipt_content: tampered_ok,
  })
  assert_eq(f_self_hash.length(), 1)
  assert_eq(f_self_hash[0].id, "WD-SCQA-001")
  assert_true(f_self_hash[0].evidence.contains("receiptSelfSha256 mismatch"))

  // 3. Re-sealed receipt with bad flags, coverage, or mutant counts MUST STILL FAIL
  let reseal = fn(old_sub : String, new_sub : String) -> String {
    let edited = replace_ascii_substr(base.receipt_content, old_sub, new_sub)
    let new_sha = compute_scqa_receipt_self_sha256(edited)
    let old_sha = compute_scqa_receipt_self_sha256(base.receipt_content)
    replace_ascii_substr(edited, old_sha, new_sha)
  }

  let f_not_ok = check_selunecraft_qa_gate({
    ..base,
    receipt_content: reseal("\"ok\":true", "\"ok\":false"),
  })
  assert_eq(f_not_ok.length(), 1)
  assert_true(f_not_ok[0].evidence.contains("ok=false"))

  let f_not_strict = check_selunecraft_qa_gate({
    ..base,
    receipt_content: reseal("\"strictClean\":true", "\"strictClean\":false"),
  })
  assert_eq(f_not_strict.length(), 1)
  assert_true(f_not_strict[0].evidence.contains("strictClean=false"))

  let f_git_dirty = check_selunecraft_qa_gate({
    ..base,
    receipt_content: reseal("\"gitDirty\":false", "\"gitDirty\":true"),
  })
  assert_eq(f_git_dirty.length(), 1)
  assert_true(f_git_dirty[0].evidence.contains("gitDirty=true"))

  let f_blocks = check_selunecraft_qa_gate({
    ..base,
    receipt_content: reseal("\"blockCoverage\":31", "\"blockCoverage\":30"),
  })
  assert_eq(f_blocks.length(), 1)
  assert_true(f_blocks[0].evidence.contains("blockCoverage=30 != 31"))

  let f_biomes = check_selunecraft_qa_gate({
    ..base,
    receipt_content: reseal("\"biomeCoverage\":5", "\"biomeCoverage\":4"),
  })
  assert_eq(f_biomes.length(), 1)
  assert_true(f_biomes[0].evidence.contains("biomeCoverage=4 != 5"))

  let f_mutants = check_selunecraft_qa_gate({
    ..base,
    receipt_content: reseal("\"mutantsKilled\":10", "\"mutantsKilled\":9"),
  })
  assert_eq(f_mutants.length(), 1)
  assert_true(f_mutants[0].evidence.contains("mutantsKilled=9 < 10"))

  let f_live_mut = check_selunecraft_qa_gate({
    ..base,
    receipt_content: reseal("\"liveMutantsKilled\":6", "\"liveMutantsKilled\":0"),
  })
  assert_eq(f_live_mut.length(), 1)
  assert_true(f_live_mut[0].evidence.contains("liveMutantsKilled=0 < 1"))

  // 4. Tampered on-disk script SHA-256 (suite script AND orchestrator) MUST FAIL
  let scripts_tampered_suite : Array[(String, Bool, String)] = []
  for entry in base.required_scripts {
    if entry.0 == "scripts/verify-web-v3.mjs" {
      scripts_tampered_suite.push((entry.0, true, sha256_utf8_hex("tampered-verify-web-v3")))
    } else {
      scripts_tampered_suite.push(entry)
    }
  }
  let f_tampered_script = check_selunecraft_qa_gate({
    ..base,
    required_scripts: scripts_tampered_suite,
  })
  assert_eq(f_tampered_script.length(), 1)
  assert_true(f_tampered_script[0].evidence.contains("verify_web_v3.scriptSha256 drifted"))

  let scripts_tampered_orch : Array[(String, Bool, String)] = []
  for entry in base.required_scripts {
    if entry.0 == SCQA_ORCHESTRATOR_PATH {
      scripts_tampered_orch.push((entry.0, true, sha256_utf8_hex("tampered-orchestrator")))
    } else {
      scripts_tampered_orch.push(entry)
    }
  }
  let f_tampered_orch = check_selunecraft_qa_gate({
    ..base,
    required_scripts: scripts_tampered_orch,
  })
  assert_eq(f_tampered_orch.length(), 1)
  assert_true(f_tampered_orch[0].evidence.contains("digests.orchestrator drifted"))

  // 5. UNCONDITIONAL canonical child receipt checks (Seat 2 Warden P1):
  //    (a) Missing ANY single child receipt JSON on disk MUST FAIL WD-SCQA-001!
  let child_missing_one : Array[(String, String, Bool, String, String)] = []
  for entry in base.canonical_child_receipts {
    if entry.0 == "playtest_bot" {
      child_missing_one.push((entry.0, entry.1, false, "", ""))
    } else {
      child_missing_one.push(entry)
    }
  }
  let f_missing_child = check_selunecraft_qa_gate({
    ..base,
    canonical_child_receipts: child_missing_one,
  })
  assert_eq(f_missing_child.length(), 1)
  assert_eq(f_missing_child[0].id, "WD-SCQA-001")
  assert_true(f_missing_child[0].evidence.contains("playtest_bot"))
  assert_true(f_missing_child[0].evidence.contains("missing or unreadable on disk"))

  //    (b) Empty canonical_child_receipts snapshot (absent children on fresh clone) MUST FAIL!
  let f_absent_all_children = check_selunecraft_qa_gate({
    ..base,
    canonical_child_receipts: [],
  })
  assert_eq(f_absent_all_children.length(), 1)
  assert_eq(f_absent_all_children[0].id, "WD-SCQA-001")
  assert_true(f_absent_all_children[0].evidence.contains("missing from snapshot"))

  //    (c) Tampered on-disk child receipt bytes MUST FAIL!
  let child_tampered : Array[(String, String, Bool, String, String)] = []
  for entry in base.canonical_child_receipts {
    if entry.0 == "visual_world_suite" {
      child_tampered.push(
        (
          entry.0,
          entry.1,
          true,
          sha256_utf8_hex("tampered-child-receipt"),
          "{\"ok\":true}",
        ),
      )
    } else {
      child_tampered.push(entry)
    }
  }
  let f_tampered_child = check_selunecraft_qa_gate({
    ..base,
    canonical_child_receipts: child_tampered,
  })
  assert_eq(f_tampered_child.length(), 1)
  assert_true(f_tampered_child[0].evidence.contains("visual_world_suite.receiptSha256 drifted"))

  //    (d) Placeholder receiptSha256 == scriptSha256 MUST FAIL!
  let real_v3_script_sha = sha256_utf8_hex("script-source:scripts/verify-web-v3.mjs")
  let app_bundle_sha = sha256_utf8_hex("bundle:site/play/selunecraft_app_mbt.mjs:rc16")
  let real_v3_child_json =
    "{\"ok\":true,\"suite\":\"verify_web_v3\",\"servedAppSha256\":\"" +
    app_bundle_sha +
    "\"}"
  let real_v3_rcpt_sha = sha256_utf8_hex(real_v3_child_json)
  let f_placeholder_rcpt = check_selunecraft_qa_gate({
    ..base,
    receipt_content: reseal(real_v3_rcpt_sha, real_v3_script_sha),
  })
  assert_eq(f_placeholder_rcpt.length(), 1)
  assert_true(f_placeholder_rcpt[0].evidence.contains("equals scriptSha256"))

  //    (e) canonicalReceiptPath outside games/selunecraft/spec/receipts/children/ MUST FAIL!
  let f_noncanon_path = check_selunecraft_qa_gate({
    ..base,
    receipt_content: reseal(
      "games/selunecraft/spec/receipts/children/verify-web-v3.json",
      "target/visual-qa/verify-web-v3.json",
    ),
  })
  assert_eq(f_noncanon_path.length(), 1)
  assert_true(f_noncanon_path[0].evidence.contains("canonicalReceiptPath missing or outside"))

  //    (f) Mismatched servedAppSha256 against live site/play/selunecraft_app_mbt.mjs MUST FAIL!
  let f_bundle_drift = check_selunecraft_qa_gate({
    ..base,
    live_app_bundle_sha256: sha256_utf8_hex("bundle:rebuilt-different-app"),
  })
  assert_eq(f_bundle_drift.length(), 1)
  assert_true(f_bundle_drift[0].evidence.contains("servedAppSha256 drifted"))

  //    (g) Disagreement between a single browser child receipt's servedAppSha256 and master MUST FAIL!
  let stale_app_sha = sha256_utf8_hex("bundle:stale-browser-suite-app")
  let child_stale_app : Array[(String, String, Bool, String, String)] = []
  let stale_fault_json =
    "{\"overallPassed\":true,\"suite\":\"fault_suite_f1_f9\",\"servedAppSha256\":\"" +
    stale_app_sha +
    "\"}"
  let stale_fault_sha = sha256_utf8_hex(stale_fault_json)
  let orig_fault_json =
    "{\"overallPassed\":true,\"suite\":\"fault_suite_f1_f9\",\"servedAppSha256\":\"" +
    app_bundle_sha +
    "\"}"
  let orig_fault_sha = sha256_utf8_hex(orig_fault_json)
  for entry in base.canonical_child_receipts {
    if entry.0 == "fault_suite_f1_f9" {
      child_stale_app.push(
        (entry.0, entry.1, true, stale_fault_sha, stale_fault_json),
      )
    } else {
      child_stale_app.push(entry)
    }
  }
  let f_child_app_mismatch = check_selunecraft_qa_gate({
    ..base,
    canonical_child_receipts: child_stale_app,
    receipt_content: reseal(orig_fault_sha, stale_fault_sha),
  })
  assert_eq(f_child_app_mismatch.length(), 1)
  assert_true(f_child_app_mismatch[0].evidence.contains("servedAppSha256 mismatch"))

  //    (h) Browser child receipt MISSING its own servedAppSha256 MUST FAIL even when master carries it!
  let no_sha_kb_json = "{\"passed\":true,\"suite\":\"kernel_bypass\"}"
  let no_sha_kb_sha = sha256_utf8_hex(no_sha_kb_json)
  let orig_kb_json =
    "{\"passed\":true,\"suite\":\"kernel_bypass\",\"servedAppSha256\":\"" +
    app_bundle_sha +
    "\"}"
  let orig_kb_sha = sha256_utf8_hex(orig_kb_json)
  let child_missing_app_sha : Array[(String, String, Bool, String, String)] = []
  for entry in base.canonical_child_receipts {
    if entry.0 == "kernel_bypass" {
      child_missing_app_sha.push(
        (entry.0, entry.1, true, no_sha_kb_sha, no_sha_kb_json),
      )
    } else {
      child_missing_app_sha.push(entry)
    }
  }
  let f_child_no_app_sha = check_selunecraft_qa_gate({
    ..base,
    canonical_child_receipts: child_missing_app_sha,
    receipt_content: reseal(orig_kb_sha, no_sha_kb_sha),
  })
  assert_eq(f_child_no_app_sha.length(), 1)
  assert_true(f_child_no_app_sha[0].evidence.contains("cannot inherit from master"))

  //    (i) GLB child receipt with overall_status != "passed" MUST FAIL!
  let fail_glb_json = "{\"schema_version\":\"selunecraft.glb_59_audit.v1\",\"overall_status\":\"failed\",\"total_models\":59,\"failed\":1}"
  let fail_glb_sha = sha256_utf8_hex(fail_glb_json)
  let orig_glb_json = "{\"schema_version\":\"selunecraft.glb_59_audit.v1\",\"overall_status\":\"passed\",\"total_models\":59,\"failed\":0}"
  let orig_glb_sha = sha256_utf8_hex(orig_glb_json)
  let child_fail_glb : Array[(String, String, Bool, String, String)] = []
  for entry in base.canonical_child_receipts {
    if entry.0 == "glb_59_audit" {
      child_fail_glb.push((entry.0, entry.1, true, fail_glb_sha, fail_glb_json))
    } else {
      child_fail_glb.push(entry)
    }
  }
  let f_fail_glb = check_selunecraft_qa_gate({
    ..base,
    canonical_child_receipts: child_fail_glb,
    receipt_content: reseal(orig_glb_sha, fail_glb_sha),
  })
  assert_eq(f_fail_glb.length(), 1)
  assert_true(f_fail_glb[0].evidence.contains("does not attest passing status"))

  // 6. Dirty working tree on pinned inputs (including scripts/verify-web-v3.mjs and site/assets)
  let f_dirty_verify = check_selunecraft_qa_gate({
    ..base,
    dirty_scqa_paths: ["scripts/verify-web-v3.mjs"],
  })
  assert_eq(f_dirty_verify.length(), 1)
  assert_true(f_dirty_verify[0].evidence.contains("scripts/verify-web-v3.mjs"))

  // 7. Live git hash drift across site/play, libs/jenevelle, site/assets, and scripts/verify-web-v3.mjs
  let f_site_drift = check_selunecraft_qa_gate({
    ..base,
    live_site_play_tree: "5555555555555555555555555555555555555555",
  })
  assert_eq(f_site_drift.length(), 1)
  assert_true(f_site_drift[0].evidence.contains("site_play drifted"))

  let f_jen_drift = check_selunecraft_qa_gate({
    ..base,
    live_libs_jenevelle_tree: "6666666666666666666666666666666666666666",
  })
  assert_eq(f_jen_drift.length(), 1)
  assert_true(f_jen_drift[0].evidence.contains("libs_jenevelle drifted"))

  let f_assets_drift = check_selunecraft_qa_gate({
    ..base,
    live_site_assets_tree: "7777777777777777777777777777777777777777",
  })
  assert_eq(f_assets_drift.length(), 1)
  assert_true(f_assets_drift[0].evidence.contains("site_assets drifted"))

  let f_verify_blob_drift = check_selunecraft_qa_gate({
    ..base,
    live_verify_web_v3_blob: "8888888888888888888888888888888888888888",
  })
  assert_eq(f_verify_blob_drift.length(), 1)
  assert_true(f_verify_blob_drift[0].evidence.contains("scripts_verify_web_v3 drifted"))

  // 8. Merkle successor commit modifying a non-receipt file under games/selunecraft MUST FAIL
  let f_merkle_code_edit = check_selunecraft_qa_gate({
    ..base,
    live_games_selunecraft_tree: "9999999999999999999999999999999999999999",
    rec_head_is_ancestor: true,
    rec_head_games_tree: base.live_games_selunecraft_tree,
    diff_games_since_rec_head_ok: true,
    diff_games_since_rec_head: [
      SCQA_RECEIPT_PATH,
      "games/selunecraft/src/world/chunk_digest.mbt",
    ],
  })
  assert_eq(f_merkle_code_edit.length(), 1)
  assert_true(f_merkle_code_edit[0].evidence.contains("games_selunecraft drifted"))

  let f_merkle_non_anc = check_selunecraft_qa_gate({
    ..base,
    live_games_selunecraft_tree: "9999999999999999999999999999999999999999",
    rec_head_is_ancestor: false,
    rec_head_games_tree: base.live_games_selunecraft_tree,
    diff_games_since_rec_head_ok: true,
    diff_games_since_rec_head: [SCQA_RECEIPT_PATH],
  })
  assert_eq(f_merkle_non_anc.length(), 1)
  assert_true(f_merkle_non_anc[0].evidence.contains("games_selunecraft drifted"))
}
