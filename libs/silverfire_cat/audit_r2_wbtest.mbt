///|
/// Round-2 Bounded-Audit Closure Test Suite:
/// Dedicated regression tests for ALL 12 merged Round-2 admissible roots
/// (`R2-01`..`R2-11` + `R2-F1`..`R2-F4`), including the
/// exact reproducers (`R2-A1`, `R2-A2`, `R2-A3`, `R2-B1`, `R2-B2`).

///|
fn r2_mk_pinned(
  kind : EvidenceKind,
  id : String,
  claim : String,
  target : String,
  b : DiagramBinding,
  stmt : @ct.Digest32,
  body : Bytes,
) -> (EvidenceRef, PinnedArtifactEntry) {
  let sha = @pv.sha256_bytes(body)
  let ent : PinnedArtifactEntry = {
    lane: kind,
    claim_id: claim,
    target_id: target,
    source_path: "r2-test/" + id,
    artifact_sha256: sha,
    statement_digest: stmt.to_hex(),
    trusted_revision_digest: b.revision_digest.to_hex(),
    status_verified: true,
  }
  let reg = TrustedArtifactRegistry::from_verified_entries([ent])
  let rec = match
    verify_artifact_receipt(
      reg,
      kind,
      id,
      claim,
      target,
      b.revision_digest,
      stmt,
      body,
      "r2-test/" + id,
      "verified " + id,
    ) {
    Ok(r) => r.to_evidence_ref()
    Err(_) => make_evidence(Assumption, "err", "err", "err")
  }
  (rec, ent)
}

///|
test "R2-01 + R2-F1 (Audit R2-A1): full acyclic congruence closure AND cyclic/budget fail-closed InconclusiveCommutativity" {
  let b = DiagramBinding::standalone("r2-01", "r2-01", "r2-01", "test")
  let ev_nc = make_evidence(MultiOracle, "CE", "test", "witness")
  let st = fn(id : String, s : String, t : String) -> String {
    canonical_arrow_step_identity(id, s, Atom(s).canonical_string(), t, Atom(t).canonical_string(), ArrowKind::Morphism.label(), id)
  }
  let stmt_e1 = canonical_commutative_face_statement_digest(b.diagram_id, CategoryKind::Set.canonical_string(), "e1", "p=qrs", [st("p", "A", "B")], [st("q", "A", "X"), st("r", "X", "Y"), st("s", "Y", "B")])
  let stmt_e2 = canonical_commutative_face_statement_digest(b.diagram_id, CategoryKind::Set.canonical_string(), "e2", "st=u", [st("s", "Y", "B"), st("t", "B", "C")], [st("u", "Y", "C")])
  let stmt_loop = canonical_commutative_face_statement_digest(b.diagram_id, CategoryKind::Set.canonical_string(), "eq_loop", "b=aa", [st("b", "X", "X")], [st("a", "X", "X"), st("a", "X", "X")])
  let stmt_deep = canonical_commutative_face_statement_digest(b.diagram_id, CategoryKind::Set.canonical_string(), "eq_deep", "b=aa", [st("b", "X", "X")], [st("a", "X", "X"), st("a", "X", "X")])
  let (ev_e1, ent_e1) = r2_mk_pinned(Lean4, "EV-E1", "e1", b.diagram_id, b, stmt_e1, b"proof-e1")
  let (ev_e2, ent_e2) = r2_mk_pinned(Lean4, "EV-E2", "e2", b.diagram_id, b, stmt_e2, b"proof-e2")
  let (ev_loop, ent_loop) = r2_mk_pinned(Lean4, "EV-LOOP", "eq_loop", b.diagram_id, b, stmt_loop, b"proof-loop")
  let (ev_deep, ent_deep) = r2_mk_pinned(Lean4, "EV-DEEP", "eq_deep", b.diagram_id, b, stmt_deep, b"proof-deep")
  let reg = TrustedArtifactRegistry::from_verified_entries([ent_e1, ent_e2, ent_loop, ent_deep])

  let o = fn(id : String, c : Int) -> CommObject {
    { id, label: id, ty: Atom(id), grid_col: c, grid_row: 0 }
  }
  let a = fn(id : String, s : String, t : String) -> CommArrow {
    { id, source_id: s, target_id: t, label: id, kind: Morphism, evidence: [] }
  }

  // 1. Audit R2-A1 exact reproducer: p=q;r;s, s;t=u, p;t != q;r;u (passes through len-4 q;r;s;t!)
  // MUST return ContradictoryWitness under EVERY face permutation!
  let faces_a1 : Array[CommFace] = [
    { id: "e1", label: "p=qrs", left_path: ["p"], right_path: ["q", "r", "s"], status: Commutes(ev_e1) },
    { id: "e2", label: "st=u", left_path: ["s", "t"], right_path: ["u"], status: Commutes(ev_e2) },
    { id: "nc", label: "pt!=qru", left_path: ["p", "t"], right_path: ["q", "r", "u"], status: NonCommuting({ counterexample_summary: "x", evidence: ev_nc }) },
  ]
  let d_a1 : CommutativeDiagram = {
    binding: b,
    category: Set,
    objects: [o("A", 0), o("X", 1), o("Y", 2), o("B", 3), o("C", 4)],
    arrows: [
      a("p", "A", "B"),
      a("q", "A", "X"),
      a("r", "X", "Y"),
      a("s", "Y", "B"),
      a("t", "B", "C"),
      a("u", "Y", "C"),
    ],
    faces: faces_a1,
    universals: [],
  }
  match validate_commutative_diagram(d_a1, registry=reg) {
    Err(ContradictoryWitness(_, "nc")) => ()
    Err(e) => fail("R2-A1 unexpected error: " + e.code())
    Ok(_) => fail("R2-A1: contradictory witness p;t != q;r;u MUST NOT be accepted")
  }
  match validate_commutative_diagram({ ..d_a1, faces: faces_a1.rev() }, registry=reg) {
    Err(ContradictoryWitness(_, "nc")) => ()
    Err(e) => fail("R2-A1 reversed unexpected error: " + e.code())
    Ok(_) => fail("R2-A1 reversed MUST fail ContradictoryWitness")
  }

  // 2. Audit R2-01 exact reproducer: self-loops a, b : X -> X with [b]=[a,a] and [a,b] != [b,a]!
  let d_sol_loop : CommutativeDiagram = {
    binding: b,
    category: Set,
    objects: [o("X", 0)],
    arrows: [a("a", "X", "X"), a("b", "X", "X")],
    faces: [
      { id: "eq_loop", label: "b=aa", left_path: ["b"], right_path: ["a", "a"], status: Commutes(ev_loop) },
      { id: "nc_loop", label: "ab!=ba", left_path: ["a", "b"], right_path: ["b", "a"], status: NonCommuting({ counterexample_summary: "x", evidence: ev_nc }) },
    ],
    universals: [],
  }
  match validate_commutative_diagram(d_sol_loop, registry=reg) {
    Err(ContradictoryWitness(_, "nc_loop")) => ()
    Err(InconclusiveCommutativity(_, _)) => ()
    Err(e) => fail("R2-01 loop unexpected error: " + e.code())
    Ok(_) => fail("R2-01: loop contradiction [b]=[a,a], [a,b]!=[b,a] MUST NOT return Ok")
  }

  // 3. Unbounded cyclic truncation MUST fail closed with InconclusiveCommutativity (never silently return Ok!)
  let d_cyclic_trunc : CommutativeDiagram = {
    binding: b,
    category: Set,
    objects: [o("X", 0)],
    arrows: [a("a", "X", "X"), a("b", "X", "X"), a("c", "X", "X")],
    faces: [
      { id: "eq_deep", label: "b=aa", left_path: ["b"], right_path: ["a", "a"], status: Commutes(ev_deep) },
      { id: "nc_deep", label: "a!=c", left_path: ["a"], right_path: ["c"], status: NonCommuting({ counterexample_summary: "x", evidence: ev_nc }) },
    ],
    universals: [],
  }
  match validate_commutative_diagram(d_cyclic_trunc, registry=reg) {
    Err(InconclusiveCommutativity("nc_deep", _)) => ()
    Err(e) => fail("R2-01 cyclic truncation expected InconclusiveCommutativity, got " + e.code())
    Ok(_) => fail("R2-01: cyclic truncated closure MUST fail closed, never return Ok")
  }
}

