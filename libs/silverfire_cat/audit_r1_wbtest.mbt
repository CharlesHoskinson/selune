///|
/// Round-1 Bounded-Audit Closure Test Suite (`SF-CAT-01`..`SF-CAT-22` + Audit unique roots
/// + Part B width-budgeted dual-mode HTML reflow invariants).

///|
fn mk_v_receipt(
  kind : EvidenceKind,
  id : String,
  claim : String,
  target : String,
  b : DiagramBinding,
  stmt : @ct.Digest32,
) -> (EvidenceRef, PinnedArtifactEntry) {
  let art = @pv.sha256_utf8("art|" + kind.label() + "|" + id + "|" + claim + "|" + target + "|" + stmt.to_hex())
  let ev = make_verified_receipt(
    kind,
    id,
    claim,
    target,
    b.revision_digest,
    art,
    stmt,
    "test-suite",
    "verified receipt " + id,
  )
  let ent : PinnedArtifactEntry = {
    lane: kind,
    claim_id: claim,
    target_id: target,
    source_path: "test-suite",
    artifact_sha256: art,
    statement_digest: stmt.to_hex(),
    trusted_revision_digest: b.revision_digest.to_hex(),
    status_verified: true,
  }
  (ev, ent)
}

///|
test "SF-CAT-01: deep-clone immutability across all 4 validated wrappers" {
  // 1. StringDiagram: mutate raw input arrays AND returned .diagram() nested arrays
  let tags_in : Array[(String, String)] = [("curve", "secp256k1")]
  let rails_in : Array[String] = ["rail_a"]
  let p_sec = CatPort::make("k", Tagged("Key", tags_in), Linear, visibility=Secret)
  let p_pub = CatPort::make("sig", Atom("Sig"), Cartesian, visibility=Public)
  let raw_sd = morphism_box(
    "sign",
    "Sign",
    "op.sign",
    rails_in,
    [p_sec],
    [p_pub],
    box_class=Some(Effectful(rails_in)),
    declassifies=true,
  )
  let vs = match validate_string_diagram(raw_sd) {
    Ok(v) => v
    Err(e) => fail("SF-CAT-01 string setup failed: " + e.message())
  }
  let orig_digest = vs.semantic_digest()
  let orig_json = encode_diagram_json_string(String(vs))
  let orig_svg = render_svg(String(vs), Midnight)

  // Mutate caller's original nested arrays AND returned .diagram() nested arrays
  tags_in.push(("tamper", "bad"))
  rails_in.push("rail_injected")
  raw_sd.cells.clear()
  raw_sd.wires.clear()
  let leak_sd = vs.diagram()
  leak_sd.cells.clear()
  leak_sd.inputs.clear()
  match vs.diagram().cells[0].box_class {
    Effectful(rs) => rs.push("mutated_after_getter")
    _ => fail("expected Effectful")
  }
  assert_eq(vs.semantic_digest(), orig_digest)
  assert_eq(vs.diagram().cells.length(), 1)
  assert_eq(vs.diagram().cells[0].box_class.rails(), ["rail_a"])
  assert_eq(encode_diagram_json_string(String(vs)), orig_json)
  assert_eq(render_svg(String(vs), Midnight), orig_svg)

  // 2. CommutativeDiagram: mutate caller input & getter arrays
  let b = DiagramBinding::standalone("imm-cd", "imm", "imm", "test")
  let stmt_f1 = canonical_commutative_face_statement_digest(
    b.diagram_id,
    CategoryKind::Set.canonical_string(),
    "f1",
    "f=g",
    [canonical_arrow_step_identity("f", "a", Atom("A").canonical_string(), "b", Atom("B").canonical_string(), ArrowKind::Morphism.label(), "f")],
    [canonical_arrow_step_identity("g", "a", Atom("A").canonical_string(), "b", Atom("B").canonical_string(), ArrowKind::Morphism.label(), "g")],
  )
  let (ev_f, ent_f) = mk_v_receipt(Lean4, "EV-F", "f1", b.diagram_id, b, stmt_f1)
  let reg_f = TrustedArtifactRegistry::from_verified_entries([ent_f])
  let lp = ["f"]
  let rp = ["g"]
  let raw_cd : CommutativeDiagram = {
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
    faces: [{ id: "f1", label: "f=g", left_path: lp, right_path: rp, status: Commutes(ev_f) }],
    universals: [],
  }
  let vc = match validate_commutative_diagram(raw_cd, registry=reg_f) {
    Ok(v) => v
    Err(e) => fail("SF-CAT-01 comm setup failed: " + e.message())
  }
  let cd_json = encode_diagram_json_string(Commutative(vc))
  lp.push("tamper")
  raw_cd.objects.clear()
  vc.diagram().faces[0].left_path.push("mutated")
  assert_eq(vc.diagram().faces[0].left_path, ["f"])
  assert_eq(encode_diagram_json_string(Commutative(vc)), cd_json)

  // 3. FunctorDiagram & AssuranceDiagram: mutate returned getter arrays
  let f_preset = match find_atlas_preset("conway-ratify-functor") {
    Ok(p) => p
    Err(_) => fail("missing conway-ratify-functor")
  }
  let vf = match f_preset.diagram {
    Functor(v) => v
    _ => fail("expected Functor")
  }
  let vf_json = encode_diagram_json_string(Functor(vf))
  vf.diagram().source_objects.clear()
  vf.diagram().nat_trans[0].squares.clear()
  assert_eq(vf.diagram().source_objects.length(), 3)
  assert_eq(vf.diagram().nat_trans[0].squares.length(), 2)
  assert_eq(encode_diagram_json_string(Functor(vf)), vf_json)

  let a_preset = match find_atlas_preset("ecdsa-assurance-lanes") {
    Ok(p) => p
    Err(_) => fail("missing ecdsa-assurance-lanes")
  }
  let va = match a_preset.diagram {
    Assurance(v) => v
    _ => fail("expected Assurance")
  }
  let va_json = encode_diagram_json_string(Assurance(va))
  va.diagram().rows.clear()
  va.diagram().lanes.clear()
  assert_eq(va.diagram().rows.length(), 7)
  assert_eq(va.diagram().lanes.length(), 5)
  assert_eq(encode_diagram_json_string(Assurance(va)), va_json)
}

