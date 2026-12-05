///|
/// Comprehensive whitebox tests for `hoskinson/silverfire_cat`:
/// - All 8 cross-domain atlas presets + Schnorr forking pullback
/// - Permutation invariance of `semantic_digest` and canonical JSON bytes
/// - All typed `CatError` rejections (`IllegalCopy`, `IllegalDiscard`, `ErasedTag`,
///   `UnlicensedCycle`, `FeedbackOnOneUseWire`, `DaggerForbiddenOnEffect`,
///   `InvalidBilinearDomain`, `CharacteristicMismatch`, `BrokenPathComposition`,
///   `ContradictoryWitness`, `BoundaryViolation`, `StatusMonotonicityViolation`,
///   `UnmarkedDeclassification`, `FunctorEndpointMismatch`, `BindingMismatch`)
/// - SVG hygiene (WAI-ARIA 1.2, namespaced per-figure IDs, embedded `<style>`,
///   Amethyst `!=` non-commuting vs Rose counterfactuals, lock glyphs, state rails)
/// - Custom SMC JSON validator & protocol_vocab bridge.

///|
test "Atlas: all 9 cross-domain presets validate and render accessible Midnight & Vellum SVGs with overlays" {
  let presets = match all_atlas_presets() {
    Ok(ps) => ps
    Err(e) => fail("all_atlas_presets failed: " + e.message())
  }
  assert_eq(presets.length(), 9)

  let expected_ids = [
    "ecdsa-adt-universal",
    "ecdsa-smc-custody",
    "ecdsa-projective-rcb",
    "ecdsa-verify-lows",
    "ecdsa-assurance-lanes",
    "schnorr-sigma-fork",
    "bls-bilinear-pairing",
    "conway-ledger-sts",
    "conway-ratify-functor",
  ]
  for i = 0; i < expected_ids.length(); i = i + 1 {
    let p = presets[i]
    assert_eq(p.id, expected_ids[i])
    assert_true(p.overlays.length() >= 1)

    for theme in [Theme::Midnight, Theme::Vellum] {
      let ns = build_svg_root_id(p.id, theme, "", None, false)
      let svg = render_svg(p.diagram, theme, overlays=p.overlays)
      assert_true(svg.has_prefix("<svg "))
      assert_true(svg.has_suffix("</svg>"))
      assert_true(svg.contains("role=\"img\""))
      assert_true(svg.contains("id=\"" + ns + "-title\""))
      assert_true(svg.contains("id=\"" + ns + "-desc\""))
      assert_true(svg.contains("<style>#" + ns + " "))
      assert_true(svg.contains("data-cat-id=\"" + p.id + "\""))

      // Rendering with active counterfactual overlay includes dashed error Rose card
      let ov = p.overlays[0]
      let svg_cf = render_svg(
        p.diagram,
        theme,
        overlays=p.overlays,
        show_counterfactual_id=Some(ov.id),
      )
      assert_true(svg_cf.contains("data-cat-kind=\"counterfactual\""))
      assert_true(svg_cf.contains(ov.error_witness.code()))
      // Segregated overlay never alters the accepted diagram's semantic digest!
      assert_eq(ov.base_semantic_digest, p.diagram.semantic_digest())
    }

    // Canonical JSON includes silverfire.cat.v1 schema, digest_guarantees, and reading_order_outline
    let j = encode_diagram_json_string(p.diagram, overlays=p.overlays)
    assert_true(j.contains("\"schema\":\"silverfire.cat.v1\""))
    assert_true(j.contains("\"reading_order_outline\":["))
    assert_true(j.contains("\"counterfactual_overlays\":["))
    assert_true(j.contains(p.diagram.semantic_digest().to_hex()))
  }

  // Specific visual soundness assertions:
  // 1. ecdsa-projective-rcb draws evidenced non-commuting != in Amethyst (#B79CFF / #6324C9), NEVER Rose (#FF758F)!
  let rcb = match find_atlas_preset("ecdsa-projective-rcb") {
    Ok(p) => p
    Err(_) => fail("missing ecdsa-projective-rcb")
  }
  let rcb_svg_mid = render_svg(rcb.diagram, Midnight, overlays=rcb.overlays)
  assert_true(rcb_svg_mid.contains("data-cat-kind=\"face-noncommuting\""))
  assert_true(rcb_svg_mid.contains("sf-text-tertiary"))
  assert_true(rcb_svg_mid.contains("#B79CFF"))
  assert_true(!rcb_svg_mid.contains("#FF758F"))

  // 2. bls-bilinear-pairing renders honest Unknown ? face
  let bls = match find_atlas_preset("bls-bilinear-pairing") {
    Ok(p) => p
    Err(_) => fail("missing bls-bilinear-pairing")
  }
  let bls_svg = render_svg(bls.diagram, Midnight)
  assert_true(bls_svg.contains("data-cat-kind=\"face-unknown\""))
  assert_true(bls_svg.contains("(?)"))

  // 3. ecdsa-smc-custody renders Secret lock glyphs and ordered State-Rail Lanes
  let ecdsa_smc = match find_atlas_preset("ecdsa-smc-custody") {
    Ok(p) => p
    Err(_) => fail("missing ecdsa-smc-custody")
  }
  let ecdsa_svg = render_svg(ecdsa_smc.diagram, Midnight)
  assert_true(ecdsa_svg.contains("data-cat-kind=\"secret-lock\""))
  assert_true(ecdsa_svg.contains("data-cat-kind=\"state-rail\""))
  assert_true(ecdsa_svg.contains("stroke-width=\"2.5\""))

  // 4. Companion Schnorr Special Soundness Forking Pullback validates cleanly
  match build_schnorr_forking_pullback() {
    Ok(v) => assert_eq(v.diagram().universals.length(), 1)
    Err(e) => fail("build_schnorr_forking_pullback failed: " + e.message())
  }
}