///|
test "R2-02 (Critical): reject metadata-only / wrong-artifact / unverified receipts; accept real verified artifact bytes" {
  let b = DiagramBinding::standalone("r2-02", "r2-02", "r2-02", "test")
  let real_proof_bytes = b"theorem ecdsa_valid : True := trivial\n"
  let tampered_bytes = b"theorem ecdsa_valid : True := sorry\n"
  let real_sha = @pv.sha256_bytes(real_proof_bytes)
  let stmt_real = canonical_assurance_row_statement_digest(
    b.diagram_id,
    "CLAIM-REAL",
    "Claim",
    AssuranceStatus::Proved.label(),
    EvidenceKind::Lean4.label(),
  )
  let stmt_pending = canonical_assurance_row_statement_digest(
    b.diagram_id,
    "CLAIM-PENDING",
    "Claim",
    AssuranceStatus::Proved.label(),
    EvidenceKind::Lean4.label(),
  )

  let reg = TrustedArtifactRegistry::from_verified_entries([
    {
      lane: Lean4,
      claim_id: "CLAIM-REAL",
      target_id: "tgt-1",
      source_path: "spec/real.lean",
      artifact_sha256: real_sha,
      statement_digest: stmt_real.to_hex(),
      trusted_revision_digest: b.revision_digest.to_hex(),
      status_verified: true,
    },
    {
      lane: Lean4,
      claim_id: "CLAIM-PENDING",
      target_id: "tgt-1",
      source_path: "spec/pending.lean",
      artifact_sha256: real_sha,
      statement_digest: stmt_pending.to_hex(),
      trusted_revision_digest: b.revision_digest.to_hex(),
      status_verified: false,
    },
  ])

  // 1. Metadata-only forged receipt (hashing metadata instead of real artifact!) MUST FAIL against repo_default AND custom reg!
  let meta_fake = make_verified_receipt(
    Lean4,
    "FAKE-1",
    "CLAIM-REAL",
    "tgt-1",
    b.revision_digest,
    @pv.sha256_utf8("metadata-only-fake-hash"),
    stmt_real,
    "spec/real.lean",
    "forged from metadata",
  )
  let mk_assur = fn(claim : String, ev : EvidenceRef) -> AssuranceDiagram {
    {
      binding: b,
      lanes: [(Lean4, "Lean4")],
      rows: [
        { id: "r1", claim_id: claim, target_id: "tgt-1", label: "Claim", disposition: PrimaryLane(Lean4), evidence: [ev] },
      ],
      entailments: [],
      dependencies: [],
    }
  }
  match validate_assurance_diagram(mk_assur("CLAIM-REAL", meta_fake), registry=reg) {
    Err(UnverifiedEvidence("r1", _)) => ()
    _ => fail("R2-02: metadata-hashed fake receipt MUST fail UnverifiedEvidence")
  }
  match validate_assurance_diagram(mk_assur("CLAIM-REAL", meta_fake)) {
    Err(UnverifiedEvidence("r1", _)) => ()
    _ => fail("R2-02: unregistered claim MUST fail against repo_default()")
  }

  // 2. Wrong artifact bytes rejected by verify_artifact_receipt!
  match verify_artifact_receipt(reg, Lean4, "REC-BAD", "CLAIM-REAL", "tgt-1", b.revision_digest, stmt_real, tampered_bytes, "spec/real.lean", "tampered") {
    Err(UnverifiedEvidence("REC-BAD", _)) => ()
    _ => fail("R2-02: tampered artifact bytes MUST fail verify_artifact_receipt")
  }

  // 3. status_verified = false entry rejected even with matching bytes!
  match verify_artifact_receipt(reg, Lean4, "REC-PEND", "CLAIM-PENDING", "tgt-1", b.revision_digest, stmt_pending, real_proof_bytes, "spec/pending.lean", "pending") {
    Err(UnverifiedEvidence("REC-PEND", _)) => ()
    _ => fail("R2-02: status_verified=false entry MUST fail verify_artifact_receipt")
  }

  // 4. Genuine verified artifact bytes produce opaque VerifiedEvidenceReceipt accepted by validator!
  let good_rec = match verify_artifact_receipt(reg, Lean4, "REC-OK", "CLAIM-REAL", "tgt-1", b.revision_digest, stmt_real, real_proof_bytes, "spec/real.lean", "real proof") {
    Ok(r) => r.to_evidence_ref()
    Err(e) => fail("R2-02 valid receipt failed: " + e.message())
  }
  assert_true(validate_assurance_diagram(mk_assur("CLAIM-REAL", good_rec), registry=reg) is Ok(_))
}