///|
test "SF-CAT-02 & SF-CAT-03 & Audit SF-CAT-01: mixed Secret/Public confidentiality, port multiplicity, and Swap/Identity strict equality" {
  let k_sec = CatPort::make("k", Atom("Key"), Linear, visibility=Secret)
  let m_pub = CatPort::make("m", Atom("Msg"), Cartesian, visibility=Public)
  let sig_pub = CatPort::make("sig", Atom("Sig"), Cartesian, visibility=Public)
  let b = DiagramBinding::standalone("conf", "conf", "conf", "test")

  // SF-CAT-02a: Secret + Public inputs -> Public output without declassifies or public_output_deps MUST FAIL!
  let leak_mixed_in = morphism_box(
    "leak_in",
    "LeakIn",
    "op.leak",
    [],
    [k_sec, m_pub],
    [sig_pub],
    declassifies=false,
  )
  match validate_string_diagram(leak_mixed_in) {
    Err(UnmarkedDeclassification("leak_in")) => ()
    _ => fail("SF-CAT-02: mixed Secret+Public inputs -> Public output must fail UnmarkedDeclassification")
  }

  // SF-CAT-02b: Secret input -> Secret + Public outputs without declassifies MUST FAIL!
  let leak_mixed_out = morphism_box(
    "leak_out",
    "LeakOut",
    "op.leak",
    [],
    [k_sec],
    [k_sec, sig_pub],
    declassifies=false,
  )
  match validate_string_diagram(leak_mixed_out) {
    Err(UnmarkedDeclassification("leak_out")) => ()
    _ => fail("SF-CAT-02: Secret input -> Secret+Public outputs must fail UnmarkedDeclassification")
  }

  // SF-CAT-02c: Checked public_output_deps pointing ONLY to Public input passes; pointing to Secret input fails!
  let ok_pass_through : StringDiagram = {
    binding: b,
    doctrine: DiagramDoctrine::substructural_smc(),
    inputs: [k_sec, m_pub],
    outputs: [k_sec, sig_pub],
    cells: [
      {
        id: "tag_pub",
        label: "TagPub",
        kind: Morphism("op.tag", []),
        box_class: Pure,
        declassifies: false,
        public_output_deps: [(1, [1])],
        inputs: [k_sec, m_pub],
        outputs: [k_sec, sig_pub],
        evidence: [],
      },
    ],
    wires: [
      { id: "w0", source: BoundaryIn(0), sink: CellIn("tag_pub", 0), ty: k_sec.ty, discipline: Linear, visibility: Secret, label: "k" },
      { id: "w1", source: BoundaryIn(1), sink: CellIn("tag_pub", 1), ty: m_pub.ty, discipline: Cartesian, visibility: Public, label: "m" },
      { id: "w2", source: CellOut("tag_pub", 0), sink: BoundaryOut(0), ty: k_sec.ty, discipline: Linear, visibility: Secret, label: "k" },
      { id: "w3", source: CellOut("tag_pub", 1), sink: BoundaryOut(1), ty: sig_pub.ty, discipline: Cartesian, visibility: Public, label: "sig" },
    ],
  }
  assert_true(validate_string_diagram(ok_pass_through) is Ok(_))

  let bad_pass_through : StringDiagram = {
    ..ok_pass_through,
    cells: [{ ..ok_pass_through.cells[0], public_output_deps: [(1, [0, 1])] }],
  }
  match validate_string_diagram(bad_pass_through) {
    Err(UnmarkedDeclassification("tag_pub")) => ()
    _ => fail("SF-CAT-02: public_output_deps naming Secret input 0 must fail UnmarkedDeclassification")
  }

  // SF-CAT-02d: Legitimate Swap(Secret, Public) passes!
  assert_true(validate_string_diagram(swap_box(k_sec, m_pub, id="sw_ok")) is Ok(_))

  // Audit SF-CAT-01: Swap laundering [Linear Secret, Cartesian Public] -> [Cartesian Public, Cartesian Public] MUST FAIL!
  let k_laundered : CatPort = { ..k_sec, discipline: Cartesian, multiplicity: Many, visibility: Public }
  let bad_swap : StringDiagram = {
    binding: b,
    doctrine: DiagramDoctrine::substructural_smc(),
    inputs: [k_sec, m_pub],
    outputs: [m_pub, k_laundered],
    cells: [
      {
        id: "sw_bad",
        label: "SwapBad",
        kind: Swap,
        box_class: Pure,
        declassifies: false,
        public_output_deps: [],
        inputs: [k_sec, m_pub],
        outputs: [m_pub, k_laundered],
        evidence: [],
      },
    ],
    wires: [
      { id: "w0", source: BoundaryIn(0), sink: CellIn("sw_bad", 0), ty: k_sec.ty, discipline: Linear, visibility: Secret, label: "k" },
      { id: "w1", source: BoundaryIn(1), sink: CellIn("sw_bad", 1), ty: m_pub.ty, discipline: Cartesian, visibility: Public, label: "m" },
      { id: "w2", source: CellOut("sw_bad", 0), sink: BoundaryOut(0), ty: m_pub.ty, discipline: Cartesian, visibility: Public, label: "m" },
      { id: "w3", source: CellOut("sw_bad", 1), sink: BoundaryOut(1), ty: k_laundered.ty, discipline: Cartesian, visibility: Public, label: "k" },
    ],
  }
  match validate_string_diagram(bad_swap) {
    Err(WireDisciplineMismatch(_)) | Err(VisibilityMismatch(_)) => ()
    _ => fail("Audit SF-CAT-01: Swap laundering Linear Secret into Cartesian Public must fail")
  }

  // Audit SF-CAT-01: Identity laundering Secret -> Public MUST FAIL!
  let bad_id : StringDiagram = {
    binding: b,
    doctrine: DiagramDoctrine::substructural_smc(),
    inputs: [k_sec],
    outputs: [{ ..k_sec, visibility: Public }],
    cells: [
      {
        id: "id_bad",
        label: "IdBad",
        kind: Identity,
        box_class: Pure,
        declassifies: false,
        public_output_deps: [],
        inputs: [k_sec],
        outputs: [{ ..k_sec, visibility: Public }],
        evidence: [],
      },
    ],
    wires: [
      { id: "w0", source: BoundaryIn(0), sink: CellIn("id_bad", 0), ty: k_sec.ty, discipline: Linear, visibility: Secret, label: "k" },
      { id: "w1", source: CellOut("id_bad", 0), sink: BoundaryOut(0), ty: k_sec.ty, discipline: Linear, visibility: Public, label: "k" },
    ],
  }
  match validate_string_diagram(bad_id) {
    Err(VisibilityMismatch(_)) | Err(UnmarkedDeclassification(_)) => ()
    _ => fail("Audit SF-CAT-01: Identity laundering Secret into Public must fail")
  }

  // SF-CAT-03: Inconsistent (Cartesian, One) multiplicity MUST FAIL!
  let bad_mult_port : CatPort = {
    name: "k",
    ty: Atom("Key"),
    discipline: Cartesian,
    multiplicity: One,
    visibility: Secret,
  }
  let bad_mult_diag = copy_spider(bad_mult_port, id="cp_mult")
  match validate_string_diagram(bad_mult_diag) {
    Err(InvalidPortMultiplicity(_, _, _)) => ()
    _ => fail("SF-CAT-03: {Cartesian, One} port must fail InvalidPortMultiplicity")
  }
}

///|
test "SF-CAT-04: Effectful rail non-empty, Causal/Pure zero-rail, and causal linear ordering of shared rails" {
  let m_pub = CatPort::make("m", Atom("Msg"), Cartesian, visibility=Public)
  let b = DiagramBinding::standalone("rails", "rails", "rails", "test")

  // 1. Effectful([]) rejected
  let empty_eff : StringDiagram = {
    binding: b,
    doctrine: DiagramDoctrine::substructural_smc(),
    inputs: [m_pub],
    outputs: [m_pub],
    cells: [
      {
        id: "e0",
        label: "E0",
        kind: Morphism("op.e0", []),
        box_class: Effectful([]),
        declassifies: false,
        public_output_deps: [],
        inputs: [m_pub],
        outputs: [m_pub],
        evidence: [],
      },
    ],
    wires: [
      { id: "w0", source: BoundaryIn(0), sink: CellIn("e0", 0), ty: m_pub.ty, discipline: Cartesian, visibility: Public, label: "m" },
      { id: "w1", source: CellOut("e0", 0), sink: BoundaryOut(0), ty: m_pub.ty, discipline: Cartesian, visibility: Public, label: "m" },
    ],
  }
  match validate_string_diagram(empty_eff) {
    Err(InvalidEffectRail("e0", _)) => ()
    _ => fail("SF-CAT-04: Effectful([]) must fail InvalidEffectRail")
  }

  // 2. Causal box declaring Morphism effect rails rejected
  let bad_causal : StringDiagram = {
    ..empty_eff,
    cells: [
      {
        ..empty_eff.cells[0],
        id: "c_bad",
        kind: Morphism("op.c", ["csprng"]),
        box_class: Causal,
      },
    ],
    wires: [
      { id: "w0", source: BoundaryIn(0), sink: CellIn("c_bad", 0), ty: m_pub.ty, discipline: Cartesian, visibility: Public, label: "m" },
      { id: "w1", source: CellOut("c_bad", 0), sink: BoundaryOut(0), ty: m_pub.ty, discipline: Cartesian, visibility: Public, label: "m" },
    ],
  }
  match validate_string_diagram(bad_causal) {
    Err(InvalidEffectRail("c_bad", _)) => ()
    _ => fail("SF-CAT-04: Causal cell with Morphism effects must fail InvalidEffectRail")
  }

  // 3. Two disconnected (parallel) cells sharing `"journal"` rail rejected with UnorderedEffectRail!
  let s1 = morphism_box("step_a", "StepA", "op.a", ["journal"], [m_pub], [m_pub], box_class=Some(Effectful(["journal"])), binding=b)
  let s2 = morphism_box("step_b", "StepB", "op.b", ["journal"], [m_pub], [m_pub], box_class=Some(Effectful(["journal"])), binding=b)
  let par = match tensor(s1, s2, binding=Some(b)) {
    Ok(d) => d
    Err(e) => fail("tensor failed: " + e.message())
  }
  match validate_string_diagram(par) {
    Err(UnorderedEffectRail("journal", _, _)) => ()
    _ => fail("SF-CAT-04: concurrent unordered cells on shared rail must fail UnorderedEffectRail")
  }

  // 4. Sequential composition orders shared rail; reversing order changes semantic_digest, permuting cells keeps it identical!
  let seq_ab = match seq(s1, s2, binding=Some(b)) {
    Ok(d) => d
    Err(e) => fail("seq_ab failed: " + e.message())
  }
  let seq_ba = match seq(s2, s1, binding=Some(b)) {
    Ok(d) => d
    Err(e) => fail("seq_ba failed: " + e.message())
  }
  let v_ab = match validate_string_diagram(seq_ab) {
    Ok(v) => v
    Err(e) => fail("v_ab failed: " + e.message())
  }
  let v_ba = match validate_string_diagram(seq_ba) {
    Ok(v) => v
    Err(e) => fail("v_ba failed: " + e.message())
  }
  assert_true(v_ab.semantic_digest() != v_ba.semantic_digest())
  assert_eq(v_ab.state_rail_schedules()[0].ordered_cell_ids, ["step_a", "step_b"])
  assert_eq(v_ba.state_rail_schedules()[0].ordered_cell_ids, ["step_b", "step_a"])
  let perm_ab : StringDiagram = { ..seq_ab, cells: seq_ab.cells.rev(), wires: seq_ab.wires.rev() }
  let v_perm_ab = match validate_string_diagram(perm_ab) {
    Ok(v) => v
    Err(e) => fail("v_perm_ab failed: " + e.message())
  }
  assert_eq(v_perm_ab.semantic_digest(), v_ab.semantic_digest())
}