///|
test "Permutation invariance: reversing cells & wires yields bit-identical semantic_digest and canonical JSON" {
  let schnorr = match find_atlas_preset("schnorr-sigma-fork") {
    Ok(p) => p
    Err(_) => fail("missing schnorr-sigma-fork")
  }
  let orig_sd = match schnorr.diagram {
    String(v) => v
    _ => fail("expected StringDiagram")
  }
  let orig_raw = orig_sd.diagram()
  let rev_cells = orig_raw.cells.rev()
  let rev_wires = orig_raw.wires.rev()
  let permuted : StringDiagram = { ..orig_raw, cells: rev_cells, wires: rev_wires }
  let valid_perm = match validate_string_diagram(permuted) {
    Ok(v) => v
    Err(e) => fail("permuted diagram should validate: " + e.message())
  }
  assert_eq(valid_perm.semantic_digest(), orig_sd.semantic_digest())
  assert_eq(
    encode_diagram_json(String(valid_perm)),
    encode_diagram_json(String(orig_sd)),
  )
  assert_eq(
    render_svg(String(valid_perm), Midnight),
    render_svg(String(orig_sd), Midnight),
  )

  // Also test commutative diagram object/arrow/face permutation invariance
  let rcb = match find_atlas_preset("ecdsa-projective-rcb") {
    Ok(p) => p
    Err(_) => fail("missing ecdsa-projective-rcb")
  }
  let orig_cd = match rcb.diagram {
    Commutative(v) => v
    _ => fail("expected CommutativeDiagram")
  }
  let cd_raw = orig_cd.diagram()
  let perm_cd : CommutativeDiagram = {
    ..cd_raw,
    objects: cd_raw.objects.rev(),
    arrows: cd_raw.arrows.rev(),
    faces: cd_raw.faces.rev(),
  }
  let valid_perm_cd = match validate_commutative_diagram(perm_cd) {
    Ok(v) => v
    Err(e) => fail("permuted commutative diagram failed: " + e.message())
  }
  assert_eq(valid_perm_cd.semantic_digest(), orig_cd.semantic_digest())
  assert_eq(
    encode_diagram_json(Commutative(valid_perm_cd)),
    encode_diagram_json(Commutative(orig_cd)),
  )
}