///|
test "R2-03 + R2-F2 (Audit R2-A2): Effect wire into Feedback SCC, unresolved guard/init, and dual-loop single-Feedback rejection" {
  let cart = CatPort::make("x", Atom("State"), Cartesian, visibility=Public)
  let eff = CatPort::make("st", Atom("NonceStore"), Effect, visibility=Public)
  assert_eq(eff.multiplicity, One)
  let b = DiagramBinding::standalone("r2-fb", "fb", "fb", "test")
  let fb_doc = DiagramDoctrine::with_feedback_guards([("max_3", "s0", Atom("State"))])
  let valid_spec : FeedbackSpec = {
    guard_predicate: "max_3",
    init_state_expr: "s0",
    state_carrier: Atom("State"),
    return_input_port: 1,
    feedback_output_port: 0,
  }

  // 1. Audit R2-A2 exact reproducer: One-multiplicity Effect wire feeding `body` inside Feedback SCC MUST fail FeedbackOnOneUseWire!
  let d_a2 : StringDiagram = {
    binding: b,
    doctrine: fb_doc,
    inputs: [cart, eff],
    outputs: [cart, eff],
    cells: [
      { id: "fb", label: "Guard", kind: Feedback(valid_spec), box_class: Pure, declassifies: false, public_output_deps: [], inputs: [cart, cart], outputs: [cart, cart], evidence: [] },
      { id: "body", label: "Body", kind: Morphism("step", []), box_class: Pure, declassifies: false, public_output_deps: [], inputs: [cart, eff], outputs: [cart, eff], evidence: [] },
    ],
    wires: [
      { id: "w_in", source: BoundaryIn(0), sink: CellIn("fb", 0), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "x" },
      { id: "w_k_in", source: BoundaryIn(1), sink: CellIn("body", 1), ty: eff.ty, discipline: Effect, visibility: Public, label: "k" },
      { id: "w_fwd", source: CellOut("fb", 0), sink: CellIn("body", 0), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "s" },
      { id: "w_back", source: CellOut("body", 0), sink: CellIn("fb", 1), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "s2" },
      { id: "w_out", source: CellOut("fb", 1), sink: BoundaryOut(0), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "out" },
      { id: "w_k_out", source: CellOut("body", 1), sink: BoundaryOut(1), ty: eff.ty, discipline: Effect, visibility: Public, label: "k" },
    ],
  }
  match validate_string_diagram(d_a2) {
    Err(FeedbackOnOneUseWire("fb", "w_k_in")) => ()
    Err(e) => fail("R2-A2 unexpected error: " + e.code())
    Ok(_) => fail("R2-A2: One-multiplicity Effect wire into Feedback SCC MUST fail FeedbackOnOneUseWire")
  }
  match validate_string_diagram(feedback_box("fb0", "FB", "g", "s0", [eff], [eff])) {
    Err(FeedbackOnOneUseWire(_, _)) => ()
    _ => fail("R2-A2 control failed")
  }

  // 2. Audit R2-03a: Unresolved guard ("missing-guard" / "no-state-value") NOT in doctrine.feedback_guards MUST fail InvalidFeedbackSpec!
  let bad_guard_spec : FeedbackSpec = {
    guard_predicate: "missing-guard",
    init_state_expr: "no-state-value",
    state_carrier: Atom("State"),
    return_input_port: 1,
    feedback_output_port: 0,
  }
  let d_unresolved : StringDiagram = {
    binding: b,
    doctrine: fb_doc,
    inputs: [cart],
    outputs: [cart],
    cells: [
      { id: "fb", label: "FB", kind: Feedback(bad_guard_spec), box_class: Pure, declassifies: false, public_output_deps: [], inputs: [cart, cart], outputs: [cart, cart], evidence: [] },
      { id: "id1", label: "Id1", kind: Identity, box_class: Pure, declassifies: false, public_output_deps: [], inputs: [cart], outputs: [cart], evidence: [] },
    ],
    wires: [
      { id: "w0", source: BoundaryIn(0), sink: CellIn("fb", 0), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "in" },
      { id: "w1", source: CellOut("fb", 0), sink: CellIn("id1", 0), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "f" },
      { id: "w2", source: CellOut("id1", 0), sink: CellIn("fb", 1), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "b" },
      { id: "w3", source: CellOut("fb", 1), sink: BoundaryOut(0), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "out" },
    ],
  }
  match validate_string_diagram(d_unresolved) {
    Err(InvalidFeedbackSpec("fb", _)) => ()
    _ => fail("R2-03: unresolved guard/init_state must fail InvalidFeedbackSpec")
  }

  // 3. Audit R2-03b: Two Cartesian identity cells forming TWO return loops through separate ports of ONE Feedback cell!
  // Only designated return_input_port=1 is cut; loop through port 0 remains and MUST fail UnlicensedCycle!
  let d_two_loops : StringDiagram = {
    binding: b,
    doctrine: fb_doc,
    inputs: [],
    outputs: [],
    cells: [
      { id: "fb", label: "FB", kind: Feedback(valid_spec), box_class: Pure, declassifies: false, public_output_deps: [], inputs: [cart, cart], outputs: [cart, cart], evidence: [] },
      { id: "id_a", label: "IdA", kind: Identity, box_class: Pure, declassifies: false, public_output_deps: [], inputs: [cart], outputs: [cart], evidence: [] },
      { id: "id_b", label: "IdB", kind: Identity, box_class: Pure, declassifies: false, public_output_deps: [], inputs: [cart], outputs: [cart], evidence: [] },
    ],
    wires: [
      { id: "w1", source: CellOut("fb", 0), sink: CellIn("id_a", 0), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "a1" },
      { id: "w2", source: CellOut("id_a", 0), sink: CellIn("fb", 1), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "a2" },
      { id: "w3", source: CellOut("fb", 1), sink: CellIn("id_b", 0), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "b1" },
      { id: "w4", source: CellOut("id_b", 0), sink: CellIn("fb", 0), ty: cart.ty, discipline: Cartesian, visibility: Public, label: "b2" },
    ],
  }
  match validate_string_diagram(d_two_loops) {
    Err(UnlicensedCycle(_)) => ()
    Err(e) => fail("R2-03 dual-loop expected UnlicensedCycle, got " + e.code())
    Ok(_) => fail("R2-03: dual loop through non-designated Feedback port MUST fail UnlicensedCycle")
  }
}

///|
test "R2-04 & R2-05: alias-keyed Read/Write shared resource rail & authoritative BridgeVisibilityPolicy (zero prefix heuristics)" {
  let pub_t : @pv.Port = {
    wire: @pv.WireKind::Transcript,
    suite: @ct.CryptoSuite::Sha256,
    domain: "d",
    role: "r",
    context: "ctx",
    use_policy: @pv.UsePolicy::Copyable,
    authority_id: None,
  }

  // R2-04: ReadState("ledger") then WriteState("ledger") on SAME alias "store" -> ONE ordered rail "store"!
  let reg_rw = @pv.PrimitiveRegistry::new("rw-v1")
  reg_rw.register({
    id: "step_read",
    clause_id: "C-RD",
    kind: @pv.PrimitiveKind::Operation,
    inputs: [pub_t],
    outputs: [pub_t],
    effect_slots: [@pv.EffectKind::ReadState("ledger")],
  })
  reg_rw.register({
    id: "step_write",
    clause_id: "C-WR",
    kind: @pv.PrimitiveKind::Operation,
    inputs: [pub_t],
    outputs: [pub_t],
    effect_slots: [@pv.EffectKind::WriteState("ledger")],
  })
  let prof_rw = try {
    @pv.ProtocolProfile::new("rw", "1", ["step_read", "step_write"], [], [])
  } catch {
    _ => fail("prof_rw failed")
  }
  let term_rw = @pv.ProtocolTerm::Seq(
    @pv.ProtocolTerm::Step("step_read", ["store"]),
    @pv.ProtocolTerm::Step("step_write", ["store"]),
  )
  let checked_rw = try {
    @pv.elaborate("rw-proto", term_rw, prof_rw, reg_rw)
  } catch {
    _ => fail("elaborate rw-proto failed")
  }
  let v_rw = match string_diagram_from_checked(checked_rw, prof_rw, reg_rw, term=Some(term_rw)) {
    Ok(v) => v
    Err(e) => fail("R2-04 bridge failed: " + e.message())
  }
  assert_eq(v_rw.state_rail_schedules().length(), 1)
  assert_eq(v_rw.state_rail_schedules()[0].rail_name, "store")
  assert_eq(v_rw.state_rail_schedules()[0].ordered_cell_ids, ["step_read", "step_write"])
  // Verify ReadState & WriteState metadata is preserved on the steps!
  let j_rw = encode_diagram_json_string(String(v_rw))
  assert_true(j_rw.contains("ReadState(ledger)@store"))
  assert_true(j_rw.contains("WriteState(ledger)@store"))

  // R2-05: Neutral-named Opaque("Witness") & Authority("Approver") fail closed as Secret (zero prefix guessing!)
  let p_witness : @pv.Port = { ..pub_t, wire: @pv.WireKind::Opaque("Witness"), use_policy: @pv.UsePolicy::OneUse }
  let p_secret_w : @pv.Port = { ..pub_t, wire: @pv.WireKind::Opaque("SecretWitness"), use_policy: @pv.UsePolicy::OneUse }
  let p_auth_neutral : @pv.Port = { ..pub_t, wire: @pv.WireKind::Authority("Approver"), use_policy: @pv.UsePolicy::OneUse }
  assert_eq(infer_visibility_from_vocab_port(p_witness), Secret)
  assert_eq(infer_visibility_from_vocab_port(p_secret_w), Secret)
  assert_eq(infer_visibility_from_vocab_port(p_auth_neutral), Secret)

  // R2-05: Mixed-output primitive taking Opaque("Witness") -> Public Signature MUST FAIL UnmarkedDeclassification without explicit policy,
  // and PASS ONLY when authoritative BridgeVisibilityPolicy explicitly authorizes declassifies=true!
  let p_sig : @pv.Port = { ..pub_t, wire: @pv.WireKind::Signature }
  let reg_vis = @pv.PrimitiveRegistry::new("vis-v1")
  reg_vis.register({
    id: "reveal_sig",
    clause_id: "C-REV",
    kind: @pv.PrimitiveKind::Consume,
    inputs: [p_witness, pub_t],
    outputs: [p_sig],
    effect_slots: [],
  })
  let prof_vis = try {
    @pv.ProtocolProfile::new("vis", "1", ["reveal_sig"], [], [])
  } catch {
    _ => fail("prof_vis failed")
  }
  let term_vis = @pv.ProtocolTerm::Step("reveal_sig", [])
  let checked_vis = try {
    @pv.elaborate("vis-proto", term_vis, prof_vis, reg_vis)
  } catch {
    _ => fail("elaborate vis-proto failed")
  }
  // Without authoritative policy -> fails closed with UnmarkedDeclassification!
  match string_diagram_from_checked(checked_vis, prof_vis, reg_vis, term=Some(term_vis)) {
    Err(UnmarkedDeclassification("reveal_sig")) => ()
    Err(e) => fail("R2-05 expected UnmarkedDeclassification, got " + e.code())
    Ok(_) => fail("R2-05: undeclared Opaque('Witness') -> Public output MUST fail without explicit policy")
  }
  // With explicit authoritative declassification policy -> passes!
  let auth_flows : Map[String, StepFlowPolicy] = Map([])
  auth_flows.set("reveal_sig", { declassifies: true, public_output_deps: [] })
  let auth_pol : BridgeVisibilityPolicy = { port_visibilities: Map([]), step_flows: auth_flows }
  assert_true(
    string_diagram_from_checked(
      checked_vis,
      prof_vis,
      reg_vis,
      term=Some(term_vis),
      visibility_policy=auth_pol,
    ) is Ok(_),
  )
}