///|
test "SF-CAT-05 & Audit SF-CAT-05: Feedback empty spec rejection, ID-independent layering, and SCC one-use wire rejection" {
  let cart = CatPort::make("x", Atom("State"), Cartesian, visibility=Public)
  let lin = CatPort::make("k", Atom("Nonce"), Linear, visibility=Secret)
  let b = DiagramBinding::standalone("fb-test", "fb", "fb", "test")
  let fb_doc = DiagramDoctrine::with_feedback_guards([("max_3", "s0", Atom("State"))])

  // 1. Empty guard/init_state rejected with InvalidFeedbackSpec
  match validate_string_diagram(feedback_box("fb0", "FB", "", "s0", [cart], [cart])) {
    Err(InvalidFeedbackSpec("fb0", _)) => ()
    _ => fail("SF-CAT-05: empty guard must fail InvalidFeedbackSpec")
  }
  match validate_string_diagram(feedback_box("fb1", "FB", "g", "", [cart], [cart])) {
    Err(InvalidFeedbackSpec("fb1", _)) => ()
    _ => fail("SF-CAT-05: empty init_state must fail InvalidFeedbackSpec")
  }

  // 2. Valid guarded Feedback cycle: renaming cell IDs preserves exact layer roles (Feedback back-edge cut is ID-independent!)
  let fb_spec : FeedbackSpec = {
    guard_predicate: "max_3",
    init_state_expr: "s0",
    state_carrier: Atom("State"),
    return_input_port: 1,
    feedback_output_port: 0,
  }
  let mk_fb_cycle = fn(fb_id : String, body_id : String) -> StringDiagram {
    {
      binding: b,
      doctrine: fb_doc,
      inputs: [cart],
      outputs: [cart],
      cells: [
        {
          id: fb_id,
          label: "Guard",
          kind: Feedback(fb_spec),
          box_class: Pure,
          declassifies: false,
          public_output_deps: [],
          inputs: [cart, cart],
          outputs: [cart, cart],
          evidence: [],
        },
        {
          id: body_id,
          label: "Step",
          kind: Morphism("step", []),
          box_class: Pure,
          declassifies: false,
          public_output_deps: [],
          inputs: [cart],
          outputs: [cart],
          evidence: [],
        },
      ],
      wires: [
        { id: "w_in", source: BoundaryIn(0), sink: CellIn(fb_id, 0), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "in" },
        { id: "w_fwd", source: CellOut(fb_id, 0), sink: CellIn(body_id, 0), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "fwd" },
        { id: "w_back", source: CellOut(body_id, 0), sink: CellIn(fb_id, 1), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "back" },
        { id: "w_out", source: CellOut(fb_id, 1), sink: BoundaryOut(0), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "out" },
      ],
    }
  }
  let v1 = match validate_string_diagram(mk_fb_cycle("aaa_fb", "zzz_body")) {
    Ok(v) => v
    Err(e) => fail("valid fb cycle 1 failed: " + e.message())
  }
  let v2 = match validate_string_diagram(mk_fb_cycle("zzz_fb", "aaa_body")) {
    Ok(v) => v
    Err(e) => fail("valid fb cycle 2 failed: " + e.message())
  }
  // In BOTH ID orderings, the Feedback guard sits in layer 0 and the Step body sits in layer 1!
  assert_eq(v1.topological_layers(), [["aaa_fb"], ["zzz_body"]])
  assert_eq(v2.topological_layers(), [["zzz_fb"], ["aaa_body"]])

  // 3. Audit SF-CAT-05: Boundary Linear wire feeding `body` inside Feedback SCC MUST fail FeedbackOnOneUseWire!
  let scc_lin : StringDiagram = {
    binding: b,
    doctrine: fb_doc,
    inputs: [cart, lin],
    outputs: [cart, lin],
    cells: [
      {
        id: "fb",
        label: "Guard",
        kind: Feedback(fb_spec),
        box_class: Pure,
        declassifies: false,
        public_output_deps: [],
        inputs: [cart, cart],
        outputs: [cart, cart],
        evidence: [],
      },
      {
        id: "body",
        label: "BodyUsesLinear",
        kind: Morphism("step", []),
        box_class: Pure,
        declassifies: false,
        public_output_deps: [(0, [0])],
        inputs: [cart, lin],
        outputs: [cart, lin],
        evidence: [],
      },
    ],
    wires: [
      { id: "w_in", source: BoundaryIn(0), sink: CellIn("fb", 0), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "x" },
      { id: "w_k_in", source: BoundaryIn(1), sink: CellIn("body", 1), ty: lin.ty, discipline: Linear, visibility: Secret, label: "k" },
      { id: "w_fwd", source: CellOut("fb", 0), sink: CellIn("body", 0), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "s" },
      { id: "w_back", source: CellOut("body", 0), sink: CellIn("fb", 1), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "s2" },
      { id: "w_out", source: CellOut("fb", 1), sink: BoundaryOut(0), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "out" },
      { id: "w_k_out", source: CellOut("body", 1), sink: BoundaryOut(1), ty: lin.ty, discipline: Linear, visibility: Secret, label: "k" },
    ],
  }
  match validate_string_diagram(scc_lin) {
    Err(FeedbackOnOneUseWire("fb", "w_k_in")) => ()
    _ => fail("Audit SF-CAT-05: Linear wire entering Feedback SCC body must fail FeedbackOnOneUseWire")
  }
}