///|
test "Substructural SMC rejections: IllegalCopy, IllegalDiscard, ErasedTag, UnlicensedCycle, FeedbackOnOneUseWire, DaggerForbiddenOnEffect, UnmarkedDeclassification" {
  let lin_sec = CatPort::make(
    "k",
    Tagged("EphemeralK", [("curve", "secp256k1")]),
    Linear,
    visibility=Secret,
  )
  let aff_pub = CatPort::make("d", Atom("Digest"), Affine, visibility=Public)
  let rel_pub = CatPort::make("r", Atom("Audit"), Relevant, visibility=Public)
  let cart_pub = CatPort::make("m", Atom("Msg"), Cartesian, visibility=Public)

  // 1. IllegalCopy on Linear and Affine
  match validate_string_diagram(copy_spider(lin_sec, id="c1")) {
    Err(IllegalCopy("c1", Linear)) => ()
    _ => fail("expected IllegalCopy on Linear")
  }
  match validate_string_diagram(copy_spider(aff_pub, id="c2")) {
    Err(IllegalCopy("c2", Affine)) => ()
    _ => fail("expected IllegalCopy on Affine")
  }
  // Positive control: CopySpider succeeds on Cartesian and Relevant
  assert_true(validate_string_diagram(copy_spider(cart_pub, id="c3")) is Ok(_))
  assert_true(validate_string_diagram(copy_spider(rel_pub, id="c4")) is Ok(_))

  // 2. IllegalDiscard on Linear and Relevant
  match validate_string_diagram(discard_spider(lin_sec, id="d1")) {
    Err(IllegalDiscard("d1", Linear)) => ()
    _ => fail("expected IllegalDiscard on Linear")
  }
  match validate_string_diagram(discard_spider(rel_pub, id="d2")) {
    Err(IllegalDiscard("d2", Relevant)) => ()
    _ => fail("expected IllegalDiscard on Relevant")
  }
  // Positive control: DiscardSpider succeeds on Affine and Cartesian
  assert_true(validate_string_diagram(discard_spider(aff_pub, id="d3")) is Ok(_))
  assert_true(validate_string_diagram(discard_spider(cart_pub, id="d4")) is Ok(_))

  // 3. ErasedTag when curve tag is dropped or mutated
  let erased_out = CatPort::make("k", Atom("EphemeralK"), Linear, visibility=Secret)
  let bad_tag : StringDiagram = {
    binding: DiagramBinding::standalone("bt", "bt", "bt", "test"),
    doctrine: DiagramDoctrine::substructural_smc(),
    inputs: [lin_sec],
    outputs: [erased_out],
    cells: [],
    wires: [
      {
        id: "w_tag",
        source: BoundaryIn(0),
        sink: BoundaryOut(0),
        ty: lin_sec.ty,
        discipline: Linear,
        visibility: Secret,
        label: "k",
      },
    ],
  }
  match validate_string_diagram(bad_tag) {
    Err(ErasedTag("w_tag", "curve", "secp256k1", "<erased>")) => ()
    _ => fail("expected ErasedTag")
  }

  // 4. UnlicensedCycle without has_feedback
  let cyc_diag : StringDiagram = {
    binding: DiagramBinding::standalone("cyc", "cyc", "cyc", "test"),
    doctrine: DiagramDoctrine::substructural_smc(),
    inputs: [],
    outputs: [],
    cells: [
      {
        id: "a",
        label: "A",
        kind: Morphism("a", []),
        box_class: Pure,
        declassifies: false,
        public_output_deps: [],
        inputs: [cart_pub],
        outputs: [cart_pub],
        evidence: [],
      },
      {
        id: "b",
        label: "B",
        kind: Morphism("b", []),
        box_class: Pure,
        declassifies: false,
        public_output_deps: [],
        inputs: [cart_pub],
        outputs: [cart_pub],
        evidence: [],
      },
    ],
    wires: [
      { id: "w1", source: CellOut("a", 0), sink: CellIn("b", 0), ty: cart_pub.ty, discipline: Cartesian, visibility: Public, label: "x" },
      { id: "w2", source: CellOut("b", 0), sink: CellIn("a", 0), ty: cart_pub.ty, discipline: Cartesian, visibility: Public, label: "y" },
    ],
  }
  match validate_string_diagram(cyc_diag) {
    Err(UnlicensedCycle(_)) => ()
    _ => fail("expected UnlicensedCycle")
  }

  // 5. FeedbackOnOneUseWire: guarded Feedback forbidden on Linear/One wire (succeeds on Cartesian!)
  let bad_fb = feedback_box("fb_lin", "BadFeedback", "retry_guard", "s0", [lin_sec], [lin_sec])
  match validate_string_diagram(bad_fb) {
    Err(FeedbackOnOneUseWire("fb_lin", "k")) => ()
    _ => fail("expected FeedbackOnOneUseWire")
  }
  let ok_fb = feedback_box("fb_cart", "OkFeedback", "retry_guard", "s0", [cart_pub], [cart_pub])
  assert_true(validate_string_diagram(ok_fb) is Ok(_))

  // 6. DaggerForbiddenOnEffect: fails when !has_dagger, on Effectful box, or on Linear/One wire; succeeds on Pure Cartesian with has_dagger=true
  let dag_no_doc = dagger_box(
    "dag1",
    "dag1",
    "op",
    [cart_pub],
    [cart_pub],
    doctrine=DiagramDoctrine::substructural_smc(),
  )
  match validate_string_diagram(dag_no_doc) {
    Err(DaggerForbiddenOnEffect("dag1", _)) => ()
    _ => fail("expected DaggerForbiddenOnEffect when has_dagger=false")
  }
  let dag_eff = dagger_box(
    "dag2",
    "dag2",
    "op",
    [cart_pub],
    [cart_pub],
    box_class=Effectful(["hsm_rail"]),
  )
  match validate_string_diagram(dag_eff) {
    Err(DaggerForbiddenOnEffect("dag2", _)) => ()
    _ => fail("expected DaggerForbiddenOnEffect on Effectful box")
  }
  let dag_lin = dagger_box("dag3", "dag3", "op", [lin_sec], [lin_sec])
  match validate_string_diagram(dag_lin) {
    Err(DaggerForbiddenOnEffect("dag3", _)) => ()
    _ => fail("expected DaggerForbiddenOnEffect on Linear/One wire")
  }
  let dag_ok = dagger_box("dag_ok", "dag_ok", "unitary", [cart_pub], [cart_pub])
  assert_true(validate_string_diagram(dag_ok) is Ok(_))

  // 7. UnmarkedDeclassification: Secret input -> Public output without declassifies=true fails
  let bad_declass = morphism_box(
    "leak_box",
    "Leak",
    "leak",
    [],
    [lin_sec],
    [cart_pub],
    declassifies=false,
  )
  match validate_string_diagram(bad_declass) {
    Err(UnmarkedDeclassification("leak_box")) => ()
    _ => fail("expected UnmarkedDeclassification")
  }
  let ok_declass = morphism_box(
    "sign_box",
    "Sign",
    "sign",
    ["hsm_rail"],
    [lin_sec],
    [cart_pub],
    declassifies=true,
  )
  assert_true(validate_string_diagram(ok_declass) is Ok(_))

  // 8. BoxClass slide & state-rail interchange rules
  assert_true(BoxClass::Pure.slides_through_copy())
  assert_true(BoxClass::Pure.slides_through_discard())
  assert_true(!BoxClass::Causal.slides_through_copy())
  assert_true(BoxClass::Causal.slides_through_discard())
  assert_true(!BoxClass::Effectful(["r1"]).slides_through_copy())
  assert_true(!BoxClass::Effectful(["r1"]).slides_through_discard())
  assert_true(BoxClass::Effectful(["r1"]).interchanges_with(BoxClass::Effectful(["r2"])))
  assert_true(!BoxClass::Effectful(["r1", "r2"]).interchanges_with(BoxClass::Effectful(["r2"])))
}