///|
test "R2-06, R2-07 & R2-F3 (Audit R2-A3): strict JSON primitive types & full XML 1.0 Char production" {
  // R2-06: Wrong primitive types on semantic fields MUST fail InvalidCustomJson (NEVER default!)
  let bad_kind_int = "{\"id\":\"t\",\"inputs\":[],\"outputs\":[],\"cells\":[{\"id\":\"c\",\"kind\":17,\"inputs\":[],\"outputs\":[]}],\"wires\":[]}"
  let r_k = validate_custom_smc(bad_kind_int)
  assert_true(r_k.contains("\"ok\":false"))
  assert_true(r_k.contains("\"error_code\":\"InvalidCustomJson\""))

  let bad_disc_bool = "{\"id\":\"t\",\"inputs\":[{\"name\":\"x\",\"type\":\"T\",\"discipline\":true}],\"outputs\":[{\"name\":\"x\",\"type\":\"T\",\"discipline\":true}],\"cells\":[],\"wires\":[{\"id\":\"w\",\"source\":{\"kind\":\"BoundaryIn\",\"port\":0},\"sink\":{\"kind\":\"BoundaryOut\",\"port\":0},\"type\":\"T\",\"discipline\":true}]}"
  let r_d = validate_custom_smc(bad_disc_bool)
  assert_true(r_d.contains("\"ok\":false"))
  assert_true(r_d.contains("\"error_code\":\"InvalidCustomJson\""))

  let bad_declass_str = "{\"id\":\"t\",\"inputs\":[],\"outputs\":[],\"cells\":[{\"id\":\"c\",\"kind\":\"Morphism\",\"declassifies\":\"yes\",\"inputs\":[],\"outputs\":[]}],\"wires\":[]}"
  assert_true(validate_custom_smc(bad_declass_str).contains("\"error_code\":\"InvalidCustomJson\""))

  // R2-07 + R2-F3 (Audit R2-A3): U+FFFE and U+FFFF replaced with U+FFFD in escape_xml_str!
  let s = escape_xml_str("a\u{FFFE}b\u{FFFF}c")
  assert_true(!s.contains("\u{FFFE}") && !s.contains("\u{FFFF}"))
  assert_true(s.contains("\u{FFFD}"))

  // Custom SMC title containing \uFFFE and cell label containing \uFFFF produce XML-1.0-valid SVG without U+FFFE/U+FFFF!
  let fffe_json = "{\"id\":\"fffe\",\"title\":\"T\\uFFFE\",\"inputs\":[],\"outputs\":[],\"cells\":[{\"id\":\"c\",\"label\":\"L\\uFFFF\",\"kind\":\"Morphism\",\"inputs\":[],\"outputs\":[]}],\"wires\":[]}"
  let fffe_res = validate_custom_smc(fffe_json)
  assert_true(fffe_res.contains("\"ok\":true"))
  assert_true(!fffe_res.contains("\u{FFFE}") && !fffe_res.contains("\u{FFFF}"))
  match JParser::new(fffe_res).parse_val() {
    Ok(JObj(obj)) =>
      match obj.get("svg_midnight") {
        Some(JStr(svg_mid)) => {
          assert_true(!svg_mid.contains("\u{FFFE}") && !svg_mid.contains("\u{FFFF}"))
          assert_true(svg_mid.contains("\u{FFFD}"))
        }
        _ => fail("expected svg_midnight string in custom SMC response")
      }
    _ => fail("expected JSON object from validate_custom_smc")
  }

  // Raw unpaired UTF-16 surrogate in validate_custom_smc MUST fail closed with InvalidCustomJson,
  // and escape_xml_str MUST replace lone UTF-16 surrogates with U+FFFD!
  let lone_hi = String::from_array([(0xD800).unsafe_to_char()])
  assert_eq(lone_hi.code_unit_at(0).to_int(), 0xD800)
  assert_eq(escape_xml_str("T" + lone_hi + "x"), "T\u{FFFD}x")
  assert_eq(escape_json_str("T" + lone_hi + "x"), "T\\ufffdx")
  let lone_json = "{\"id\":\"lone\",\"title\":\"T" + lone_hi + "x\",\"inputs\":[],\"outputs\":[],\"cells\":[],\"wires\":[]}"
  let lone_res = validate_custom_smc(lone_json)
  assert_true(lone_res.contains("\"ok\":false"))
  assert_true(lone_res.contains("\"error_code\":\"InvalidCustomJson\""))
}