///|
test "SF-CAT-06 & SF-CAT-07: Congruence closure contradictions (reflexive, transitive, whiskered) and framed path keys" {
  let b = DiagramBinding::standalone("cc", "cc", "cc", "test")
  let ev_nc = make_evidence(MultiOracle, "CE", "test", "witness")
  let st_f = canonical_arrow_step_identity("f", "A", Atom("A").canonical_string(), "B", Atom("B").canonical_string(), ArrowKind::Morphism.label(), "f")
  let st_g = canonical_arrow_step_identity("g", "A", Atom("A").canonical_string(), "B", Atom("B").canonical_string(), ArrowKind::Morphism.label(), "g")
  let st_h = canonical_arrow_step_identity("h", "A", Atom("A").canonical_string(), "B", Atom("B").canonical_string(), ArrowKind::Morphism.label(), "h")
  let st_ab = canonical_arrow_step_identity("a;b", "X", Atom("X").canonical_string(), "Z", Atom("Z").canonical_string(), ArrowKind::Morphism.label(), "direct")
  let st_d = canonical_arrow_step_identity("d", "X", Atom("X").canonical_string(), "Z", Atom("Z").canonical_string(), ArrowKind::Morphism.label(), "d")
  let stmt_fg = canonical_commutative_face_statement_digest(b.diagram_id, CategoryKind::Set.canonical_string(), "fg", "f=g", [st_f], [st_g])
  let stmt_gh = canonical_commutative_face_statement_digest(b.diagram_id, CategoryKind::Set.canonical_string(), "gh", "g=h", [st_g], [st_h])
  let stmt_ab = canonical_commutative_face_statement_digest(b.diagram_id, CategoryKind::Set.canonical_string(), "f_ab", "a;b=d", [st_ab], [st_d])
  let (ev_fg, ent_fg) = mk_v_receipt(Lean4, "EV-FG", "fg", b.diagram_id, b, stmt_fg)
  let (ev_gh, ent_gh) = mk_v_receipt(Lean4, "EV-GH", "gh", b.diagram_id, b, stmt_gh)
  let (ev_ab, ent_ab) = mk_v_receipt(Lean4, "EV-AB", "f_ab", b.diagram_id, b, stmt_ab)
  let reg_cc = TrustedArtifactRegistry::from_verified_entries([ent_fg, ent_gh, ent_ab])

  // SF-CAT-07: Single arrow "a;b" vs 2-step path ["a","b"] have distinct framed_path_key!
  assert_true(framed_path_key(["a;b"]) != framed_path_key(["a", "b"]))

  let objs : Array[CommObject] = [
    { id: "A", label: "A", ty: Atom("A"), grid_col: 0, grid_row: 0 },
    { id: "B", label: "B", ty: Atom("B"), grid_col: 1, grid_row: 0 },
    { id: "C", label: "C", ty: Atom("C"), grid_col: 2, grid_row: 0 },
  ]
  let arrows : Array[CommArrow] = [
    { id: "f", source_id: "A", target_id: "B", label: "f", kind: Morphism, evidence: [] },
    { id: "g", source_id: "A", target_id: "B", label: "g", kind: Morphism, evidence: [] },
    { id: "h", source_id: "A", target_id: "B", label: "h", kind: Morphism, evidence: [] },
    { id: "k", source_id: "B", target_id: "C", label: "k", kind: Morphism, evidence: [] },
  ]

  // 1. Reflexive contradiction: f != f
  let refl : CommutativeDiagram = {
    binding: b,
    category: Set,
    objects: objs,
    arrows,
    faces: [
      { id: "nc_refl", label: "f!=f", left_path: ["f"], right_path: ["f"], status: NonCommuting({ counterexample_summary: "x", evidence: ev_nc }) },
    ],
    universals: [],
  }
  match validate_commutative_diagram(refl, registry=reg_cc) {
    Err(ContradictoryWitness("nc_refl", "nc_refl")) => ()
    _ => fail("SF-CAT-06: reflexive NonCommuting(f,f) must fail ContradictoryWitness")
  }

  // 2. Transitive contradiction: f=g, g=h, f!=h (tested in BOTH declaration orders!)
  let trans_faces : Array[CommFace] = [
    { id: "fg", label: "f=g", left_path: ["f"], right_path: ["g"], status: Commutes(ev_fg) },
    { id: "gh", label: "g=h", left_path: ["g"], right_path: ["h"], status: Commutes(ev_gh) },
    { id: "fh_nc", label: "f!=h", left_path: ["f"], right_path: ["h"], status: NonCommuting({ counterexample_summary: "x", evidence: ev_nc }) },
  ]
  match validate_commutative_diagram({ binding: b, category: Set, objects: objs, arrows, faces: trans_faces, universals: [] }, registry=reg_cc) {
    Err(ContradictoryWitness(_, "fh_nc")) => ()
    _ => fail("SF-CAT-06: transitive f=g, g=h, f!=h must fail ContradictoryWitness")
  }
  match validate_commutative_diagram({ binding: b, category: Set, objects: objs, arrows, faces: trans_faces.rev(), universals: [] }, registry=reg_cc) {
    Err(ContradictoryWitness(_, "fh_nc")) => ()
    _ => fail("SF-CAT-06: reversed transitive f!=h, g=h, f=g must fail ContradictoryWitness")
  }

  // 3. Whiskered contradiction: f=g AND f;k != g;k
  let whisk : CommutativeDiagram = {
    binding: b,
    category: Set,
    objects: objs,
    arrows,
    faces: [
      { id: "fg", label: "f=g", left_path: ["f"], right_path: ["g"], status: Commutes(ev_fg) },
      { id: "fk_gk", label: "fk!=gk", left_path: ["f", "k"], right_path: ["g", "k"], status: NonCommuting({ counterexample_summary: "x", evidence: ev_nc }) },
    ],
    universals: [],
  }
  match validate_commutative_diagram(whisk, registry=reg_cc) {
    Err(ContradictoryWitness(_, "fk_gk")) => ()
    _ => fail("SF-CAT-06: whiskered f=g and f;k != g;k must fail ContradictoryWitness")
  }

  // 4. Positive control: compatible f=g and f!=h (where g!=h is independent) passes!
  let ok_cd : CommutativeDiagram = {
    binding: b,
    category: Set,
    objects: objs,
    arrows,
    faces: [
      { id: "fg", label: "f=g", left_path: ["f"], right_path: ["g"], status: Commutes(ev_fg) },
      { id: "fh_nc", label: "f!=h", left_path: ["f"], right_path: ["h"], status: NonCommuting({ counterexample_summary: "x", evidence: ev_nc }) },
    ],
    universals: [],
  }
  assert_true(validate_commutative_diagram(ok_cd, registry=reg_cc) is Ok(_))

  // 5. SF-CAT-07: Single arrow "a;b" commuting while path ["a","b"] non-commuting does NOT spuriously collide!
  let delim_cd : CommutativeDiagram = {
    binding: b,
    category: Set,
    objects: [
      { id: "X", label: "X", ty: Atom("X"), grid_col: 0, grid_row: 0 },
      { id: "Y", label: "Y", ty: Atom("Y"), grid_col: 1, grid_row: 0 },
      { id: "Z", label: "Z", ty: Atom("Z"), grid_col: 2, grid_row: 0 },
    ],
    arrows: [
      { id: "a", source_id: "X", target_id: "Y", label: "a", kind: Morphism, evidence: [] },
      { id: "b", source_id: "Y", target_id: "Z", label: "b", kind: Morphism, evidence: [] },
      { id: "a;b", source_id: "X", target_id: "Z", label: "direct", kind: Morphism, evidence: [] },
      { id: "d", source_id: "X", target_id: "Z", label: "d", kind: Morphism, evidence: [] },
    ],
    faces: [
      { id: "f_ab", label: "a;b=d", left_path: ["a;b"], right_path: ["d"], status: Commutes(ev_ab) },
      { id: "f_comp", label: "a o b != d", left_path: ["a", "b"], right_path: ["d"], status: NonCommuting({ counterexample_summary: "diff", evidence: ev_nc }) },
    ],
    universals: [],
  }
  assert_true(validate_commutative_diagram(delim_cd, registry=reg_cc) is Ok(_))
}

///|
test "SF-CAT-08 & SF-CAT-09 & Audit SF-CAT-09: strict binary bilinear, Ring/Field SetMap rejection, and characteristic check on all structure-preserving arrows & functors" {
  let b = DiagramBinding::standalone("alg", "alg", "alg", "test")

  // SF-CAT-08: 3-operand MultiDomain and 3-operand Tensor MUST FAIL InvalidBilinearDomain
  let tri_multi : CommutativeDiagram = {
    binding: b,
    category: Ab,
    objects: [
      { id: "m3", label: "(A,B,C)", ty: MultiDomain([Atom("A"), Atom("B"), Atom("C")]), grid_col: 0, grid_row: 0 },
      { id: "t", label: "T", ty: Atom("T"), grid_col: 1, grid_row: 0 },
    ],
    arrows: [{ id: "e3", source_id: "m3", target_id: "t", label: "e3", kind: BilinearMap, evidence: [] }],
    faces: [],
    universals: [],
  }
  match validate_commutative_diagram(tri_multi) {
    Err(InvalidBilinearDomain("e3", _)) => ()
    _ => fail("SF-CAT-08: 3-ary MultiDomain BilinearMap must fail InvalidBilinearDomain")
  }
  let tri_ten : CommutativeDiagram = {
    ..tri_multi,
    objects: [
      { id: "m3", label: "A(x)B(x)C", ty: Tensor([Atom("A"), Atom("B"), Atom("C")]), grid_col: 0, grid_row: 0 },
      { id: "t", label: "T", ty: Atom("T"), grid_col: 1, grid_row: 0 },
    ],
  }
  match validate_commutative_diagram(tri_ten) {
    Err(InvalidBilinearDomain("e3", _)) => ()
    _ => fail("SF-CAT-08: 3-ary Tensor BilinearMap must fail InvalidBilinearDomain")
  }

  // SF-CAT-09: SetMap forbidden in Ring and Field (permitted in Set!)
  for cat in [CategoryKind::Ring, CategoryKind::Field] {
    let bad_setmap : CommutativeDiagram = {
      binding: b,
      category: cat,
      objects: [
        { id: "f79", label: "F_79", ty: FieldPrime("79"), grid_col: 0, grid_row: 0 },
        { id: "f67", label: "F_67", ty: FieldPrime("67"), grid_col: 1, grid_row: 0 },
      ],
      arrows: [{ id: "sm", source_id: "f79", target_id: "f67", label: "can", kind: SetMap, evidence: [] }],
      faces: [],
      universals: [],
    }
    match validate_commutative_diagram(bad_setmap) {
      Err(ForbiddenSetMapInAlgebraicCategory("sm", _)) => ()
      _ => fail("SF-CAT-09: SetMap in Ring/Field must fail ForbiddenSetMapInAlgebraicCategory")
    }
  }

  // Audit SF-CAT-09: Isomorphism/Monomorphism/Epimorphism between F_79 and F_67 MUST fail CharacteristicMismatch!
  for ak in [ArrowKind::Isomorphism, ArrowKind::Monomorphism, ArrowKind::Epimorphism] {
    let bad_iso : CommutativeDiagram = {
      binding: b,
      category: Field,
      objects: [
        { id: "f79", label: "F_79", ty: FieldPrime("79"), grid_col: 0, grid_row: 0 },
        { id: "f67", label: "F_67", ty: FieldPrime("67"), grid_col: 1, grid_row: 0 },
      ],
      arrows: [{ id: "arr", source_id: "f79", target_id: "f67", label: "iso", kind: ak, evidence: [] }],
      faces: [],
      universals: [],
    }
    match validate_commutative_diagram(bad_iso) {
      Err(CharacteristicMismatch("arr", "79", "67")) => ()
      _ => fail("Audit SF-CAT-09: " + ak.label() + " F_79 -> F_67 must fail CharacteristicMismatch")
    }
  }

  // Audit SF-CAT-09: FunctorDiagram source/target arrows also enforce algebra & characteristic checks!
  let bad_func : FunctorDiagram = {
    binding: b,
    functor_name: "BadF",
    source_category: Field,
    target_category: Field,
    source_objects: [
      { id: "s1", label: "F_79", ty: FieldPrime("79"), grid_col: 0, grid_row: 0 },
      { id: "s2", label: "F_67", ty: FieldPrime("67"), grid_col: 0, grid_row: 1 },
    ],
    source_arrows: [{ id: "sa", source_id: "s1", target_id: "s2", label: "iso", kind: Isomorphism, evidence: [] }],
    target_objects: [
      { id: "t1", label: "F_79", ty: FieldPrime("79"), grid_col: 1, grid_row: 0 },
      { id: "t2", label: "F_67", ty: FieldPrime("67"), grid_col: 1, grid_row: 1 },
    ],
    target_arrows: [{ id: "ta", source_id: "t1", target_id: "t2", label: "iso", kind: Isomorphism, evidence: [] }],
    object_map: [{ source_obj_id: "s1", target_obj_id: "t1" }, { source_obj_id: "s2", target_obj_id: "t2" }],
    arrow_map: [{ source_arrow_id: "sa", target_arrow_id: "ta" }],
    nat_trans: [],
    evidence: [],
  }
  match validate_functor_diagram(bad_func) {
    Err(CharacteristicMismatch("sa", "79", "67")) => ()
    _ => fail("Audit SF-CAT-09: FunctorDiagram arrows must enforce CharacteristicMismatch")
  }
}