///|
test "Commutative & Assurance soundness rejections: CharacteristicMismatch, ContradictoryWitness, InvalidBilinearDomain, BrokenPathComposition, BoundaryViolation, StatusMonotonicityViolation" {
  let b = DiagramBinding::standalone("neg", "neg", "neg", "test")
  let ev = make_evidence(SpecClause, "TEST-1", "test", "test")
  let stmt_fc = canonical_commutative_face_statement_digest(
    b.diagram_id,
    CategoryKind::Set.canonical_string(),
    "fc",
    "f=g",
    [canonical_arrow_step_identity("f", "a", Atom("A").canonical_string(), "b", Atom("B").canonical_string(), ArrowKind::Morphism.label(), "f")],
    [canonical_arrow_step_identity("g", "a", Atom("A").canonical_string(), "b", Atom("B").canonical_string(), ArrowKind::Morphism.label(), "g")],
  )
  let stmt_c1 = canonical_assurance_row_statement_digest(b.diagram_id, "C1", "Proved", AssuranceStatus::Proved.label(), EvidenceKind::Lean4.label())
  let stmt_c2 = canonical_assurance_row_statement_digest(b.diagram_id, "C2", "Tested", AssuranceStatus::Tested.label(), EvidenceKind::MultiOracle.label())
  let stmt_c3 = canonical_assurance_row_statement_digest(b.diagram_id, "C3", "Proved2", AssuranceStatus::Proved.label(), EvidenceKind::Lean4.label())
  let rev_hex = b.revision_digest.to_hex()
  let ev_fc = make_verified_receipt(
    Lean4,
    "TEST-FC",
    "fc",
    b.diagram_id,
    b.revision_digest,
    @pv.sha256_utf8("art-fc"),
    stmt_fc,
    "test",
    "verified face fc",
  )
  let ev_c1 = make_verified_receipt(
    Lean4,
    "TEST-C1",
    "C1",
    "t",
    b.revision_digest,
    @pv.sha256_utf8("art-c1"),
    stmt_c1,
    "test",
    "verified C1",
  )
  let ev_c2 = make_verified_receipt(
    MultiOracle,
    "TEST-C2",
    "C2",
    "t",
    b.revision_digest,
    @pv.sha256_utf8("art-c2"),
    stmt_c2,
    "test",
    "verified C2",
  )
  let ev_c3 = make_verified_receipt(
    Lean4,
    "TEST-C3",
    "C3",
    "t",
    b.revision_digest,
    @pv.sha256_utf8("art-c3"),
    stmt_c3,
    "test",
    "verified C3",
  )
  let test_reg = TrustedArtifactRegistry::from_verified_entries([
    { lane: Lean4, claim_id: "fc", target_id: b.diagram_id, source_path: "test", artifact_sha256: @pv.sha256_utf8("art-fc"), statement_digest: stmt_fc.to_hex(), trusted_revision_digest: rev_hex, status_verified: true },
    { lane: Lean4, claim_id: "C1", target_id: "t", source_path: "test", artifact_sha256: @pv.sha256_utf8("art-c1"), statement_digest: stmt_c1.to_hex(), trusted_revision_digest: rev_hex, status_verified: true },
    { lane: MultiOracle, claim_id: "C2", target_id: "t", source_path: "test", artifact_sha256: @pv.sha256_utf8("art-c2"), statement_digest: stmt_c2.to_hex(), trusted_revision_digest: rev_hex, status_verified: true },
    { lane: Lean4, claim_id: "C3", target_id: "t", source_path: "test", artifact_sha256: @pv.sha256_utf8("art-c3"), statement_digest: stmt_c3.to_hex(), trusted_revision_digest: rev_hex, status_verified: true },
  ])

  // 1. CharacteristicMismatch: Homomorphism F_79 -> F_67 MUST fail
  let bad_char : CommutativeDiagram = {
    binding: b,
    category: Field,
    objects: [
      { id: "fp", label: "F_79", ty: FieldPrime("79"), grid_col: 0, grid_row: 0 },
      { id: "fn", label: "F_67", ty: FieldPrime("67"), grid_col: 1, grid_row: 0 },
    ],
    arrows: [
      { id: "h", source_id: "fp", target_id: "fn", label: "hom", kind: Homomorphism, evidence: [] },
    ],
    faces: [],
    universals: [],
  }
  match validate_commutative_diagram(bad_char) {
    Err(CharacteristicMismatch("h", "79", "67")) => ()
    _ => fail("expected CharacteristicMismatch")
  }

  // 2. ContradictoryWitness: Commutes and NonCommuting on same parallel paths MUST fail
  let bad_contra : CommutativeDiagram = {
    binding: b,
    category: Set,
    objects: [
      { id: "a", label: "A", ty: Atom("A"), grid_col: 0, grid_row: 0 },
      { id: "b", label: "B", ty: Atom("B"), grid_col: 1, grid_row: 0 },
    ],
    arrows: [
      { id: "f", source_id: "a", target_id: "b", label: "f", kind: Morphism, evidence: [] },
      { id: "g", source_id: "a", target_id: "b", label: "g", kind: Morphism, evidence: [] },
    ],
    faces: [
      { id: "fc", label: "f=g", left_path: ["f"], right_path: ["g"], status: Commutes(ev_fc) },
      {
        id: "fnc",
        label: "f!=g",
        left_path: ["g"],
        right_path: ["f"],
        status: NonCommuting({ counterexample_summary: "x=0", evidence: ev }),
      },
    ],
    universals: [],
  }
  match validate_commutative_diagram(bad_contra, registry=test_reg) {
    Err(ContradictoryWitness("fc", "fnc")) => ()
    _ => fail("expected ContradictoryWitness")
  }

  // 3. InvalidBilinearDomain: BilinearMap on Product in Grp fails; succeeds on MultiDomain in Ab
  let bad_bilin : CommutativeDiagram = {
    binding: b,
    category: Grp,
    objects: [
      { id: "p", label: "G1 x G2", ty: Product([Atom("G1"), Atom("G2")]), grid_col: 0, grid_row: 0 },
      { id: "gt", label: "GT", ty: Atom("GT"), grid_col: 1, grid_row: 0 },
    ],
    arrows: [
      { id: "e", source_id: "p", target_id: "gt", label: "e", kind: BilinearMap, evidence: [] },
    ],
    faces: [],
    universals: [],
  }
  match validate_commutative_diagram(bad_bilin) {
    Err(InvalidBilinearDomain("e", _)) => ()
    _ => fail("expected InvalidBilinearDomain")
  }
  let ok_multi_bilin : CommutativeDiagram = {
    binding: b,
    category: Ab,
    objects: [
      { id: "m", label: "(G1, G2)", ty: MultiDomain([Atom("G1"), Atom("G2")]), grid_col: 0, grid_row: 0 },
      { id: "gt", label: "GT", ty: Atom("GT"), grid_col: 1, grid_row: 0 },
    ],
    arrows: [
      { id: "e", source_id: "m", target_id: "gt", label: "e", kind: BilinearMap, evidence: [] },
    ],
    faces: [],
    universals: [],
  }
  assert_true(validate_commutative_diagram(ok_multi_bilin) is Ok(_))

  // 4. BrokenPathComposition
  let bad_path : CommutativeDiagram = {
    binding: b,
    category: Set,
    objects: [
      { id: "a", label: "A", ty: Atom("A"), grid_col: 0, grid_row: 0 },
      { id: "b", label: "B", ty: Atom("B"), grid_col: 1, grid_row: 0 },
      { id: "c", label: "C", ty: Atom("C"), grid_col: 2, grid_row: 0 },
    ],
    arrows: [
      { id: "f", source_id: "a", target_id: "b", label: "f", kind: Morphism, evidence: [] },
      { id: "g", source_id: "a", target_id: "c", label: "g", kind: Morphism, evidence: [] },
    ],
    faces: [
      { id: "bad", label: "broken", left_path: ["f", "g"], right_path: ["g"], status: Commutes(ev) },
    ],
    universals: [],
  }
  match validate_commutative_diagram(bad_path) {
    Err(BrokenPathComposition("bad", _)) => ()
    _ => fail("expected BrokenPathComposition")
  }

  // 5. BoundaryViolation AND StatusMonotonicityViolation in Monotone Poset Assurance Functor
  let base_assur : AssuranceDiagram = {
    binding: b,
    lanes: [(Lean4, "Lean4"), (MultiOracle, "Oracle")],
    rows: [
      { id: "r_proved", claim_id: "C1", target_id: "t", label: "Proved", disposition: PrimaryLane(Lean4), evidence: [ev_c1] },
      { id: "r_proved2", claim_id: "C3", target_id: "t", label: "Proved2", disposition: PrimaryLane(Lean4), evidence: [ev_c3] },
      { id: "r_tested", claim_id: "C2", target_id: "t", label: "Tested", disposition: PrimaryLane(MultiOracle), evidence: [ev_c2] },
      { id: "r_assump", claim_id: "A1", target_id: "t", label: "ECDLP", disposition: NonUpgradableBoundary("hardness"), evidence: [] },
      { id: "r_unsup", claim_id: "U1", target_id: "wasm", label: "WasmSign", disposition: UnsupportedTarget("native-only"), evidence: [] },
    ],
    entailments: [],
    dependencies: [],
  }
  // BoundaryViolation on crossing NonUpgradableBoundary
  let cross_assur : AssuranceDiagram = {
    ..base_assur,
    entailments: [
      { id: "e_cross", from_row_id: "r_assump", to_lane_or_row_id: "lane:Lean4", label: "bad", attempts_proof_crossing: true },
    ],
  }
  match validate_assurance_diagram(cross_assur, registry=test_reg) {
    Err(BoundaryViolation("e_cross", "r_assump")) => ()
    _ => fail("expected BoundaryViolation")
  }
  // StatusMonotonicityViolation: Proved cannot depend on Tested or Unsupported; Tested cannot depend on Proved
  let bad_mono1 : AssuranceDiagram = {
    ..base_assur,
    dependencies: [
      { id: "d_mono1", premise_row_ids: ["r_tested"], conclusion_row_id: "r_proved", label: "illegal upgrade" },
    ],
  }
  match validate_assurance_diagram(bad_mono1, registry=test_reg) {
    Err(StatusMonotonicityViolation("d_mono1", "Proved", "Tested")) => ()
    _ => fail("expected StatusMonotonicityViolation (Proved !<= Tested)")
  }
  let bad_mono2 : AssuranceDiagram = {
    ..base_assur,
    dependencies: [
      { id: "d_mono2", premise_row_ids: ["r_proved", "r_unsup"], conclusion_row_id: "r_tested", label: "illegal upgrade from Unsupported" },
    ],
  }
  match validate_assurance_diagram(bad_mono2, registry=test_reg) {
    Err(StatusMonotonicityViolation("d_mono2", "Tested", "Unsupported")) => ()
    _ => fail("expected StatusMonotonicityViolation (Tested !<= Unsupported)")
  }
  // Positive control: same-lane Proved <= meet(Proved, Proved) = Proved passes!
  let ok_mono : AssuranceDiagram = {
    ..base_assur,
    dependencies: [
      { id: "d_ok", premise_row_ids: ["r_proved", "r_proved2"], conclusion_row_id: "r_proved", label: "monotone" },
    ],
  }
  assert_true(validate_assurance_diagram(ok_mono, registry=test_reg) is Ok(_))
}

