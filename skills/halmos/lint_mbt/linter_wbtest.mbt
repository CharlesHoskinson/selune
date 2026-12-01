///|
fn has_rule(report : HalmosLintReport, rule_id : String) -> Bool {
  for iss in report.issues {
    if iss.rule_id == rule_id {
      return true
    }
  }
  false
}

///|
test "halmos_lint: authentic Halmos-grade exposition passes with zero errors and zero warnings" {
  let good =
    #|---
    #|title: Non-Homomorphic Field Crossing
    #|---
    #|
    #|# Why ECDSA Coordinate Reduction Lives in Set
    #|
    #|ECDSA verification moves an elliptic-curve coordinate from the base prime field into the scalar field of distinct prime order, yet no ring homomorphism connects two fields of different sizes. Mix those moduli, and signature verification fails silently.
    #|
    #|Let $p$ and $n$ be distinct primes, and write $U(\mathbb{F}_p)$ for the underlying set of canonical integers from zero through $p - 1$. The upper path adds two elements in $\mathbb{F}_p$ first and then reduces modulo $n$. The lower path reduces each operand modulo $n$ first and then adds in $\mathbb{F}_n$.
    #|
    #|Take $p = 79$ and $n = 67$, and evaluate both paths on the pair $(78, 1)$. Along the upper path, $78 + 1$ wraps to $0$ modulo $79$, which maps to $0$ in $\mathbb{F}_{67}$. Along the lower path, $78$ reduces to $11$, and $11 + 1 = 12$ modulo $67$. Since $0$ differs from $12$, the square fails to commute.
    #|
    #|This witness establishes non-commutativity in `Set`. Side-channel leakage and key custody lie outside this figure.
  let report = lint_prose(
    good,
    expected_labels=["U(\\mathbb{F}_p)", "79", "67", "(78, 1)"],
  )
  assert_true(report.passed)
  assert_eq(report.error_count, 0)
  assert_eq(report.warning_count, 0)
  assert_true(report.sentence_count >= 8)
  assert_true(report.to_json().contains("\"passed\":true"))
}

///|
test "halmos_lint: technical-term exemption passes simply connected, simply transitive, and simply ordered" {
  let topo =
    #|Every simply connected compact three-manifold without boundary is homeomorphic to the three-sphere.
    #|A group action is called simply transitive if for every ordered pair of points there is a unique group element taking the first to the second.
    #|Every finite simply ordered set has a least element.
  let report = lint_prose(topo)
  assert_true(report.passed)
  assert_eq(report.error_count, 0)
  assert_false(has_rule(report, "HLM-003"))

  // Contrast: bare adverbial handwave "simply" MUST still fail HLM-003!
  let bad = "We simply drop the higher terms and conclude the bound holds."
  let bad_report = lint_prose(bad)
  assert_false(bad_report.passed)
  assert_true(has_rule(bad_report, "HLM-003"))
}

///|
test "halmos_lint: catches HLM-001 symbol-initial sentences and HLM-002 prose logic symbols" {
  let s1 = lint_prose("$f$ is continuous on every compact interval.")
  assert_false(s1.passed)
  assert_true(has_rule(s1, "HLM-001"))

  let s2 = lint_prose("f is continuous on every compact interval.")
  assert_false(s2.passed)
  assert_true(has_rule(s2, "HLM-001"))

  let s3 = lint_prose("`sign_core` consumes the nonce once.")
  assert_false(s3.passed)
  assert_true(has_rule(s3, "HLM-001"))

  // "A" and "I" are valid English words and must NOT trigger HLM-001
  let s_ok = lint_prose("A continuous function on a compact space is bounded. I prefer direct proofs.")
  assert_true(s_ok.passed)
  assert_false(has_rule(s_ok, "HLM-001"))

  // HLM-002: both raw Unicode and inline LaTeX logic symbols fail outside display math
  let l1 = lint_prose("We know ∀ x in G that x = 0.")
  assert_false(l1.passed)
  assert_true(has_rule(l1, "HLM-002"))

  let l2 = lint_prose("We claim $\\forall x \\in G$, $\\exists y$ such that $x \\implies y$.")
  assert_false(l2.passed)
  assert_true(has_rule(l2, "HLM-002"))

  // Display math blocks and backtick mentions are exempt
  let l_ok = lint_prose(
    "Avoid raw `∀` or `\\forall` in prose.\n\n$$\n\\forall x \\in G,\\; x \\cdot e = x.\n$$\n",
  )
  assert_true(l_ok.passed)
  assert_false(has_rule(l_ok, "HLM-002"))
}