///|
test "SF-CAT-10, SF-CAT-11, SF-CAT-12: verified receipts, mechanical entailment endpoints, and incomparable assurance poset" {
  let b = DiagramBinding::standalone("assur-r1", "Assur", "Assur", "test")
  let stmt_l = canonical_assurance_row_statement_digest(b.diagram_id, "C1", "Proved", AssuranceStatus::Proved.label(), EvidenceKind::Lean4.label())
  let stmt_o = canonical_assurance_row_statement_digest(b.diagram_id, "C2", "Tested", AssuranceStatus::Tested.label(), EvidenceKind::MultiOracle.label())
  let (ev_good_lean, ent_l) = mk_v_receipt(Lean4, "EV-L", "C1", "t1", b, stmt_l)
  let (ev_good_oracle, ent_o) = mk_v_receipt(MultiOracle, "EV-O", "C2", "t2", b, stmt_o)
  let ev_assump = make_evidence(Assumption, "A1", "assump", "not a proof")
  let (ev_wrong_claim, _) = mk_v_receipt(Lean4, "EV-WC", "WRONG-CLAIM", "t1", b, stmt_l)
  let reg_a = TrustedArtifactRegistry::from_verified_entries([ent_l, ent_o])

  // SF-CAT-10a: Empty evidence on PrimaryLane(Lean4) rejected!
  let no_ev : AssuranceDiagram = {
    binding: b,
    lanes: [(Lean4, "Lean4")],
    rows: [{ id: "r1", claim_id: "C1", target_id: "t1", label: "L", disposition: PrimaryLane(Lean4), evidence: [] }],
    entailments: [],
    dependencies: [],
  }
  match validate_assurance_diagram(no_ev, registry=reg_a) {
    Err(UnverifiedEvidence("r1", _)) => ()
    _ => fail("SF-CAT-10: empty evidence on PrimaryLane must fail UnverifiedEvidence")
  }

  // SF-CAT-10b: Assumption-only or wrong-claim evidence rejected!
  match validate_assurance_diagram({ ..no_ev, rows: [{ ..no_ev.rows[0], evidence: [ev_assump] }] }, registry=reg_a) {
    Err(UnverifiedEvidence("r1", _)) => ()
    _ => fail("SF-CAT-10: Assumption evidence on PrimaryLane must fail UnverifiedEvidence")
  }
  match validate_assurance_diagram({ ..no_ev, rows: [{ ..no_ev.rows[0], evidence: [ev_wrong_claim] }] }, registry=reg_a) {
    Err(UnverifiedEvidence("r1", _)) => ()
    _ => fail("SF-CAT-10: wrong-claim receipt on PrimaryLane must fail UnverifiedEvidence")
  }

  // SF-CAT-10c: Commutes face with Assumption-only evidence rejected!
  let bad_comm_ev : CommutativeDiagram = {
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
    faces: [{ id: "f1", label: "f=g", left_path: ["f"], right_path: ["g"], status: Commutes(ev_assump) }],
    universals: [],
  }
  match validate_commutative_diagram(bad_comm_ev, registry=reg_a) {
    Err(UnverifiedEvidence("f1", _)) => ()
    _ => fail("SF-CAT-10: Commutes with Assumption evidence must fail UnverifiedEvidence")
  }

  // SF-CAT-11: Barred row -> lane:Lean4 fails BoundaryViolation EVEN WHEN attempts_proof_crossing == false!
  let base : AssuranceDiagram = {
    binding: b,
    lanes: [(Lean4, "Lean4"), (MultiOracle, "Oracle")],
    rows: [
      { id: "r_p", claim_id: "C1", target_id: "t1", label: "Proved", disposition: PrimaryLane(Lean4), evidence: [ev_good_lean] },
      { id: "r_t", claim_id: "C2", target_id: "t2", label: "Tested", disposition: PrimaryLane(MultiOracle), evidence: [ev_good_oracle] },
      { id: "r_bar", claim_id: "A1", target_id: "t3", label: "ECDLP", disposition: NonUpgradableBoundary("hardness"), evidence: [] },
    ],
    entailments: [],
    dependencies: [],
  }
  let sneaky_cross : AssuranceDiagram = {
    ..base,
    entailments: [
      { id: "e_sneak", from_row_id: "r_bar", to_lane_or_row_id: "lane:Lean4", label: "sneak", attempts_proof_crossing: false },
    ],
  }
  match validate_assurance_diagram(sneaky_cross, registry=reg_a) {
    Err(BoundaryViolation("e_sneak", "r_bar")) => ()
    _ => fail("SF-CAT-11: barred-to-proof entailment with attempts_proof_crossing=false must fail BoundaryViolation")
  }
  // Unresolved entailment destination rejected with UnknownReference
  let unresolved : AssuranceDiagram = {
    ..base,
    entailments: [
      { id: "e_ghost", from_row_id: "r_p", to_lane_or_row_id: "lane:DoesNotExist", label: "ghost", attempts_proof_crossing: false },
    ],
  }
  match validate_assurance_diagram(unresolved, registry=reg_a) {
    Err(UnknownReference("lane:DoesNotExist")) => ()
    _ => fail("SF-CAT-11: unresolved entailment destination must fail UnknownReference")
  }

  // SF-CAT-12: Proved and Tested are INCOMPARABLE (meet == NonUpgradable)!
  assert_eq(AssuranceStatus::meet(Proved, Tested), NonUpgradable)
  assert_eq(AssuranceStatus::meet(Tested, ModelChecked), NonUpgradable)
  assert_true(!AssuranceStatus::leq(Tested, Proved))
  assert_true(!AssuranceStatus::leq(Proved, Tested))
  let bad_p_to_t : AssuranceDiagram = {
    ..base,
    dependencies: [{ id: "d_pt", premise_row_ids: ["r_p"], conclusion_row_id: "r_t", label: "Proved does not imply Tested" }],
  }
  match validate_assurance_diagram(bad_p_to_t, registry=reg_a) {
    Err(StatusMonotonicityViolation("d_pt", "Tested", "Proved")) => ()
    _ => fail("SF-CAT-12: Tested depending solely on Proved must fail StatusMonotonicityViolation")
  }
  let bad_t_to_p : AssuranceDiagram = {
    ..base,
    dependencies: [{ id: "d_tp", premise_row_ids: ["r_t"], conclusion_row_id: "r_p", label: "Tested does not imply Proved" }],
  }
  match validate_assurance_diagram(bad_t_to_p, registry=reg_a) {
    Err(StatusMonotonicityViolation("d_tp", "Proved", "Tested")) => ()
    _ => fail("SF-CAT-12: Proved depending solely on Tested must fail StatusMonotonicityViolation")
  }
}