///|
test "Custom SMC JSON parser/validator and protocol_vocab bridge path reconstruction" {
  // 1. Valid custom SMC JSON succeeds and renders both themes
  let good_json = "{\"id\":\"demo-smc\",\"title\":\"Demo\",\"inputs\":[{\"name\":\"x\",\"type\":\"Msg\",\"discipline\":\"Cartesian\"}],\"outputs\":[{\"name\":\"y\",\"type\":\"Hash\",\"discipline\":\"Cartesian\"}],\"cells\":[{\"id\":\"h\",\"label\":\"SHA256\",\"kind\":\"Morphism\",\"op\":\"sha256\",\"inputs\":[{\"name\":\"x\",\"type\":\"Msg\",\"discipline\":\"Cartesian\"}],\"outputs\":[{\"name\":\"y\",\"type\":\"Hash\",\"discipline\":\"Cartesian\"}]}],\"wires\":[{\"id\":\"w0\",\"source\":{\"kind\":\"BoundaryIn\",\"port\":0},\"sink\":{\"kind\":\"CellIn\",\"cell\":\"h\",\"port\":0},\"type\":\"Msg\",\"discipline\":\"Cartesian\"},{\"id\":\"w1\",\"source\":{\"kind\":\"CellOut\",\"cell\":\"h\",\"port\":0},\"sink\":{\"kind\":\"BoundaryOut\",\"port\":0},\"type\":\"Hash\",\"discipline\":\"Cartesian\"}]}"
  let good_res = validate_custom_smc(good_json)
  assert_true(good_res.contains("\"ok\":true"))
  assert_true(good_res.contains("\\u003csvg "))
  assert_true(!good_res.contains("<svg "))

  // 2. Custom SMC JSON attempting CopySpider on Linear Secret wire fails with IllegalCopy
  let bad_json = "{\"id\":\"bad-copy\",\"inputs\":[{\"name\":\"k\",\"type\":\"Nonce\",\"discipline\":\"Linear\",\"visibility\":\"Secret\"}],\"outputs\":[{\"name\":\"k1\",\"type\":\"Nonce\",\"discipline\":\"Linear\",\"visibility\":\"Secret\"},{\"name\":\"k2\",\"type\":\"Nonce\",\"discipline\":\"Linear\",\"visibility\":\"Secret\"}],\"cells\":[{\"id\":\"cp\",\"label\":\"Delta\",\"kind\":\"CopySpider\",\"inputs\":[{\"name\":\"k\",\"type\":\"Nonce\",\"discipline\":\"Linear\",\"visibility\":\"Secret\"}],\"outputs\":[{\"name\":\"k1\",\"type\":\"Nonce\",\"discipline\":\"Linear\",\"visibility\":\"Secret\"},{\"name\":\"k2\",\"type\":\"Nonce\",\"discipline\":\"Linear\",\"visibility\":\"Secret\"}]}],\"wires\":[{\"id\":\"w0\",\"source\":{\"kind\":\"BoundaryIn\",\"port\":0},\"sink\":{\"kind\":\"CellIn\",\"cell\":\"cp\",\"port\":0},\"type\":\"Nonce\",\"discipline\":\"Linear\",\"visibility\":\"Secret\"},{\"id\":\"w1\",\"source\":{\"kind\":\"CellOut\",\"cell\":\"cp\",\"port\":0},\"sink\":{\"kind\":\"BoundaryOut\",\"port\":0},\"type\":\"Nonce\",\"discipline\":\"Linear\",\"visibility\":\"Secret\"},{\"id\":\"w2\",\"source\":{\"kind\":\"CellOut\",\"cell\":\"cp\",\"port\":1},\"sink\":{\"kind\":\"BoundaryOut\",\"port\":1},\"type\":\"Nonce\",\"discipline\":\"Linear\",\"visibility\":\"Secret\"}]}"
  let bad_res = validate_custom_smc(bad_json)
  assert_true(bad_res.contains("\"ok\":false"))
  assert_true(bad_res.contains("\"error_code\":\"IllegalCopy\""))

  // 3. Protocol vocab bridge reconstructs 8-stage ECDSA prehashed pipeline even without explicit term!
  let (pre_prof, pre_reg) = try {
    @pv.build_ecdsa_signing_profile(@pv.EcdsaCurve::P256, allow_prehashed=true)
  } catch {
    _ => fail("failed to build P256 prehashed profile")
  }
  let pre_checked = try {
    @pv.elaborate(
      "ecdsa-p256-prehashed",
      @pv.ecdsa_prehashed_signing_protocol_term(),
      pre_prof,
      pre_reg,
    )
  } catch {
    _ => fail("failed to elaborate P256 prehashed")
  }
  match
    string_diagram_from_checked(
      pre_checked,
      pre_prof,
      pre_reg,
      visibility_policy=BridgeVisibilityPolicy::ecdsa_signing(@pv.EcdsaCurve::P256),
    ) {
    Ok(v) => {
      assert_eq(v.diagram().cells.length(), 8)
      assert_eq(v.diagram().inputs.length(), 3)
      assert_eq(v.diagram().outputs.length(), 1)
    }
    Err(e) => fail("bridge failed on P256 prehashed: " + e.message())
  }

  // 4. Bridge rejects drifted profile/registry digest (`BindingMismatch`)
  let (other_prof, other_reg) = try {
    @pv.build_ecdsa_signing_profile(@pv.EcdsaCurve::Secp256k1)
  } catch {
    _ => fail("failed to build secp256k1 profile")
  }
  match string_diagram_from_checked(pre_checked, other_prof, other_reg) {
    Err(BindingMismatch(_)) => ()
    _ => fail("expected BindingMismatch on mismatched profile/registry")
  }
}