///|
test "R2-08, R2-09 & R2-11: strictly injective SVG root IDs, wire-only vertical SMC connectors, and Morphism effect-to-rail consistency" {
  // R2-08: ("a", "b-c") vs ("a-b", "c") produce strictly disjoint root IDs & derived <defs> IDs!
  let id1 = build_svg_root_id("b-c", Midnight, "a", None, true)
  let id2 = build_svg_root_id("c", Midnight, "a-b", None, true)
  assert_true(id1 != id2)
  let id_mid = build_svg_root_id("demo", Midnight, "m1", None, true)
  let id_vel = build_svg_root_id("demo", Vellum, "m1", None, true)
  assert_true(id_mid != id_vel)

  // R2-09a: Independent tensor of two 1-port Identity cells at width_budget=280 MUST emit ZERO inter-cell marker-end arrows!
  let p_a = CatPort::make("a", Atom("A"), Cartesian, visibility=Public)
  let p_b = CatPort::make("b", Atom("B"), Cartesian, visibility=Public)
  let b = DiagramBinding::standalone("indep-tensor", "Indep", "Indep", "test")
  let id_a : StringDiagram = {
    binding: b,
    doctrine: DiagramDoctrine::substructural_smc(),
    inputs: [p_a],
    outputs: [p_a],
    cells: [{ id: "id_a", label: "IdA", kind: Identity, box_class: Pure, declassifies: false, public_output_deps: [], inputs: [p_a], outputs: [p_a], evidence: [] }],
    wires: [
      { id: "wa0", source: BoundaryIn(0), sink: CellIn("id_a", 0), ty: p_a.ty, discipline: Cartesian, visibility: Public, label: "a" },
      { id: "wa1", source: CellOut("id_a", 0), sink: BoundaryOut(0), ty: p_a.ty, discipline: Cartesian, visibility: Public, label: "a" },
    ],
  }
  let id_b : StringDiagram = {
    binding: b,
    doctrine: DiagramDoctrine::substructural_smc(),
    inputs: [p_b],
    outputs: [p_b],
    cells: [{ id: "id_b", label: "IdB", kind: Identity, box_class: Pure, declassifies: false, public_output_deps: [], inputs: [p_b], outputs: [p_b], evidence: [] }],
    wires: [
      { id: "wb0", source: BoundaryIn(0), sink: CellIn("id_b", 0), ty: p_b.ty, discipline: Cartesian, visibility: Public, label: "b" },
      { id: "wb1", source: CellOut("id_b", 0), sink: BoundaryOut(0), ty: p_b.ty, discipline: Cartesian, visibility: Public, label: "b" },
    ],
  }
  let tens = match tensor(id_a, id_b, binding=Some(b)) {
    Ok(d) => d
    Err(e) => fail("tensor failed: " + e.message())
  }
  let v_tens = match validate_string_diagram(tens) {
    Ok(v) => v
    Err(e) => fail("validate tensor failed: " + e.message())
  }
  let svg_indep_280 = render_svg_ex(String(v_tens), Midnight, width_budget=280, instance_prefix="t1", inline_mode=true)
  assert_true(!svg_indep_280.contains("marker-end="))

  // R2-09b: Fan-out skipping a stage (A -> B, A -> C, B -> C) emits paired continuation chips for A -> C!
  let skip_diag : StringDiagram = {
    binding: b,
    doctrine: DiagramDoctrine::substructural_smc(),
    inputs: [p_a],
    outputs: [p_a],
    cells: [
      { id: "cA", label: "FanA", kind: CopySpider, box_class: Pure, declassifies: false, public_output_deps: [], inputs: [p_a], outputs: [p_a, p_a], evidence: [] },
      { id: "cB", label: "MidB", kind: Morphism("mid", []), box_class: Pure, declassifies: false, public_output_deps: [], inputs: [p_a], outputs: [p_a], evidence: [] },
      { id: "cC", label: "JoinC", kind: Morphism("join", []), box_class: Pure, declassifies: false, public_output_deps: [], inputs: [p_a, p_a], outputs: [p_a], evidence: [] },
    ],
    wires: [
      { id: "w_in", source: BoundaryIn(0), sink: CellIn("cA", 0), ty: p_a.ty, discipline: Cartesian, visibility: Public, label: "a" },
      { id: "w_ab", source: CellOut("cA", 0), sink: CellIn("cB", 0), ty: p_a.ty, discipline: Cartesian, visibility: Public, label: "ab" },
      { id: "w_ac_skip", source: CellOut("cA", 1), sink: CellIn("cC", 1), ty: p_a.ty, discipline: Cartesian, visibility: Public, label: "skip_ac" },
      { id: "w_bc", source: CellOut("cB", 0), sink: CellIn("cC", 0), ty: p_a.ty, discipline: Cartesian, visibility: Public, label: "bc" },
      { id: "w_out", source: CellOut("cC", 0), sink: BoundaryOut(0), ty: p_a.ty, discipline: Cartesian, visibility: Public, label: "out" },
    ],
  }
  let v_skip = match validate_string_diagram(skip_diag) {
    Ok(v) => v
    Err(e) => fail("validate skip_diag failed: " + e.message())
  }
  let svg_skip_280 = render_svg_ex(String(v_skip), Midnight, width_budget=280, instance_prefix="t2", inline_mode=true)
  assert_true(svg_skip_280.contains("data-sf-id=\"cont-out-w_ac_skip\""))
  assert_true(svg_skip_280.contains("data-sf-id=\"cont-in-w_ac_skip\""))

  // R2-11: Two disconnected Morphism cells declaring effect ["journal"] under disjoint Effectful(["rail-a"]) vs Effectful(["rail-b"]) MUST FAIL!
  let m1 = morphism_box("m1", "M1", "op1", ["journal"], [p_a], [p_a], box_class=Some(Effectful(["rail-a"])), binding=b)
  let m2 = morphism_box("m2", "M2", "op2", ["journal"], [p_b], [p_b], box_class=Some(Effectful(["rail-b"])), binding=b)
  let par_bad = match tensor(m1, m2, binding=Some(b)) {
    Ok(d) => d
    Err(e) => fail("tensor m1 m2 failed: " + e.message())
  }
  match validate_string_diagram(par_bad) {
    Err(InvalidEffectRail(_, _)) => ()
    Err(e) => fail("R2-11 expected InvalidEffectRail, got " + e.code())
    Ok(_) => fail("R2-11: mismatched Morphism effects vs Effectful rails MUST fail")
  }
  // Positive control: consistent shared rail in sequential order passes!
  let ok1 = morphism_box("m1", "M1", "op1", ["journal"], [p_a], [p_a], box_class=Some(Effectful(["journal"])), binding=b)
  let ok2 = morphism_box("m2", "M2", "op2", ["journal"], [p_a], [p_a], box_class=Some(Effectful(["journal"])), binding=b)
  let seq_ok = match seq(ok1, ok2, binding=Some(b)) {
    Ok(d) => d
    Err(e) => fail("seq ok failed: " + e.message())
  }
  assert_true(validate_string_diagram(seq_ok) is Ok(_))
}

///|
fn r2_probe_markup(tag : String, vd : ValidatedDiagram) -> String {
  let mut hits = ""
  for wb in [0, 1152, 672, 280] {
    for inl in [false, true] {
      for th in [Theme::Midnight, Theme::Vellum] {
        let svg = render_svg_ex(vd, th, width_budget=wb, instance_prefix="i", inline_mode=inl)
        if svg.contains("<script>") {
          hits = hits + " " + tag + ":wb=" + wb.to_string() + "/inline=" + inl.to_string()
        }
      }
    }
  }
  hits
}