///|
test "SF-CAT-13, SF-CAT-21, SF-CAT-22 & Audit SF-CAT-12/28: naturality squares, functor arrow kind in digest, canonical sorting, and framed encoding" {
  let b = DiagramBinding::standalone("fn-r1", "Fn", "Fn", "test")
  let mk_sq_stmt = fn(nt_id : String, nt_lbl : String, kind_ta : ArrowKind) -> @ct.Digest32 {
    canonical_naturality_square_statement_digest(
      b.diagram_id,
      "F",
      CategoryKind::Set.canonical_string(),
      CategoryKind::Set.canonical_string(),
      nt_id,
      nt_lbl,
      canonical_arrow_step_identity("sa", "s1", Atom("S1").canonical_string(), "s2", Atom("S2").canonical_string(), ArrowKind::Morphism.label(), "sa"),
      canonical_arrow_step_identity("ta", "t1", Atom("T1").canonical_string(), "t2", Atom("T2").canonical_string(), kind_ta.label(), "ta"),
      canonical_arrow_step_identity("t_id_y", "ty", Atom("TY").canonical_string(), "ty", Atom("TY").canonical_string(), ArrowKind::Isomorphism.label(), "id_y"),
      canonical_arrow_step_identity("eta1", "t1", Atom("T1").canonical_string(), "ty", Atom("TY").canonical_string(), ArrowKind::NaturalTransformation.label(), "eta1"),
      canonical_arrow_step_identity("eta2", "t2", Atom("T2").canonical_string(), "ty", Atom("TY").canonical_string(), ArrowKind::NaturalTransformation.label(), "eta2"),
    )
  }
  let (ev_nt1_m, ent_nt1_m) = mk_v_receipt(Lean4, "EV-NT1-M", "nt_a", b.diagram_id, b, mk_sq_stmt("nt_a", "EtaA", Morphism))
  let (ev_nt2_m, ent_nt2_m) = mk_v_receipt(Lean4, "EV-NT2-M", "nt_b", b.diagram_id, b, mk_sq_stmt("nt_b", "EtaB", Morphism))
  let (ev_nt1_i, ent_nt1_i) = mk_v_receipt(Lean4, "EV-NT1-I", "nt_a", b.diagram_id, b, mk_sq_stmt("nt_a", "EtaA", Isomorphism))
  let (ev_nt2_i, ent_nt2_i) = mk_v_receipt(Lean4, "EV-NT2-I", "nt_b", b.diagram_id, b, mk_sq_stmt("nt_b", "EtaB", Isomorphism))
  let reg_fn = TrustedArtifactRegistry::from_verified_entries([ent_nt1_m, ent_nt2_m, ent_nt1_i, ent_nt2_i])

  let mk_func = fn(kind_ta : ArrowKind, swap_nts : Bool, break_square : Bool) -> FunctorDiagram {
    let ev_nt1 = match kind_ta { Isomorphism => ev_nt1_i; _ => ev_nt1_m }
    let ev_nt2 = match kind_ta { Isomorphism => ev_nt2_i; _ => ev_nt2_m }
    let sq_g = if break_square { "t_bad" } else { "t_id_y" }
    let nts : Array[NaturalTransformationDecl] = [
      {
        id: "nt_a",
        label: "EtaA",
        components: [
          { object_id: "s1", arrow_id: "eta1", label: "eta1" },
          { object_id: "s2", arrow_id: "eta2", label: "eta2" },
        ],
        checked_source_arrows: ["sa"],
        squares: [{ source_arrow_id: "sa", target_f_arrow_id: "ta", target_g_arrow_id: sq_g, status: Commutes(ev_nt1) }],
        evidence: ev_nt1,
      },
      {
        id: "nt_b",
        label: "EtaB",
        components: [
          { object_id: "s1", arrow_id: "eta1", label: "eta1" },
          { object_id: "s2", arrow_id: "eta2", label: "eta2" },
        ],
        checked_source_arrows: ["sa"],
        squares: [{ source_arrow_id: "sa", target_f_arrow_id: "ta", target_g_arrow_id: sq_g, status: Commutes(ev_nt2) }],
        evidence: ev_nt2,
      },
    ]
    {
      binding: b,
      functor_name: "F",
      source_category: Set,
      target_category: Set,
      source_objects: [
        { id: "s1", label: "S1", ty: Atom("S1"), grid_col: 0, grid_row: 0 },
        { id: "s2", label: "S2", ty: Atom("S2"), grid_col: 0, grid_row: 1 },
      ],
      source_arrows: [{ id: "sa", source_id: "s1", target_id: "s2", label: "sa", kind: Morphism, evidence: [] }],
      target_objects: [
        { id: "t1", label: "T1", ty: Atom("T1"), grid_col: 1, grid_row: 0 },
        { id: "t2", label: "T2", ty: Atom("T2"), grid_col: 1, grid_row: 1 },
        { id: "ty", label: "TY", ty: Atom("TY"), grid_col: 1, grid_row: 2 },
        { id: "tz", label: "TZ", ty: Atom("TZ"), grid_col: 1, grid_row: 3 },
      ],
      target_arrows: [
        { id: "ta", source_id: "t1", target_id: "t2", label: "ta", kind: kind_ta, evidence: [] },
        { id: "eta1", source_id: "t1", target_id: "ty", label: "eta1", kind: NaturalTransformation, evidence: [] },
        { id: "eta2", source_id: "t2", target_id: "ty", label: "eta2", kind: NaturalTransformation, evidence: [] },
        { id: "t_id_y", source_id: "ty", target_id: "ty", label: "id_y", kind: Isomorphism, evidence: [] },
        { id: "t_bad", source_id: "ty", target_id: "tz", label: "bad", kind: Morphism, evidence: [] },
      ],
      object_map: [{ source_obj_id: "s1", target_obj_id: "t1" }, { source_obj_id: "s2", target_obj_id: "t2" }],
      arrow_map: [{ source_arrow_id: "sa", target_arrow_id: "ta" }],
      nat_trans: if swap_nts { nts.rev() } else { nts },
      evidence: [],
    }
  }

  // SF-CAT-13: Disconnected naturality square (G(f) target tz != eta_B target ty) MUST FAIL!
  match validate_functor_diagram(mk_func(Morphism, false, true), registry=reg_fn) {
    Err(NaturalitySquareMismatch("nt_a", _)) => ()
    _ => fail("SF-CAT-13: disconnected naturality square must fail NaturalitySquareMismatch")
  }

  // SF-CAT-21: Changing mapped arrow kind (Morphism -> Isomorphism) MUST change functor semantic_digest!
  let vf_morph = match validate_functor_diagram(mk_func(Morphism, false, false), registry=reg_fn) {
    Ok(v) => v
    Err(e) => fail("vf_morph failed: " + e.message())
  }
  let vf_iso = match validate_functor_diagram(mk_func(Isomorphism, false, false), registry=reg_fn) {
    Ok(v) => v
    Err(e) => fail("vf_iso failed: " + e.message())
  }
  assert_true(vf_morph.semantic_digest() != vf_iso.semantic_digest())

  // SF-CAT-22: Permuting nat_trans order leaves functor semantic_digest AND JSON identical!
  let vf_perm = match validate_functor_diagram(mk_func(Morphism, true, false), registry=reg_fn) {
    Ok(v) => v
    Err(e) => fail("vf_perm failed: " + e.message())
  }
  assert_eq(vf_perm.semantic_digest(), vf_morph.semantic_digest())
  assert_eq(encode_diagram_json(Functor(vf_perm)), encode_diagram_json(Functor(vf_morph)))

  // Audit SF-CAT-12: Framed Tagged encoding distinguishes ("a","b=c") from ("a=b","c")!
  let t1 = TypeExpr::Tagged("T", [("a", "b=c")])
  let t2 = TypeExpr::Tagged("T", [("a=b", "c")])
  assert_true(t1.canonical_string() != t2.canonical_string())

  // Audit SF-CAT-28: Permuting AssuranceDiagram lanes leaves semantic_digest and JSON identical!
  let ap = match find_atlas_preset("ecdsa-assurance-lanes") {
    Ok(p) => p
    Err(_) => fail("missing ecdsa-assurance-lanes")
  }
  let va = match ap.diagram {
    Assurance(v) => v
    _ => fail("expected Assurance")
  }
  let ad_rev : AssuranceDiagram = { ..va.diagram(), lanes: va.diagram().lanes.rev() }
  let va_rev = match validate_assurance_diagram(ad_rev) {
    Ok(v) => v
    Err(e) => fail("permuted assurance lanes failed: " + e.message())
  }
  assert_eq(va_rev.semantic_digest(), va.semantic_digest())
  assert_eq(encode_diagram_json(Assurance(va_rev)), encode_diagram_json(Assurance(va)))
}