///|
test "E5 semantic OneUse check: every ECDSA signing port carrying ephemeral_k/EphemeralK and custody authorities MUST be OneUse" {
  for curve in [@pv.EcdsaCurve::Secp256k1, @pv.EcdsaCurve::P256] {
    let ports = @pv.ecdsa_signing_ports(curve)
    // 1. Direct protocol_vocab port use_policy assertions (kills 06 M3 directly!)
    assert_eq(ports.ephemeral_k.use_policy, @pv.UsePolicy::OneUse)
    assert_eq(ports.nonce_reservation.use_policy, @pv.UsePolicy::OneUse)
    assert_eq(ports.key_use.use_policy, @pv.UsePolicy::OneUse)
    assert_eq(ports.prehashed_cap.use_policy, @pv.UsePolicy::OneUse)
    assert_eq(ports.pending_record.use_policy, @pv.UsePolicy::OneUse)
    assert_eq(ports.record_receipt.use_policy, @pv.UsePolicy::OneUse)

    // 2. Lift BOTH ordinary and prehashed ECDSA signing diagrams and verify
    //    every lifted port/wire carrying EphemeralK is Linear + OneUse + Secret!
    for prehashed in [false, true] {
      let (prof, reg) = try {
        @pv.build_ecdsa_signing_profile(curve, allow_prehashed=prehashed)
      } catch {
        _ => fail("E5: failed to build ECDSA signing profile")
      }
      let term = if prehashed {
        @pv.ecdsa_prehashed_signing_protocol_term()
      } else {
        @pv.ecdsa_signing_protocol_term()
      }
      let checked = try {
        @pv.elaborate("e5-oneuse-" + curve.curve_id(), term, prof, reg)
      } catch {
        _ => fail("E5: failed to elaborate ECDSA signing term")
      }
      let lifted = match
        string_diagram_from_checked(
          checked,
          prof,
          reg,
          term=Some(term),
          visibility_policy=BridgeVisibilityPolicy::ecdsa_signing(curve),
        ) {
        Ok(v) => v
        Err(e) => fail("E5: failed to lift ECDSA diagram: " + e.message())
      }
      let d = lifted.diagram()
      let mut found_ephemeral_port = false
      let mut found_ephemeral_wire = false
      for cell in d.cells {
        for p in cell.inputs {
          if p.ty.canonical_string().contains("EphemeralK") {
            found_ephemeral_port = true
            assert_eq(p.discipline, WireDiscipline::Linear)
            assert_eq(p.multiplicity, Multiplicity::One)
            assert_eq(p.visibility, Visibility::Secret)
          }
        }
        for p in cell.outputs {
          if p.ty.canonical_string().contains("EphemeralK") {
            found_ephemeral_port = true
            assert_eq(p.discipline, WireDiscipline::Linear)
            assert_eq(p.multiplicity, Multiplicity::One)
            assert_eq(p.visibility, Visibility::Secret)
          }
        }
      }
      for w in d.wires {
        if w.ty.canonical_string().contains("EphemeralK") {
          found_ephemeral_wire = true
          assert_eq(w.discipline, WireDiscipline::Linear)
          assert_eq(w.visibility, Visibility::Secret)
        }
      }
      assert_true(found_ephemeral_port)
      assert_true(found_ephemeral_wire)
    }
  }
}