///|
test "R2-F4 (Audit R2-B1 & R2-B2): zero unescaped markup across all 4 diagram families, CategoryKind payloads, widths, themes, and modes" {
  let h = "\"></text><script>alert(1)</script><text x=\""
  let b = DiagramBinding::standalone("r2b", h, h, h)
  let mut hits = ""

  // 1. Audit R2-B1: CommutativeDiagram with hostile CategoryKind::Custom payload
  let cd_custom : CommutativeDiagram = {
    binding: b,
    category: Custom(h),
    objects: [
      { id: "A", label: h, ty: Atom(h), grid_col: 0, grid_row: 0 },
      { id: "B", label: h, ty: Atom(h), grid_col: 1, grid_row: 0 },
    ],
    arrows: [{ id: "f", source_id: "A", target_id: "B", label: h, kind: Morphism, evidence: [] }],
    faces: [],
    universals: [],
  }
  match validate_commutative_diagram(cd_custom) {
    Ok(v) => hits = hits + r2_probe_markup("comm-custom", Commutative(v))
    Err(e) => fail("comm-custom validate failed: " + e.code())
  }

  // 2. Functor with hostile category payloads, labels, and functor name
  let fd : FunctorDiagram = {
    binding: b,
    functor_name: h,
    source_category: Custom(h),
    target_category: StateTransition(h),
    source_objects: [
      { id: "s1", label: h, ty: Atom(h), grid_col: 0, grid_row: 0 },
      { id: "s2", label: h, ty: Atom(h), grid_col: 0, grid_row: 1 },
    ],
    source_arrows: [{ id: "sa", source_id: "s1", target_id: "s2", label: h, kind: Morphism, evidence: [] }],
    target_objects: [
      { id: "t1", label: h, ty: Atom(h), grid_col: 1, grid_row: 0 },
      { id: "t2", label: h, ty: Atom(h), grid_col: 1, grid_row: 1 },
    ],
    target_arrows: [{ id: "ta", source_id: "t1", target_id: "t2", label: h, kind: Morphism, evidence: [] }],
    object_map: [{ source_obj_id: "s1", target_obj_id: "t1" }, { source_obj_id: "s2", target_obj_id: "t2" }],
    arrow_map: [{ source_arrow_id: "sa", target_arrow_id: "ta" }],
    nat_trans: [],
    evidence: [],
  }
  match validate_functor_diagram(fd) {
    Ok(v) => hits = hits + r2_probe_markup("functor", Functor(v))
    Err(e) => fail("functor validate failed: " + e.code())
  }

  // 3. Assurance with hostile strings everywhere
  let stmt_h = canonical_assurance_row_statement_digest(
    b.diagram_id,
    h,
    h,
    AssuranceStatus::Proved.label(),
    EvidenceKind::Lean4.label(),
  )
  let (rc, ent_rc) = r2_mk_pinned(Lean4, h, h, h, b, stmt_h, b"proof-h")
  let reg_h = TrustedArtifactRegistry::from_verified_entries([ent_rc])
  let ev_nc = make_evidence(MultiOracle, h, h, h)
  let ad : AssuranceDiagram = {
    binding: b,
    lanes: [(Lean4, h)],
    rows: [
      { id: h, claim_id: h, target_id: h, label: h, disposition: PrimaryLane(Lean4), evidence: [rc] },
      { id: "bar", claim_id: h, target_id: h, label: h, disposition: NonUpgradableBoundary(h), evidence: [ev_nc] },
      { id: "uns", claim_id: h, target_id: h, label: h, disposition: UnsupportedTarget(h), evidence: [] },
    ],
    entailments: [{ id: h, from_row_id: "bar", to_lane_or_row_id: "uns", label: h, attempts_proof_crossing: false }],
    dependencies: [{ id: h, premise_row_ids: [h], conclusion_row_id: "bar", label: h }],
  }
  match validate_assurance_diagram(ad, registry=reg_h) {
    Ok(v) => hits = hits + r2_probe_markup("assurance", Assurance(v))
    Err(e) => fail("assurance validate failed: " + e.code() + ": " + e.message())
  }

  // 4. String diagram with hostile strings everywhere
  let p_h = CatPort::make(h, Atom(h), Cartesian, visibility=Public)
  let sd = morphism_box(h, h, h, [h], [p_h], [p_h], box_class=Some(Effectful([h])), binding=b)
  match validate_string_diagram(sd) {
    Ok(v) => hits = hits + r2_probe_markup("string", String(v))
    Err(e) => fail("string validate failed: " + e.code())
  }

  if hits != "" {
    fail("R2-F4 unescaped <script> found:" + hits)
  }
}