///|
test "SF-CAT-14..SF-CAT-17 & Audit SF-CAT-16: vocab bridge provenance, Branch handling, alias-keyed rails, WireKind discriminant, and Secret Share/Plaintext" {
  // SF-CAT-17: Authority("demo") vs Opaque("demo") have DISTINCT canonical types!
  let p_auth : @pv.Port = {
    wire: @pv.WireKind::Authority("demo"),
    suite: @ct.CryptoSuite::Sha256,
    domain: "d",
    role: "r",
    context: "ctx",
    use_policy: @pv.UsePolicy::OneUse,
    authority_id: None,
  }
  let p_opaq : @pv.Port = { ..p_auth, wire: @pv.WireKind::Opaque("demo") }
  let c_auth = cat_port_from_vocab_port("p", p_auth)
  let c_opaq = cat_port_from_vocab_port("p", p_opaq)
  assert_true(c_auth.ty.canonical_string() != c_opaq.ty.canonical_string())

  // Audit SF-CAT-16: Share and Plaintext lift as Secret visibility!
  let p_share : @pv.Port = { ..p_auth, wire: @pv.WireKind::Share }
  let p_pt : @pv.Port = { ..p_auth, wire: @pv.WireKind::Plaintext }
  assert_eq(cat_port_from_vocab_port("sh", p_share).visibility, Secret)
  assert_eq(cat_port_from_vocab_port("pt", p_pt).visibility, Secret)

  // SF-CAT-14: Fallback term=None matches genuine term=Some(term) AND rejects tampered terminal_paths!
  let (prof, reg) = try {
    @pv.build_ecdsa_signing_profile(@pv.EcdsaCurve::Secp256k1)
  } catch {
    _ => fail("profile build failed")
  }
  let term = @pv.ecdsa_signing_protocol_term()
  let checked = try {
    @pv.elaborate("ecdsa-real", term, prof, reg)
  } catch {
    _ => fail("elaborate failed")
  }
  let vis_pol = BridgeVisibilityPolicy::ecdsa_signing(@pv.EcdsaCurve::Secp256k1)
  let v_with_term = match string_diagram_from_checked(checked, prof, reg, term=Some(term), visibility_policy=vis_pol, diagram_id="ecdsa-real") {
    Ok(v) => v
    Err(e) => fail("with term failed: " + e.message())
  }
  let v_fallback = match string_diagram_from_checked(checked, prof, reg, visibility_policy=vis_pol, diagram_id="ecdsa-real") {
    Ok(v) => v
    Err(e) => fail("fallback failed: " + e.message())
  }
  assert_eq(v_fallback.semantic_digest(), v_with_term.semantic_digest())

  let fake_path : @pv.TerminalPath = {
    path_id: "authorize",
    outputs: checked.outputs,
    consumed_authorities: [],
    retired_authorities: [],
    transferred_authorities: [],
    minted_authorities: [],
  }
  let tampered : @pv.CheckedProtocol = {
    ..checked,
    terminal_paths: [fake_path],
  }
  match string_diagram_from_checked(tampered, prof, reg) {
    Err(BindingMismatch(_)) => ()
    _ => fail("SF-CAT-14: tampered CheckedProtocol.terminal_paths must fail BindingMismatch")
  }

  // SF-CAT-15 & SF-CAT-16: Branch rejected on single-diagram API, both branches enumerated on multi-branch API; distinct aliases -> distinct rails!
  let pub_p : @pv.Port = {
    wire: @pv.WireKind::Transcript,
    suite: @ct.CryptoSuite::Sha256,
    domain: "d",
    role: "r",
    context: "ctx",
    use_policy: @pv.UsePolicy::Copyable,
    authority_id: None,
  }
  let mini_reg = @pv.PrimitiveRegistry::new("mini-v1")
  mini_reg.register({
    id: "step_left",
    clause_id: "C-L",
    kind: @pv.PrimitiveKind::Operation,
    inputs: [pub_p],
    outputs: [pub_p],
    effect_slots: [@pv.EffectKind::WriteState("ledger")],
  })
  mini_reg.register({
    id: "step_right",
    clause_id: "C-R",
    kind: @pv.PrimitiveKind::Operation,
    inputs: [pub_p],
    outputs: [pub_p],
    effect_slots: [@pv.EffectKind::WriteState("ledger")],
  })
  let mini_prof = try {
    @pv.ProtocolProfile::new("mini", "1", ["step_left", "step_right"], [], [])
  } catch {
    _ => fail("mini_prof failed")
  }

  // SF-CAT-16: Distinct aliases ("slot_a" vs "slot_b") -> 2 distinct rails; shared alias -> 1 ordered rail!
  let t_distinct = @pv.ProtocolTerm::Seq(
    @pv.ProtocolTerm::Step("step_left", ["slot_a"]),
    @pv.ProtocolTerm::Step("step_right", ["slot_b"]),
  )
  let c_dist = try {
    @pv.elaborate("dist-alias", t_distinct, mini_prof, mini_reg)
  } catch {
    _ => fail("elaborate dist-alias failed")
  }
  let v_dist = match string_diagram_from_checked(c_dist, mini_prof, mini_reg, term=Some(t_distinct)) {
    Ok(v) => v
    Err(e) => fail("v_dist failed: " + e.message())
  }
  assert_eq(v_dist.state_rail_schedules().length(), 2)
  assert_eq(v_dist.state_rail_schedules()[0].rail_name, "slot_a")
  assert_eq(v_dist.state_rail_schedules()[1].rail_name, "slot_b")
  // Fallback parity for distinct aliases!
  let v_dist_fb = match string_diagram_from_checked(c_dist, mini_prof, mini_reg) {
    Ok(v) => v
    Err(e) => fail("v_dist fallback failed: " + e.message())
  }
  assert_eq(v_dist_fb.semantic_digest(), v_dist.semantic_digest())

  let t_shared = @pv.ProtocolTerm::Seq(
    @pv.ProtocolTerm::Step("step_left", ["slot_a"]),
    @pv.ProtocolTerm::Step("step_right", ["slot_a"]),
  )
  let c_sh = try {
    @pv.elaborate("shared-alias", t_shared, mini_prof, mini_reg)
  } catch {
    _ => fail("elaborate shared-alias failed")
  }
  let v_sh = match string_diagram_from_checked(c_sh, mini_prof, mini_reg, term=Some(t_shared)) {
    Ok(v) => v
    Err(e) => fail("v_sh failed: " + e.message())
  }
  assert_eq(v_sh.state_rail_schedules().length(), 1)
  assert_eq(v_sh.state_rail_schedules()[0].rail_name, "slot_a")
  assert_eq(v_sh.state_rail_schedules()[0].ordered_cell_ids.length(), 2)

  // SF-CAT-15: Branch term rejected on single-diagram API and preserved as 2 cases on branch API!
  let t_br = @pv.ProtocolTerm::Branch(
    "choice",
    @pv.ProtocolTerm::Step("step_left", ["slot_a"]),
    @pv.ProtocolTerm::Step("step_right", ["slot_b"]),
  )
  let c_br = try {
    @pv.elaborate("branch-test", t_br, mini_prof, mini_reg)
  } catch {
    _ => fail("elaborate branch failed")
  }
  match string_diagram_from_checked(c_br, mini_prof, mini_reg, term=Some(t_br)) {
    Err(UnsupportedBranchTerm("choice")) => ()
    _ => fail("SF-CAT-15: single-diagram API must reject Branch with UnsupportedBranchTerm")
  }
  let cases = match string_diagrams_from_checked_branches(c_br, mini_prof, mini_reg, t_br) {
    Ok(cs) => cs
    Err(e) => fail("SF-CAT-15 multi-branch enumeration failed: " + e.message())
  }
  assert_eq(cases.length(), 2)
  assert_eq(cases[0].0, "choice.left")
  assert_eq(cases[1].0, "choice.right")
  assert_true(cases[0].1.semantic_digest() != cases[1].1.semantic_digest())
}