///|
test "halmos_lint: catches HLM-003 handwaves, HLM-004 caricature/AI slop, and HLM-005 iff in definitions" {
  let bad =
    #|As Halmos would say, let us delve into the rich tapestry of elliptic curves.
    #|Clearly, the modular reduction is obviously valid and trivially preserves order.
    #|It is worth noting that this map is not merely a formula, but also a bridge.
    #|A map is called linear iff it preserves sums and scalar multiples.
  let report = lint_prose(bad)
  assert_false(report.passed)
  assert_true(has_rule(report, "HLM-003"))
  assert_true(has_rule(report, "HLM-004"))
  assert_true(has_rule(report, "HLM-005"))
  assert_true(report.error_count >= 5)

  // `iff` in a theorem/biconditional statement (NOT a definition) passes HLM-005!
  let ok_iff = lint_prose(
    "Two boxes commute iff they share no effect state rail.",
  )
  assert_true(ok_iff.passed)
  assert_false(has_rule(ok_iff, "HLM-005"))

  // Backtick mentions in style documentation do not trigger HLM-003 / HLM-004 / HLM-005
  let docs =
    #|Avoid handwaves like `clearly`, `obviously`, `trivially`, and `simply`.
    #|Cut phrases like `delve`, `tapestry`, `as Halmos`, and `iff` in definitions.
  let docs_report = lint_prose(docs)
  assert_true(docs_report.passed)
  assert_eq(docs_report.error_count, 0)
}

///|
test "halmos_lint: catches HLM-006 subscript soup and monotone cadence warnings" {
  let nested = lint_prose("Consider the nested tensor entry $x_{i_j}$ on the lattice.")
  assert_true(nested.passed) // HLM-006 is WARN, not FAIL
  assert_true(has_rule(nested, "HLM-006"))
  assert_eq(nested.warning_count, 1)

  let dense = lint_prose("Combine $a_1$, $a_2$, and $a_3$ inside one equation.")
  assert_true(dense.passed)
  assert_true(has_rule(dense, "HLM-006"))

  let monotone =
    #|The first verification stage checks every incoming curve point against the short Weierstrass defining equation over the prime base field.
    #|The second verification stage validates every incoming signature scalar against the strict lower half of the prime subgroup order bound.
    #|The third verification stage combines both scalar multiples through the branchless projective addition formula without any field inversion step.
    #|The fourth verification stage projects the resulting curve point back to affine coordinates and reduces its horizontal coordinate modulo order.
    #|The fifth verification stage compares the reduced integer against the signature value and emits a final accept or reject verdict.
  let mono_rep = lint_prose(monotone)
  assert_true(mono_rep.passed)
  assert_true(has_rule(mono_rep, "HLM-006"))
}

///|
test "halmos_lint: HLM-007 SVG diagram label alignment and HTML extraction" {
  let html =
    #|<section class="halmos-exposition">
    #|  <svg><text>KeyUse</text><text>EphemeralK</text><text>orphan_wire</text></svg>
    #|  <p>Two wires enter on the left: the one-use token <code>KeyUse</code> and the public <code>Transcript</code>.</p>
    #|  <p>Inside <code>sign_core</code>, the nonce <code>EphemeralK</code> is consumed once.</p>
    #|</section>
  let ok_rep = lint_prose(
    html,
    is_html=true,
    expected_labels=["KeyUse", "Transcript", "sign_core", "EphemeralK"],
  )
  assert_true(ok_rep.passed)
  assert_eq(ok_rep.error_count, 0)

  // Label present ONLY inside <svg><text>...</text></svg> and absent from <p> prose MUST fail HLM-007!
  let orphan_rep = lint_prose(
    html,
    is_html=true,
    expected_labels=["KeyUse", "orphan_wire"],
  )
  assert_false(orphan_rep.passed)
  assert_true(has_rule(orphan_rep, "HLM-007"))

  // Missing required SVG label fails HLM-007
  let miss_rep = lint_prose(
    html,
    is_html=true,
    expected_labels=["KeyUse", "nonce_journal"],
  )
  assert_false(miss_rep.passed)
  assert_true(has_rule(miss_rep, "HLM-007"))

  // Direct API check_diagram_alignment
  let direct = check_diagram_alignment("Follow KeyUse into sign_core.", [
    "KeyUse", "sign_core", "missing_rail",
  ])
  assert_eq(direct.length(), 1)
  assert_eq(direct[0].rule_id, "HLM-007")
  assert_eq(direct[0].severity, Fail)
  assert_eq(direct[0].excerpt, "missing_rail")
}