///|
test "E5 semantic IllegalCopy check: duplicating lifted EphemeralK wire in actual ECDSA signing diagram returns Err(IllegalCopy)" {
  for curve in [@pv.EcdsaCurve::Secp256k1, @pv.EcdsaCurve::P256] {
    let (prof, reg) = try {
      @pv.build_ecdsa_signing_profile(curve)
    } catch {
      _ => fail("E5: failed to build ECDSA signing profile")
    }
    let term = @pv.ecdsa_signing_protocol_term()
    let checked = try {
      @pv.elaborate("e5-illegal-copy-" + curve.curve_id(), term, prof, reg)
    } catch {
      _ => fail("E5: failed to elaborate ECDSA term")
    }
    let lifted = match
      string_diagram_from_checked(
        checked,
        prof,
        reg,
        term=Some(term),
        visibility_policy=BridgeVisibilityPolicy::ecdsa_signing(curve),
      ) {
      Ok(v) => v
      Err(e) => fail("E5: failed to lift ECDSA diagram: " + e.message())
    }
    let orig = lifted.diagram()

    // Find the actual lifted EphemeralK wire (derive_k -> sign_core) and its port
    let mut k_wire_idx = -1
    for i = 0; i < orig.wires.length(); i = i + 1 {
      if orig.wires[i].ty.canonical_string().contains("EphemeralK") {
        k_wire_idx = i
        break
      }
    }
    assert_true(k_wire_idx >= 0)
    let k_wire = orig.wires[k_wire_idx]
    let k_port : CatPort = {
      name: "ephemeral_k",
      ty: k_wire.ty.deep_clone(),
      discipline: k_wire.discipline,
      multiplicity: k_wire.discipline.default_multiplicity(),
      visibility: k_wire.visibility,
    }

    // 1. Standalone copy_spider on the lifted EphemeralK port MUST return Err(IllegalCopy(_, Linear))
    match validate_string_diagram(copy_spider(k_port, id="dup_lifted_k")) {
      Err(IllegalCopy("dup_lifted_k", Linear)) => ()
      Err(e) =>
        fail(
          "E5: expected IllegalCopy(dup_lifted_k, Linear), got " +
          e.code() +
          ": " +
          e.message(),
        )
      Ok(_) =>
        fail(
          "E5: duplicating lifted EphemeralK port MUST fail with IllegalCopy",
        )
    }

    // 2. Splice a CopySpider directly onto the EphemeralK wire inside the ACTUAL
    //    8-stage ECDSA signing diagram and verify validate_string_diagram returns Err(IllegalCopy)!
    let mut_cells = orig.cells.map(fn(c) { c.deep_clone() })
    let mut_outputs = orig.outputs.map(fn(o) { o.deep_clone() })
    let leak_out_idx = mut_outputs.length()
    mut_outputs.push({ ..k_port.deep_clone(), name: "leaked_k_copy" })
    let copy_cell : StringCell = {
      id: "illegal_dup_ephemeral_k",
      label: "Delta(k)",
      kind: CopySpider,
      box_class: Pure,
      declassifies: false,
      public_output_deps: [],
      inputs: [k_port.deep_clone()],
      outputs: [k_port.deep_clone(), k_port.deep_clone()],
      evidence: [],
    }
    mut_cells.push(copy_cell)
    let mut_wires : Array[StringWire] = []
    for i = 0; i < orig.wires.length(); i = i + 1 {
      if i == k_wire_idx {
        mut_wires.push({
          id: k_wire.id + "_to_copy",
          source: k_wire.source,
          sink: CellIn("illegal_dup_ephemeral_k", 0),
          ty: k_wire.ty.deep_clone(),
          discipline: k_wire.discipline,
          visibility: k_wire.visibility,
          label: k_wire.label,
        })
        mut_wires.push({
          id: k_wire.id + "_copy0_to_sign",
          source: CellOut("illegal_dup_ephemeral_k", 0),
          sink: k_wire.sink,
          ty: k_wire.ty.deep_clone(),
          discipline: k_wire.discipline,
          visibility: k_wire.visibility,
          label: k_wire.label,
        })
        mut_wires.push({
          id: k_wire.id + "_copy1_leak",
          source: CellOut("illegal_dup_ephemeral_k", 1),
          sink: BoundaryOut(leak_out_idx),
          ty: k_wire.ty.deep_clone(),
          discipline: k_wire.discipline,
          visibility: k_wire.visibility,
          label: "leaked_k",
        })
      } else {
        mut_wires.push(orig.wires[i].deep_clone())
      }
    }
    let spliced_ecdsa : StringDiagram = {
      ..orig,
      outputs: mut_outputs,
      cells: mut_cells,
      wires: mut_wires,
    }
    match validate_string_diagram(spliced_ecdsa) {
      Err(IllegalCopy("illegal_dup_ephemeral_k", Linear)) => ()
      Err(e) =>
        fail(
          "E5: expected spliced ECDSA diagram to fail IllegalCopy(illegal_dup_ephemeral_k, Linear), got " +
          e.code() +
          ": " +
          e.message(),
        )
      Ok(_) =>
        fail(
          "E5: spliced CopySpider on EphemeralK wire in ECDSA signing diagram MUST fail IllegalCopy",
        )
    }
  }
}