///|
test "R3-B1-a..d (Critical R2-02 deterministic closure): canonical statement_digest + trusted_revision_digest binding and non-empty target_id enforcement" {
  let sha_ecdsa_lean = digest32_from_hex(repo_manifest_sha256_hex("spec/ecdsa_algebra_proofs.lean")).unwrap()
  let sha_moonprove_rec = digest32_from_hex(repo_manifest_sha256_hex("openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json")).unwrap()

  // Positive control: ALL 8 shipped presets validate Ok under TrustedArtifactRegistry::repo_default()!
  let presets = match all_atlas_presets() {
    Ok(ps) => ps
    Err(e) => fail("R3-B1 positive control failed: " + e.code() + ": " + e.message())
  }
  assert_eq(presets.length(), 9)

  // Extract genuine ecdsa-projective-rcb diagram and pinned ev_l3 receipt
  let rcb_preset = match find_atlas_preset("ecdsa-projective-rcb") {
    Ok(p) => p
    Err(e) => fail("missing ecdsa-projective-rcb: " + e.message())
  }
  let rcb_raw = match rcb_preset.diagram {
    Commutative(vc) => vc.diagram()
    _ => fail("expected CommutativeDiagram for ecdsa-projective-rcb")
  }
  let ev_l3_real = match rcb_raw.faces[0].status {
    Commutes(ev) => ev
    _ => fail("expected Commutes receipt on face_rcb_l3")
  }

  // R3-B1-a: Swapped paths on face_rcb_l3 (using face_can_non_additive paths!) MUST FAIL UnverifiedEvidence
  // BOTH with the original ev_l3 receipt AND with a self-forged receipt matching the swapped statement!
  let swapped_face : CommFace = {
    id: "face_rcb_l3",
    label: "pi o RCB_add = (+) o (pi x pi)",
    left_path: ["add_fp", "can_mod_n"],
    right_path: ["can_prod", "add_fn"],
    status: Commutes(ev_l3_real),
  }
  let swapped_diag_orig : CommutativeDiagram = { ..rcb_raw, faces: [swapped_face] }
  match validate_commutative_diagram(swapped_diag_orig) {
    Err(UnverifiedEvidence("face_rcb_l3", _)) => ()
    Err(e) => fail("R3-B1-a (orig ev) expected UnverifiedEvidence, got " + e.code())
    Ok(_) => fail("R3-B1-a: swapped face_rcb_l3 paths MUST NOT validate Ok")
  }
  let swapped_stmt = compute_commutative_face_statement_digest(swapped_diag_orig, swapped_face)
  let swapped_ev_forged = make_verified_receipt(
    Lean4,
    "L3:rcb_a0_complete_add",
    "face_rcb_l3",
    rcb_raw.binding.diagram_id,
    rcb_raw.binding.revision_digest,
    sha_ecdsa_lean,
    swapped_stmt,
    "spec/ecdsa_algebra_proofs.lean",
    "forged swapped path receipt",
  )
  let swapped_diag_forged : CommutativeDiagram = {
    ..rcb_raw,
    faces: [{ ..swapped_face, status: Commutes(swapped_ev_forged) }],
  }
  match validate_commutative_diagram(swapped_diag_forged) {
    Err(UnverifiedEvidence("face_rcb_l3", _)) => ()
    Err(e) => fail("R3-B1-a (forged ev) expected UnverifiedEvidence, got " + e.code())
    Ok(_) => fail("R3-B1-a: forged receipt for swapped face_rcb_l3 paths MUST NOT validate Ok")
  }

  // R3-B1-b: False "0 = 1" face under face_rcb_l3 (two parallel arrows zero & one) MUST FAIL UnverifiedEvidence!
  let false_face : CommFace = {
    id: "face_rcb_l3",
    label: "0 = 1",
    left_path: ["zero"],
    right_path: ["one"],
    status: Commutes(ev_l3_real),
  }
  let false_diag_base : CommutativeDiagram = {
    binding: rcb_raw.binding,
    category: Set,
    objects: [
      { id: "dom", label: "Unit", ty: Atom("Unit"), grid_col: 0, grid_row: 0 },
      { id: "cod", label: "Nat", ty: Atom("Nat"), grid_col: 1, grid_row: 0 },
    ],
    arrows: [
      { id: "zero", source_id: "dom", target_id: "cod", label: "0", kind: Morphism, evidence: [] },
      { id: "one", source_id: "dom", target_id: "cod", label: "1", kind: Morphism, evidence: [] },
    ],
    faces: [false_face],
    universals: [],
  }
  let false_stmt = compute_commutative_face_statement_digest(false_diag_base, false_face)
  let false_ev_forged = make_verified_receipt(
    Lean4,
    "L3:rcb_a0_complete_add",
    "face_rcb_l3",
    rcb_raw.binding.diagram_id,
    rcb_raw.binding.revision_digest,
    sha_ecdsa_lean,
    false_stmt,
    "spec/ecdsa_algebra_proofs.lean",
    "forged 0=1 receipt",
  )
  match validate_commutative_diagram(false_diag_base) {
    Err(UnverifiedEvidence("face_rcb_l3", _)) => ()
    _ => fail("R3-B1-b (orig ev): false 0 = 1 face under face_rcb_l3 MUST fail UnverifiedEvidence")
  }
  match validate_commutative_diagram({ ..false_diag_base, faces: [{ ..false_face, status: Commutes(false_ev_forged) }] }) {
    Err(UnverifiedEvidence("face_rcb_l3", _)) => ()
    _ => fail("R3-B1-b (forged ev): false 0 = 1 face under face_rcb_l3 MUST fail UnverifiedEvidence")
  }

  // R3-B1-c: Unrelated assurance row text under claim ID ECDSA-021 MUST FAIL UnverifiedEvidence!
  let assur_preset = match find_atlas_preset("ecdsa-assurance-lanes") {
    Ok(p) => p
    Err(e) => fail("missing ecdsa-assurance-lanes: " + e.message())
  }
  let assur_raw = match assur_preset.diagram {
    Assurance(va) => va.diagram()
    _ => fail("expected AssuranceDiagram for ecdsa-assurance-lanes")
  }
  let unrelated_label = "BLS pairing is bilinear (unrelated claim)"
  let unrelated_stmt = canonical_assurance_row_statement_digest(
    assur_raw.binding.diagram_id,
    "ECDSA-021",
    unrelated_label,
    AssuranceStatus::Proved.label(),
    EvidenceKind::MoonProof.label(),
  )
  let ev_unrel_forged = make_verified_receipt(
    MoonProof,
    "ECDSA-021",
    "ECDSA-021",
    "all-4-targets",
    assur_raw.binding.revision_digest,
    sha_moonprove_rec,
    unrelated_stmt,
    "openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json",
    "unrelated claim",
  )
  let unrelated_assur_orig : AssuranceDiagram = {
    binding: assur_raw.binding,
    lanes: [(MoonProof, "moon prove")],
    rows: [
      {
        id: "row_forged",
        claim_id: "ECDSA-021",
        target_id: "all-4-targets",
        label: unrelated_label,
        disposition: PrimaryLane(MoonProof),
        evidence: assur_raw.rows[0].evidence,
      },
    ],
    entailments: [],
    dependencies: [],
  }
  match validate_assurance_diagram(unrelated_assur_orig) {
    Err(UnverifiedEvidence("row_forged", _)) => ()
    _ => fail("R3-B1-c (orig ev): unrelated assurance row under ECDSA-021 MUST fail UnverifiedEvidence")
  }
  match validate_assurance_diagram({ ..unrelated_assur_orig, rows: [{ ..unrelated_assur_orig.rows[0], evidence: [ev_unrel_forged] }] }) {
    Err(UnverifiedEvidence("row_forged", _)) => ()
    _ => fail("R3-B1-c (forged ev): unrelated assurance row under ECDSA-021 MUST fail UnverifiedEvidence")
  }

  // Also verify forged revision_digest (even with genuine statement_digest & artifact hash) is rejected!
  let forged_binding : DiagramBinding = {
    ..rcb_raw.binding,
    revision_digest: @pv.sha256_utf8("attacker-arbitrary-revision"),
  }
  let forged_rev_ev = make_verified_receipt(
    Lean4,
    "L3:rcb_a0_complete_add",
    "face_rcb_l3",
    forged_binding.diagram_id,
    forged_binding.revision_digest,
    sha_ecdsa_lean,
    ev_l3_real.statement_digest,
    "spec/ecdsa_algebra_proofs.lean",
    "forged revision",
  )
  let forged_rev_diag : CommutativeDiagram = {
    ..rcb_raw,
    binding: forged_binding,
    faces: [{ ..rcb_raw.faces[0], status: Commutes(forged_rev_ev) }],
  }
  match validate_commutative_diagram(forged_rev_diag) {
    Err(UnverifiedEvidence("face_rcb_l3", _)) => ()
    _ => fail("R3-B1: forged DiagramBinding.revision_digest MUST fail UnverifiedEvidence against trusted_revision_digest")
  }

  // R3-B1-d (D-2): Empty target_id MUST NEVER act as a wildcard in registry or receipt verification!
  let repo_reg = TrustedArtifactRegistry::repo_default()
  assert_true(
    !repo_reg.matches_verified_artifact(
      Lean4,
      "face_rcb_l3",
      "",
      "spec/ecdsa_algebra_proofs.lean",
      sha_ecdsa_lean,
      ev_l3_real.statement_digest,
      rcb_raw.binding.revision_digest,
    ),
  )
  match
    verify_evidence_receipt_for(
      ev_l3_real,
      "face_rcb_l3",
      "face_rcb_l3",
      "",
      rcb_raw.binding.revision_digest,
      ev_l3_real.statement_digest,
    ) {
    Err(UnverifiedEvidence("face_rcb_l3", _)) => ()
    _ => fail("R3-B1-d: empty expected_target MUST fail UnverifiedEvidence (no wildcard)")
  }
  match
    mint_pinned_repo_receipt(
      repo_reg,
      Lean4,
      "L3:rcb_a0_complete_add",
      "face_rcb_l3",
      "",
      rcb_raw.binding.revision_digest,
      ev_l3_real.statement_digest,
      repo_manifest_sha256_hex("spec/ecdsa_algebra_proofs.lean"),
      "spec/ecdsa_algebra_proofs.lean",
      "empty target",
    ) {
    Err(UnverifiedEvidence(_, _)) => ()
    _ => fail("R3-B1-d: empty target_id in mint_pinned_repo_receipt MUST fail UnverifiedEvidence")
  }
  let empty_target_row : AssuranceDiagram = {
    binding: assur_raw.binding,
    lanes: [(MoonProof, "moon prove")],
    rows: [
      {
        id: "row_empty_tgt",
        claim_id: "ECDSA-021",
        target_id: "",
        label: "Bounded limb arithmetic & DER cursor",
        disposition: PrimaryLane(MoonProof),
        evidence: assur_raw.rows[0].evidence,
      },
    ],
    entailments: [],
    dependencies: [],
  }
  match validate_assurance_diagram(empty_target_row) {
    Err(UnverifiedEvidence("row_empty_tgt", _)) => ()
    _ => fail("R3-B1-d: AssuranceRow with empty target_id MUST fail UnverifiedEvidence")
  }
}