///|
test "SF-CAT-18, SF-CAT-19, SF-CAT-20 & Audit SF-CAT-18/20/21/27: RFC 8259 JSON escapes, C0 XML/JSON safety, injective SVG IDs, scoped styles, and foreign overlay rejection" {
  // SF-CAT-18: Unicode escape \u00e9, \f, and UTF-16 surrogate pair \uD83D\uDD12 decode identically to literal UTF-8!
  let j_esc = "{\"id\":\"esc-demo\",\"title\":\"Caf\\u00e9 \\uD83D\\uDD12\\f\",\"inputs\":[],\"outputs\":[],\"cells\":[],\"wires\":[]}"
  let j_lit = "{\"id\":\"esc-demo\",\"title\":\"Café 🔒\\u000c\",\"inputs\":[],\"outputs\":[],\"cells\":[],\"wires\":[]}"
  let r_esc = validate_custom_smc(j_esc)
  let r_lit = validate_custom_smc(j_lit)
  assert_true(r_esc.contains("\"ok\":true"))
  assert_eq(r_esc, r_lit)

  // SF-CAT-18 & Audit SF-CAT-21: Invalid escape, lone surrogate, unknown visibility/kind/box_class fail closed!
  assert_true(validate_custom_smc("{\"id\":\"bad\",\"title\":\"a\\xb\",\"inputs\":[],\"outputs\":[],\"cells\":[],\"wires\":[]}").contains("\"ok\":false"))
  assert_true(validate_custom_smc("{\"id\":\"bad\",\"title\":\"\\uD800\",\"inputs\":[],\"outputs\":[],\"cells\":[],\"wires\":[]}").contains("\"ok\":false"))
  assert_true(validate_custom_smc("{\"id\":\"bad\",\"inputs\":[{\"name\":\"x\",\"type\":\"T\",\"discipline\":\"Cartesian\",\"visibility\":\"TopSecret\"}],\"outputs\":[],\"cells\":[],\"wires\":[]}").contains("\"ok\":false"))
  assert_true(validate_custom_smc("{\"id\":\"bad\",\"inputs\":[],\"outputs\":[],\"cells\":[{\"id\":\"c\",\"label\":\"C\",\"kind\":\"BogusKind\",\"inputs\":[],\"outputs\":[]}],\"wires\":[]}").contains("\"ok\":false"))
  assert_true(validate_custom_smc("{\"id\":\"bad\",\"inputs\":[],\"outputs\":[],\"cells\":[{\"id\":\"c\",\"label\":\"C\",\"kind\":\"Morphism\",\"box_class\":\"BogusClass\",\"inputs\":[],\"outputs\":[]}],\"wires\":[]}").contains("\"ok\":false"))

  // SF-CAT-19 & Audit SF-CAT-27: Every C0 code point 0x00..0x1F + </script>& safely escaped in JSON & XML 1.0 SVG!
  let c0_sb = StringBuilder()
  for code = 0; code < 32; code = code + 1 {
    c0_sb.write_char(code.unsafe_to_char())
  }
  c0_sb.write_string("</script>&<>")
  let c0_str = c0_sb.to_string()
  let j_c0 = escape_json_str(c0_str)
  assert_true(!j_c0.contains("<"))
  assert_true(!j_c0.contains(">"))
  assert_true(!j_c0.contains("&"))
  for ch in j_c0 {
    assert_true(ch.to_int() >= 0x20)
  }
  let x_c0 = escape_xml_str(c0_str)
  for ch in x_c0 {
    let cp = ch.to_int()
    assert_true(cp == 0x09 || cp == 0x0A || cp == 0x0D || cp >= 0x20)
  }

  // SF-CAT-20 & Audit SF-CAT-18: `demo/a` vs `demo_a` AND two instances of same diagram have disjoint SVG IDs and scoped <style>!
  assert_true(encode_svg_id_injective("demo/a") != encode_svg_id_injective("demo_a"))
  let d_slash = id_diagram([], binding=DiagramBinding::standalone("demo/a", "T", "S", "D"))
  let d_under = id_diagram([], binding=DiagramBinding::standalone("demo_a", "T", "S", "D"))
  let v_slash = match validate_string_diagram(d_slash) {
    Ok(v) => v
    Err(_) => fail("v_slash failed")
  }
  let v_under = match validate_string_diagram(d_under) {
    Ok(v) => v
    Err(_) => fail("v_under failed")
  }
  let svg_slash = render_svg(String(v_slash), Midnight)
  let svg_under = render_svg(String(v_under), Midnight)
  let id_slash = build_svg_root_id("demo/a", Midnight, "", None, false)
  let id_under = build_svg_root_id("demo_a", Midnight, "", None, false)
  assert_true(id_slash != id_under)
  assert_true(svg_slash.contains("id=\"" + id_slash + "\""))
  assert_true(svg_under.contains("id=\"" + id_under + "\""))
  assert_true(svg_slash.contains("<style>#" + id_slash + " "))
  assert_true(svg_under.contains("<style>#" + id_under + " "))
  let inst1 = render_svg_ex(String(v_slash), Midnight, instance_prefix="inst-1", inline_mode=true)
  let inst2 = render_svg_ex(String(v_slash), Midnight, instance_prefix="inst-2", inline_mode=true)
  assert_true(inst1 != inst2)
  assert_true(inst1.contains("id=\"sf-p6xinst-1-"))
  assert_true(inst2.contains("id=\"sf-p6xinst-2-"))

  // Audit SF-CAT-20: Foreign overlay with mismatched base_semantic_digest rejected and never rendered!
  let p_rcb = match find_atlas_preset("ecdsa-projective-rcb") {
    Ok(p) => p
    Err(_) => fail("missing rcb")
  }
  let p_bls = match find_atlas_preset("bls-bilinear-pairing") {
    Ok(p) => p
    Err(_) => fail("missing bls")
  }
  let foreign_ov = p_bls.overlays[0]
  match validate_counterfactual_overlay(p_rcb.diagram, foreign_ov) {
    Err(BindingMismatch(_)) => ()
    _ => fail("Audit SF-CAT-20: foreign overlay must fail validate_counterfactual_overlay")
  }
  let svg_foreign = render_svg(p_rcb.diagram, Midnight, overlays=[foreign_ov], show_counterfactual_id=Some(foreign_ov.id))
  assert_true(!svg_foreign.contains("data-cat-kind=\"counterfactual\""))
  let json_foreign = encode_diagram_json_string(p_rcb.diagram, overlays=[foreign_ov])
  assert_true(json_foreign.contains("\"counterfactual_overlays\":[]"))
}

///|
test "Part B: width-budgeted reflow (0, 1152, 672, 280), dual-mode inline/standalone, continuation chips, and semantic_digest invariance" {
  let presets = match all_atlas_presets() {
    Ok(ps) => ps
    Err(e) => fail("all_atlas_presets failed: " + e.message())
  }
  for p in presets {
    let base_digest = p.diagram.semantic_digest().to_hex()
    for budget in [0, 1152, 672, 280] {
      let svg_inline = render_svg_ex(
        p.diagram,
        Midnight,
        overlays=p.overlays,
        width_budget=budget,
        instance_prefix="mount-" + budget.to_string(),
        inline_mode=true,
      )
      // Inline mode: ZERO <style>, ZERO inline style=, carries data-sf-reflow="1" and exact digest
      assert_true(!svg_inline.contains("<style>"))
      assert_true(!svg_inline.contains(" style=\""))
      assert_true(svg_inline.contains("data-sf-reflow=\"1\""))
      assert_true(svg_inline.contains("data-cat-digest=\"" + base_digest + "\""))
      if budget > 0 {
        assert_true(svg_inline.contains("width=\"" + budget.to_string() + "\""))
      }

      // Standalone mode: self-contained scoped <style>
      let svg_standalone = render_svg_ex(
        p.diagram,
        Vellum,
        overlays=p.overlays,
        width_budget=budget,
        instance_prefix="dl-" + budget.to_string(),
        inline_mode=false,
      )
      assert_true(svg_standalone.contains("<style>#sf-"))
      assert_true(!svg_standalone.contains("data-sf-reflow=\"1\""))
    }
  }

  // Band-wrapped wide SMC (`ecdsa-smc-custody` at 1152 and 672) emits paired continuation chips!
  let smc_1152 = render_preset_svg_ex("ecdsa-smc-custody", "midnight", "", 1152, "test-1152", true)
  assert_true(smc_1152.contains("data-sf-kind=\"continuation-chip\""))
  assert_true(smc_1152.contains("BAND 1 /"))
  let smc_280 = render_preset_svg_ex("ecdsa-smc-custody", "midnight", "", 280, "test-280", true)
  assert_true(smc_280.contains("width=\"280\""))
  assert_true(smc_280.contains("Boundary Inputs"))
}