///|
test "B3 vocab alignment: canonical EcdsaProfile IDs and SignStep replay validator accept clean traces and refute omitted/reordered/cross-curve faults" {
  // 1. Canonical default profile IDs match libs/crypto_ecdsa/verify.mbt 1:1
  assert_eq(@pv.EcdsaCurve::Secp256k1.default_profile_id(), "Secp256k1Cip49")
  assert_eq(@pv.EcdsaCurve::P256.default_profile_id(), "P256FipsCustody")
  assert_true(
    @pv.EcdsaCurve::Secp256k1.is_custody_signing_profile_id("Secp256k1Cip49"),
  )
  assert_true(
    @pv.EcdsaCurve::Secp256k1.is_custody_signing_profile_id("Secp256k1BitcoinDer"),
  )
  assert_true(
    !@pv.EcdsaCurve::Secp256k1.is_custody_signing_profile_id("Rfc6979RawTeachingSecp256k1"),
  )
  assert_true(
    !@pv.EcdsaCurve::Secp256k1.is_custody_signing_profile_id("P256FipsCustody"),
  )
  assert_eq(
    @pv.EcdsaCurve::from_profile_id("P256FipsCustody"),
    Some(@pv.EcdsaCurve::P256),
  )

  let q_hex = "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798"
  let digest_hex = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"

  // 2. Clean 8-step transcript signing trace accepted on Secp256k1 & P256
  let clean_transcript_steps : Array[@pv.SignStep] = [
    Authorize,
    BindTranscript,
    Reserve,
    DeriveK,
    SignCore,
    SelfVerify,
    Record,
    Release,
  ]
  match
    @pv.validate_ecdsa_sign_steps(
      @pv.EcdsaCurve::Secp256k1,
      "Secp256k1Cip49",
      "pk-b3-1",
      1L,
      q_hex,
      "tx-payload",
      clean_transcript_steps,
    ) {
    Ok(st) => assert_eq(st.get("phase"), Some(@pv.SemValue::VStr("released")))
    Err(msg) => fail("B3 clean transcript trace failed: " + msg)
  }

  // 3. Clean 8-step prehashed signing trace accepted on P256
  let clean_prehashed_steps : Array[@pv.SignStep] = [
    AuthorizePrehashed,
    BindPrehashedDigest,
    Reserve,
    DeriveK,
    SignCore,
    SelfVerify,
    Record,
    Release,
  ]
  match
    @pv.validate_ecdsa_sign_steps(
      @pv.EcdsaCurve::P256,
      "P256FipsCustody",
      "pk-b3-p256",
      1L,
      q_hex,
      digest_hex,
      clean_prehashed_steps,
      prehashed=true,
    ) {
    Ok(st) => assert_eq(st.get("phase"), Some(@pv.SemValue::VStr("released")))
    Err(msg) => fail("B3 clean prehashed trace failed: " + msg)
  }

  // 4. Negative controls: omitting SelfVerify (06 M1), omitting Record (06 M2),
  //    swapping Release/Record (06 M5), and cross-curve profile ID MUST all fail!
  let m1_skip_self_verify : Array[@pv.SignStep] = [
    Authorize, BindTranscript, Reserve, DeriveK, SignCore, Record, Release,
  ]
  assert_true(
    @pv.validate_ecdsa_sign_steps(
      @pv.EcdsaCurve::Secp256k1,
      "Secp256k1Cip49",
      "pk-b3-1",
      1L,
      q_hex,
      "tx-payload",
      m1_skip_self_verify,
    )
    is Err(_),
  )
  let m2_skip_record : Array[@pv.SignStep] = [
    Authorize, BindTranscript, Reserve, DeriveK, SignCore, SelfVerify, Release,
  ]
  assert_true(
    @pv.validate_ecdsa_sign_steps(
      @pv.EcdsaCurve::Secp256k1,
      "Secp256k1Cip49",
      "pk-b3-1",
      1L,
      q_hex,
      "tx-payload",
      m2_skip_record,
    )
    is Err(_),
  )
  let m5_release_before_record : Array[@pv.SignStep] = [
    Authorize, BindTranscript, Reserve, DeriveK, SignCore, SelfVerify, Release, Record,
  ]
  assert_true(
    @pv.validate_ecdsa_sign_steps(
      @pv.EcdsaCurve::Secp256k1,
      "Secp256k1Cip49",
      "pk-b3-1",
      1L,
      q_hex,
      "tx-payload",
      m5_release_before_record,
    )
    is Err(_),
  )
  assert_true(
    @pv.validate_ecdsa_sign_steps(
      @pv.EcdsaCurve::Secp256k1,
      "P256FipsCustody",
      "pk-b3-1",
      1L,
      q_hex,
      "tx-payload",
      clean_transcript_steps,
    )
    is Err(_),
  )
}