///|
test "Algebraist Forge: zero ellipsis across all 9 presets x 7 widths, exact ADT/category laws, Conway runtime order, and off-curve ContradictoryWitness" {
  let presets = match all_atlas_presets() {
    Ok(ps) => ps
    Err(e) => fail("all_atlas_presets failed: " + e.message())
  }
  assert_eq(presets.length(), 9)

  // 1. ZERO '…' or '...' truncation across ALL 9 presets at desktop, tablet, standalone, and mobile widths!
  let budgets = [0, 1280, 1120, 960, 720, 420, 375]
  for p in presets {
    for b in budgets {
      let svg = render_svg_ex(
        p.diagram,
        Theme::Vellum,
        overlays=p.overlays,
        width_budget=b,
        instance_prefix="alg",
        inline_mode=true,
      )
      assert_true(!svg.contains("…"))
      assert_true(!svg.contains("..."))
    }
  }

  // 2. Flagship ecdsa-adt-universal: E_aff(𝔽ₚ), β/η/Eq/Univ role tags, real repo paths, ContradictoryWitness on (0, 1), and panel-ordered reading outline
  let adt = find_atlas_preset("ecdsa-adt-universal").unwrap()
  let adt_svg = render_svg_ex(adt.diagram, Theme::Vellum, overlays=adt.overlays, width_budget=1120, instance_prefix="adt", inline_mode=true)
  assert_true(adt_svg.contains("E_aff(𝔽ₚ)"))
  assert_true(adt_svg.contains("(β)"))
  assert_true(adt_svg.contains("(η)"))
  assert_true(adt_svg.contains("(Eq)"))
  assert_true(adt_svg.contains("(Univ)"))
  assert_true(!adt_svg.contains(">(β/η)"))
  let adt_json = encode_diagram_json_string(adt.diagram, overlays=adt.overlays)
  assert_true(adt_json.contains("libs/crypto_ecdsa/verify.mbt"))
  assert_true(adt_json.contains("libs/crypto_ecdsa/rfc6979.mbt"))
  assert_true(adt_json.contains("libs/crypto_curve/secp256k1.mbt"))
  assert_true(!adt_json.contains("libs/ecdsa/"))
  assert_eq(adt.overlays[0].error_witness.code(), "ContradictoryWitness")
  // Mobile 420px preserves all 3 panel headers with both Z objects scoped inside Product vs Equalizer
  let adt_mob = render_svg_ex(adt.diagram, Theme::Vellum, overlays=adt.overlays, width_budget=420, instance_prefix="adtm", inline_mode=true)
  assert_true(adt_mob.contains("PANEL 1 / 3"))
  assert_true(adt_mob.contains("PANEL 2 / 3"))
  assert_true(adt_mob.contains("PANEL 3 / 3"))

  // 3. ecdsa-projective-rcb: projective class quotient + NoTwoTorsion + ProjectivePointSecp256k1
  let rcb = find_atlas_preset("ecdsa-projective-rcb").unwrap()
  let rcb_svg = render_svg_ex(rcb.diagram, Theme::Vellum, overlays=rcb.overlays, width_budget=1120, instance_prefix="rcb", inline_mode=true)
  assert_true(rcb_svg.contains("π (projective class)"))
  assert_true(!rcb_svg.contains("projectivize"))
  assert_true(rcb_svg.contains("NoTwoTorsion"))
  assert_true(rcb_svg.contains("ProjectivePointSecp256k1"))

  // 4. ecdsa-verify-lows: exact short Panel 2 heading + hypotheses s ≠ 0, Q = [d]G + fixed (Q,z,r) & odd n≥3 + verbatim L2 Lean declarations
  let vlow = find_atlas_preset("ecdsa-verify-lows").unwrap()
  let vlow_svg = render_svg_ex(vlow.diagram, Theme::Vellum, overlays=vlow.overlays, width_budget=1120, instance_prefix="vlow", inline_mode=true)
  assert_true(vlow_svg.contains("PANEL 2 / 2 — Low-S Section"))
  assert_true(vlow_svg.contains("s ≠ 0, Q = [d]G"))
  assert_true(vlow_svg.contains("fixed (Q,z,r), odd n≥3"))
  assert_true(vlow_svg.contains("L2:strict_low_s_exclusive"))
  assert_true(vlow_svg.contains("L2:normalizeLowS_satisfies_strict_low_s"))

  // 4b. ecdsa-assurance-lanes: A2 CR separate from A2b RO, wall caption bars upward upgrading (no poset contradiction)
  let assur = find_atlas_preset("ecdsa-assurance-lanes").unwrap()
  let assur_svg = render_svg_ex(assur.diagram, Theme::Vellum, overlays=assur.overlays, width_budget=1120, instance_prefix="asr", inline_mode=true)
  assert_true(assur_svg.contains("A2 SHA-256 CR, A2b SHA-256 RO"))
  assert_true(assur_svg.contains("Evidence Wall bars upward upgrading"))
  assert_true(!assur_svg.contains("no morphism crosses"))

  // 5. bls-bilinear-pairing: abelian-group tensor object with lowered subscript ℤ, induced ẽ typed Homomorphism, zero NaturalTransformation
  let bls = find_atlas_preset("bls-bilinear-pairing").unwrap()
  let bls_cd = match bls.diagram {
    Commutative(vc) => vc.diagram()
    _ => fail("expected CommutativeDiagram for bls-bilinear-pairing")
  }
  for a in bls_cd.arrows {
    assert_eq(a.kind, ArrowKind::Homomorphism)
  }
  let bls_svg = render_svg_ex(bls.diagram, Theme::Vellum, overlays=bls.overlays, width_budget=1120, instance_prefix="bls", inline_mode=true)
  assert_true(bls_svg.contains("dy=\"3\">ℤ</tspan>"))
  assert_true(bls_svg.contains("PoP(pk) Key-Admission Predicate"))

  // 6. conway-ratify-functor: covers ratify & expire generators, zero unproved Commutes naturality claim, honest open rail wording
  let crat = find_atlas_preset("conway-ratify-functor").unwrap()
  let crat_fd = match crat.diagram {
    Functor(vf) => vf.diagram()
    _ => fail("expected FunctorDiagram for conway-ratify-functor")
  }
  assert_eq(crat_fd.nat_trans[0].checked_source_arrows, ["a_expire", "a_ratify"])
  for sq in crat_fd.nat_trans[0].squares {
    assert_true(sq.status is Unknown(_))
  }
  let crat_json = encode_diagram_json_string(crat.diagram, overlays=crat.overlays)
  assert_true(crat_json.contains("Open naturality square [?]"))
  assert_true(!crat_json.contains("Checked conservation square"))

  // 7. schnorr-forking-pullback: restricted c1 != c2 apex is Subobject (NOT Pullback!) & preset title says Forking Subobject
  let sfp = build_schnorr_forking_pullback().unwrap().diagram()
  assert_eq(sfp.universals.length(), 1)
  assert_true(sfp.universals[0].kind is Subobject(_))
  let schn = find_atlas_preset("schnorr-sigma-fork").unwrap()
  assert_true(schn.title.contains("Forking Subobject"))
  assert_true(!schn.title.contains("Forking Pullback"))

  // 8. conway-ledger-sts: actual runtime Phase2Valid order CERTS -> GOV -> UTXOW/UTXO (fees) -> Deposit Reconcile
  let sts = find_atlas_preset("conway-ledger-sts").unwrap()
  let sts_v = match sts.diagram {
    String(vs) => vs
    _ => fail("expected StringDiagram for conway-ledger-sts")
  }
  let layers = sts_v.topological_layers()
  assert_eq(layers.length(), 4)
  assert_eq(layers[0], ["certs_delegation"])
  assert_eq(layers[1], ["gov_enact_checks"])
  assert_eq(layers[2], ["utxow_pre_certs"])
  assert_eq(layers[3], ["apply_utxo_fees"])
  let sts_svg = render_svg_ex(sts.diagram, Theme::Vellum, overlays=sts.overlays, width_budget=1120, instance_prefix="sts", inline_mode=true)
  assert_true(sts_svg.contains("UTXOW (pre-CERTS env;"))
  assert_true(sts_svg.contains("UTXO &amp; fees)"))
  assert_true(sts_svg.contains("Deposit Reconcile"))
  assert_true(sts_svg.contains("(Phase2Valid only)"))
}
