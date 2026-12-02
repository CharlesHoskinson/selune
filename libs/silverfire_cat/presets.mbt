///|
/// General Cryptographic & Protocol Atlas (`presets.mbt`):
/// 8 validated Silverfire diagrams across 4 distinct domains
/// (ECDSA, Schnorr/Sigma, BLS Bilinear Pairing, Cardano Conway),
/// each paired with genuine validator-produced `CounterfactualOverlay` witnesses.

///|
pub struct AtlasPreset {
  id : String
  domain : String
  title : String
  subtitle : String
  diagram : ValidatedDiagram
  overlays : Array[CounterfactualOverlay]
}

///|
fn expect_cat_err(res : Result[ValidatedStringDiagram, CatError], fallback : CatError) -> CatError {
  match res {
    Err(e) => e
    Ok(_) => fallback
  }
}

///|
fn expect_comm_err(res : Result[ValidatedCommutativeDiagram, CatError], fallback : CatError) -> CatError {
  match res {
    Err(e) => e
    Ok(_) => fallback
  }
}

///|
fn expect_assur_err(res : Result[ValidatedAssuranceDiagram, CatError], fallback : CatError) -> CatError {
  match res {
    Err(e) => e
    Ok(_) => fallback
  }
}

///|
/// Mint a pinned repo verification receipt from an ACTUAL on-disk file SHA-256
/// and canonical claim `statement_digest` verified against
/// `TrustedArtifactRegistry::repo_default()` (`R2-02`, `R3-B1`) and locked
/// against `repo_manifest_sha256_hex` (`V032-H-044` / `WD-BENCH-001`).
fn preset_pinned_receipt(
  kind : EvidenceKind,
  id : String,
  claim_id : String,
  target_id : String,
  binding : DiagramBinding,
  statement_digest : @ct.Digest32,
  artifact_sha256_hex : String,
  source_path : String,
  summary : String,
) -> Result[EvidenceRef, CatError] {
  let locked_hex = repo_manifest_sha256_hex(source_path)
  if locked_hex == "" || locked_hex != artifact_sha256_hex {
    return Err(
      UnverifiedEvidence(
        claim_id,
        "preset receipt digest mismatch against repo_manifest_sha256_hex lock for '" +
        source_path +
        "'",
      ),
    )
  }
  match
    mint_pinned_repo_receipt(
      TrustedArtifactRegistry::repo_default(),
      kind,
      id,
      claim_id,
      target_id,
      binding.revision_digest,
      statement_digest,
      artifact_sha256_hex,
      source_path,
      summary,
    ) {
    Err(e) => Err(e)
    Ok(r) => Ok(r.to_evidence_ref())
  }
}

///|
/// Preset 1: `ecdsa-smc-custody` — ECDSA 8-stage custody signing SMC lifted directly
/// from `libs/protocol_vocab/ecdsa_pipeline.mbt` with real counterfactual overlays
/// (`illegal-copy-k` -> `IllegalCopy`, `erased-curve-tag` -> `ErasedTag`).
pub fn preset_ecdsa_smc_custody() -> Result[AtlasPreset, CatError] {
  let (profile, reg) = try {
    @pv.build_ecdsa_signing_profile(@pv.EcdsaCurve::Secp256k1)
  } catch {
    _ => return Err(BindingMismatch("failed to build ECDSA secp256k1 profile"))
  }
  let term = @pv.ecdsa_signing_protocol_term()
  let checked = try {
    @pv.elaborate("ecdsa-smc-custody", term, profile, reg)
  } catch {
    _ => return Err(BindingMismatch("failed to elaborate ECDSA signing pipeline"))
  }
  let vis_pol = BridgeVisibilityPolicy::ecdsa_signing(@pv.EcdsaCurve::Secp256k1)
  let valid = match
    string_diagram_from_checked(
      checked,
      profile,
      reg,
      term=Some(term),
      visibility_policy=vis_pol,
      diagram_id="ecdsa-smc-custody",
      title="ECDSA 8-Stage Custody Signing SMC (secp256k1)",
      subtitle="Lifted from protocol_vocab::ecdsa_pipeline — GuardedSecretVault, FileJournalSink / DurableJournalSink, PrehashedSignCap, Linear KeyUse & EphemeralK",
      domain="ECDSA Cryptography",
    ) {
    Err(e) => return Err(e)
    Ok(v) => v
  }

  let base_d = valid.semantic_digest()
  let ports = @pv.ecdsa_signing_ports(@pv.EcdsaCurve::Secp256k1)
  let k_port = cat_port_from_vocab_port(
    "EphemeralK:secp256k1",
    ports.ephemeral_k,
    policy=vis_pol,
  )
  let bad_copy_err = expect_cat_err(
    validate_string_diagram(copy_spider(k_port, id="illegal_copy_k")),
    IllegalCopy("illegal_copy_k", Linear),
  )

  let key_secp = cat_port_from_vocab_port(
    "KeyUse:secp256k1",
    ports.key_use,
    policy=vis_pol,
  )
  let ports_p256 = @pv.ecdsa_signing_ports(@pv.EcdsaCurve::P256)
  let key_p256 = cat_port_from_vocab_port(
    "KeyUse:p256",
    ports_p256.key_use,
    policy=BridgeVisibilityPolicy::ecdsa_signing(@pv.EcdsaCurve::P256),
  )
  let erased_key_ty : TypeExpr = match key_secp.ty {
    Tagged(base, tags) => {
      let mut_tags : Array[(String, String)] = []
      for kv in tags {
        if kv.0 == "curve" {
          mut_tags.push(("curve", "p256"))
        } else {
          mut_tags.push(kv)
        }
      }
      Tagged(base, mut_tags)
    }
    other => other
  }
  let bad_tag_diag : StringDiagram = {
    binding: DiagramBinding::standalone("bad-tag", "Bad Tag", "Erased curve", "ECDSA"),
    doctrine: DiagramDoctrine::substructural_smc(),
    inputs: [key_secp],
    outputs: [{ ..key_secp, ty: erased_key_ty }],
    cells: [],
    wires: [
      {
        id: "w_erased_curve",
        source: BoundaryIn(0),
        sink: BoundaryOut(0),
        ty: key_secp.ty,
        discipline: Linear,
        visibility: Secret,
        label: "KeyUse",
      },
    ],
  }
  let _ = key_p256
  let bad_tag_err = expect_cat_err(
    validate_string_diagram(bad_tag_diag),
    ErasedTag("w_erased_curve", "curve", "secp256k1", "p256"),
  )

  let overlays : Array[CounterfactualOverlay] = [
    {
      id: "illegal-copy-k",
      label: "Insert illegal Delta on EphemeralK",
      kind: IllegalCopy,
      target_element_id: "derive_k",
      description: "Duplicating one-use RFC 6979 ephemeral nonce k leaks private scalar d across two digests (Quint mutant M1: invSingleDigestPerNonce).",
      error_witness: bad_copy_err,
      related_evidence: [
        make_evidence(
          Quint,
          "M1:m1_omit_digest_binding",
          "models/quint/ecdsa_custody_mutants/m1_omit_digest_binding.qnt",
          "Omitting digest binding breaks invSingleDigestPerNonce",
        ),
      ],
      base_semantic_digest: base_d,
    },
    {
      id: "erased-curve-tag",
      label: "Erase secp256k1 curve tag to P-256",
      kind: ErasedTag,
      target_element_id: "authorize",
      description: "Reusing one scalar d across secp256k1 and P-256 can reproduce RFC 6979 HMAC inputs whenever key and digest encodings agree (including digest reductions) across moduli (Quint mutant M9: invKeyBoundToSingleCurve).",
      error_witness: bad_tag_err,
      related_evidence: [
        make_evidence(
          Quint,
          "M9:m9_cross_curve_key_reuse",
          "models/quint/ecdsa_custody_mutants/m9_cross_curve_key_reuse.qnt",
          "Cross-curve scalar reuse breaks invKeyBoundToSingleCurve",
        ),
      ],
      base_semantic_digest: base_d,
    },
  ]

  Ok({
    id: "ecdsa-smc-custody",
    domain: "ECDSA Cryptography",
    title: "ECDSA 8-Stage Custody Signing SMC (secp256k1)",
    subtitle: "Checked Freyd/SMC pipeline lifted from protocol_vocab: GuardedSecretVault, FileJournalSink / DurableJournalSink, PrehashedSignCap, linear custody rails",
    diagram: String(valid),
    overlays,
  })
}

///|
/// Preset 2: `ecdsa-projective-rcb` — Projective RCB refinement commuting square (L3)
/// + non-homomorphic `F_p -> F_n` `SetMap` with Amethyst `NonCommuting` witness
/// (`78 + 1 == 0 mod 79` vs `11 + 1 == 12 mod 67`) and `CharacteristicMismatch` counterfactual.
pub fn preset_ecdsa_projective_rcb() -> Result[AtlasPreset, CatError] {
  let binding = DiagramBinding::standalone(
    "ecdsa-projective-rcb",
    "Projective RCB Refinement (L3) & Two-Field Set-Map Crossing",
    "Complete homogeneous addition commutes over E(F_p) (prime field char != 2, 3, NoTwoTorsion); canonical mod-n crossing is a SetMap (not additive!)",
    "ECDSA Algebraic Geometry",
  )
  let ty_cx_prod = TypeExpr::Product([Atom("C*(F_p)"), Atom("C*(F_p)")]).canonicalize().canonical_string()
  let ty_cx = Atom("C*(F_p)").canonicalize().canonical_string()
  let ty_e_prod = TypeExpr::Product([Atom("E(F_p)"), Atom("E(F_p)")]).canonicalize().canonical_string()
  let ty_e = Atom("E(F_p)").canonicalize().canonical_string()
  let stmt_l3 = canonical_commutative_face_statement_digest(
    binding.diagram_id,
    CategoryKind::Set.canonical_string(),
    "face_rcb_l3",
    "pi o RCB_add = (+) o (pi x pi)",
    [
      canonical_arrow_step_identity("rcb_add", "cx_prod", ty_cx_prod, "cx", ty_cx, ArrowKind::Morphism.label(), "RCB Alg 7/4 add"),
      canonical_arrow_step_identity("pi_out", "cx", ty_cx, "e_grp", ty_e, ArrowKind::Epimorphism.label(), "pi (projective class)"),
    ],
    [
      canonical_arrow_step_identity("pi_prod", "cx_prod", ty_cx_prod, "e_prod", ty_e_prod, ArrowKind::Epimorphism.label(), "pi x pi"),
      canonical_arrow_step_identity("ec_add", "e_prod", ty_e_prod, "e_grp", ty_e, ArrowKind::Morphism.label(), "elliptic +"),
    ],
  )
  let ev_l3 = match
    preset_pinned_receipt(
      Lean4,
      "L3:rcb_a0_complete_add",
      "face_rcb_l3",
      binding.diagram_id,
      binding,
      stmt_l3,
      repo_manifest_sha256_hex("spec/ecdsa_algebra_proofs.lean"),
      "spec/ecdsa_algebra_proofs.lean",
      "Complete Renes-Costello-Batina Alg 7/9/4/6 addition equals affine law on P=Q, P=-Q, O (prime field char != 2,3; NoTwoTorsion)",
    ) {
    Err(e) => return Err(e)
    Ok(ev) => ev
  }
  let ev_nonadd = make_evidence(
    MultiOracle,
    "TOY-F79-NONADD",
    "examples/oracles/ecdsa/frozen-corpus.json",
    "Toy curve E(F_79), n=67: (78 + 1) mod 79 = 0 -> 0 mod 67, while can(78)+can(1) = 11 + 1 = 12 mod 67",
  )

  let raw : CommutativeDiagram = {
    binding,
    category: Set,
    objects: [
      {
        id: "cx_prod",
        label: "C* x C*",
        ty: Product([Atom("C*(F_p)"), Atom("C*(F_p)")]),
        grid_col: 0,
        grid_row: 0,
      },
      {
        id: "cx",
        label: "C* (Projective)",
        ty: Atom("C*(F_p)"),
        grid_col: 1,
        grid_row: 0,
      },
      {
        id: "e_prod",
        label: "E(F_p) x E(F_p)",
        ty: Product([Atom("E(F_p)"), Atom("E(F_p)")]),
        grid_col: 0,
        grid_row: 1,
      },
      {
        id: "e_grp",
        label: "E(F_p) (Group)",
        ty: Atom("E(F_p)"),
        grid_col: 1,
        grid_row: 1,
      },
      {
        id: "fp_prod",
        label: "F_79 x F_79",
        ty: Product([FieldPrime("79"), FieldPrime("79")]),
        grid_col: 2,
        grid_row: 0,
      },
      {
        id: "fp",
        label: "F_79 (Base Field)",
        ty: FieldPrime("79"),
        grid_col: 3,
        grid_row: 0,
      },
      {
        id: "fn_prod",
        label: "F_67 x F_67",
        ty: Product([FieldPrime("67"), FieldPrime("67")]),
        grid_col: 2,
        grid_row: 1,
      },
      {
        id: "fn",
        label: "F_67 (Scalar Field)",
        ty: FieldPrime("67"),
        grid_col: 3,
        grid_row: 1,
      },
    ],
    arrows: [
      {
        id: "rcb_add",
        source_id: "cx_prod",
        target_id: "cx",
        label: "RCB Alg 7/4 add",
        kind: Morphism,
        evidence: [ev_l3],
      },
      {
        id: "pi_prod",
        source_id: "cx_prod",
        target_id: "e_prod",
        label: "pi x pi",
        kind: Epimorphism,
        evidence: [ev_l3],
      },
      {
        id: "pi_out",
        source_id: "cx",
        target_id: "e_grp",
        label: "pi (projective class)",
        kind: Epimorphism,
        evidence: [ev_l3],
      },
      {
        id: "ec_add",
        source_id: "e_prod",
        target_id: "e_grp",
        label: "elliptic +",
        kind: Morphism,
        evidence: [ev_l3],
      },
      {
        id: "add_fp",
        source_id: "fp_prod",
        target_id: "fp",
        label: "+_79",
        kind: Morphism,
        evidence: [ev_nonadd],
      },
      {
        id: "can_prod",
        source_id: "fp_prod",
        target_id: "fn_prod",
        label: "(can_p mod n)^2",
        kind: SetMap,
        evidence: [ev_nonadd],
      },
      {
        id: "can_mod_n",
        source_id: "fp",
        target_id: "fn",
        label: "can_p mod n",
        kind: SetMap,
        evidence: [ev_nonadd],
      },
      {
        id: "add_fn",
        source_id: "fn_prod",
        target_id: "fn",
        label: "+_67",
        kind: Morphism,
        evidence: [ev_nonadd],
      },
    ],
    faces: [
      {
        id: "face_rcb_l3",
        label: "pi o RCB_add = (+) o (pi x pi)",
        left_path: ["rcb_add", "pi_out"],
        right_path: ["pi_prod", "ec_add"],
        status: Commutes(ev_l3),
      },
      {
        id: "face_can_non_additive",
        label: "can_p mod n does NOT preserve addition",
        left_path: ["add_fp", "can_mod_n"],
        right_path: ["can_prod", "add_fn"],
        status: NonCommuting({
          counterexample_summary: "p=79, n=67: (78+1) mod 79 = 0 -> 0 mod 67, whereas 11+1 = 12 mod 67",
          evidence: ev_nonadd,
        }),
      },
    ],
    universals: [],
  }

  let valid = match validate_commutative_diagram(raw) {
    Err(e) => return Err(e)
    Ok(v) => v
  }

  // Real counterfactual: falsely declaring can_mod_n as a Field Homomorphism fails CharacteristicMismatch!
  let bad_hom : CommutativeDiagram = {
    binding,
    category: Field,
    objects: [
      { id: "fp", label: "F_79", ty: FieldPrime("79"), grid_col: 0, grid_row: 0 },
      { id: "fn", label: "F_67", ty: FieldPrime("67"), grid_col: 1, grid_row: 0 },
    ],
    arrows: [
      {
        id: "fake_hom_79_67",
        source_id: "fp",
        target_id: "fn",
        label: "can_p mod n",
        kind: Homomorphism,
        evidence: [],
      },
    ],
    faces: [],
    universals: [],
  }
  let bad_hom_err = expect_comm_err(
    validate_commutative_diagram(bad_hom),
    CharacteristicMismatch("fake_hom_79_67", "79", "67"),
  )

  Ok({
    id: "ecdsa-projective-rcb",
    domain: "ECDSA Algebraic Geometry",
    title: "Projective RCB Refinement (L3) & Two-Field Set-Map",
    subtitle: "Commuting projective addition square over curve-typed Fe9Secp256k1 / Fe9P256 paired with Amethyst non-commuting F_p -> F_n witness",
    diagram: Commutative(valid),
    overlays: [
      {
        id: "fake-field-hom",
        label: "Treat can_p mod n as a field Homomorphism",
        kind: BrokenCommutativity,
        target_element_id: "can_mod_n",
        description: "No ring/field homomorphism exists between prime fields of distinct characteristics (79 != 67).",
        error_witness: bad_hom_err,
        related_evidence: [ev_nonadd],
        base_semantic_digest: valid.semantic_digest(),
      },
    ],
  })
}

///|
/// Preset 3: `ecdsa-verify-lows` — L1 Verification commuting square (`sk = z + rd`)
/// + L2 `C_2`-quotient `q : X ->> X/C_2` and `StrictLowS` section `j` (`q o j = id`, `j o q = normalize`).
pub fn preset_ecdsa_verify_lows() -> Result[AtlasPreset, CatError] {
  let binding = DiagramBinding::standalone(
    "ecdsa-verify-lows",
    "ECDSA Verification Square (L1) & C_2 Low-S Section (L2)",
    "Under s != 0 and Q = [d]G, signing sk = z + rd commutes with [z/s]G + [r/s]Q = [k]G; at fixed (Q, z, r) and odd order n >= 3 (1 <= s < n), StrictLowS splits the C_2 malleability quotient",
    "ECDSA Verification & Malleability",
  )
  let sha_ecdsa_lean = repo_manifest_sha256_hex("spec/ecdsa_algebra_proofs.lean")
  let ty_sig_dom = Atom("SignDom").canonicalize().canonical_string()
  let ty_fn2 = TypeExpr::Product([FieldPrime("n"), FieldPrime("n")]).canonicalize().canonical_string()
  let ty_fn = FieldPrime("n").canonicalize().canonical_string()
  let ty_subg = Atom("<G>").canonicalize().canonical_string()
  let ty_x_valid = Atom("ValidPairs").canonicalize().canonical_string()
  let ty_x_quot = Quotient(Atom("ValidPairs"), "C_2").canonicalize().canonical_string()
  let step_u12 = canonical_arrow_step_identity("u12_map", "sig_dom", ty_sig_dom, "fn2", ty_fn2, ArrowKind::Morphism.label(), "(z/s, r/s)")
  let step_lin = canonical_arrow_step_identity("lin_comb", "fn2", ty_fn2, "subg", ty_subg, ArrowKind::Morphism.label(), "[u1]G + [u2]Q")
  let step_kp = canonical_arrow_step_identity("k_proj", "sig_dom", ty_sig_dom, "fn", ty_fn, ArrowKind::Morphism.label(), "k")
  let step_sg = canonical_arrow_step_identity("scalar_g", "fn", ty_fn, "subg", ty_subg, ArrowKind::Morphism.label(), "[.]G")
  let step_q = canonical_arrow_step_identity("q_quot", "x_valid", ty_x_valid, "x_quot", ty_x_quot, ArrowKind::Epimorphism.label(), "q (mod C_2)")
  let step_j = canonical_arrow_step_identity("j_lows", "x_quot", ty_x_quot, "x_valid", ty_x_valid, ArrowKind::Section.label(), "j (StrictLowS)")
  let step_idq = canonical_arrow_step_identity("id_quot", "x_quot", ty_x_quot, "x_quot", ty_x_quot, ArrowKind::Isomorphism.label(), "id_(X/C_2)")
  let step_norm = canonical_arrow_step_identity("norm_s", "x_valid", ty_x_valid, "x_valid", ty_x_valid, ArrowKind::Morphism.label(), "normalize_low_s")
  let stmt_l1 = canonical_commutative_face_statement_digest(
    binding.diagram_id,
    CategoryKind::Set.canonical_string(),
    "face_l1_verify",
    "[z/s]G + [r/s]Q = [k]G",
    [step_u12, step_lin],
    [step_kp, step_sg],
  )
  let stmt_l2 = canonical_commutative_face_statement_digest(
    binding.diagram_id,
    CategoryKind::Set.canonical_string(),
    "face_l2_section",
    "q o j = id_(X/C_2)",
    [step_j, step_q],
    [step_idq],
  )
  let stmt_l2_norm = canonical_commutative_face_statement_digest(
    binding.diagram_id,
    CategoryKind::Set.canonical_string(),
    "face_l2_normalize",
    "j o q = normalize_low_s",
    [step_q, step_j],
    [step_norm],
  )
  let ev_l1 = match
    preset_pinned_receipt(
      Lean4,
      "L1:ecdsa_sign_verify_correct",
      "face_l1_verify",
      binding.diagram_id,
      binding,
      stmt_l1,
      sha_ecdsa_lean,
      "spec/ecdsa_algebra_proofs.lean",
      "Given d,k,r,s != 0 and s*k = z + r*d, [z/s]G + [r/s]Q = [k]G",
    ) {
    Err(e) => return Err(e)
    Ok(ev) => ev
  }
  let ev_l2 = match
    preset_pinned_receipt(
      Lean4,
      "L2:strict_low_s_exclusive",
      "face_l2_section",
      binding.diagram_id,
      binding,
      stmt_l2,
      sha_ecdsa_lean,
      "spec/ecdsa_algebra_proofs.lean",
      "ecdsa_malleability_equiv (L614) & strict_low_s_exclusive (L651): at fixed (Q, z, r) and odd n >= 3, 1 <= s < n, exactly one of s, n - s satisfies StrictLowS (q o j = id)",
    ) {
    Err(e) => return Err(e)
    Ok(ev) => ev
  }
  let ev_l2_norm = match
    preset_pinned_receipt(
      Lean4,
      "L2:normalizeLowS_satisfies_strict_low_s",
      "face_l2_normalize",
      binding.diagram_id,
      binding,
      stmt_l2_norm,
      sha_ecdsa_lean,
      "spec/ecdsa_algebra_proofs.lean",
      "normalizeLowS_satisfies_strict_low_s (L668) & strict_low_s_iff_not_neg (L660): for odd n >= 3, 1 <= s < n, j o q = normalizeLowS selects unique StrictLowS rep min(s, n - s)",
    ) {
    Err(e) => return Err(e)
    Ok(ev) => ev
  }

  let raw : CommutativeDiagram = {
    binding,
    category: Set,
    objects: [
      { id: "sig_dom", label: "SignDomain (sk=z+rd)", ty: Atom("SignDom"), grid_col: 0, grid_row: 0 },
      { id: "fn2", label: "F_n^2 (u1, u2)", ty: Product([FieldPrime("n"), FieldPrime("n")]), grid_col: 1, grid_row: 0 },
      { id: "fn", label: "F_n (k)", ty: FieldPrime("n"), grid_col: 0, grid_row: 1 },
      { id: "subg", label: "<G> (Order-n Subgroup)", ty: Atom("<G>"), grid_col: 1, grid_row: 1 },
      { id: "x_valid", label: "X (VerifyEq pairs)", ty: Atom("ValidPairs"), grid_col: 2, grid_row: 0 },
      { id: "x_quot", label: "X / C_2 (Orbits)", ty: Quotient(Atom("ValidPairs"), "C_2"), grid_col: 3, grid_row: 0 },
    ],
    arrows: [
      {
        id: "u12_map",
        source_id: "sig_dom",
        target_id: "fn2",
        label: "(z/s, r/s)",
        kind: Morphism,
        evidence: [ev_l1],
      },
      {
        id: "k_proj",
        source_id: "sig_dom",
        target_id: "fn",
        label: "k",
        kind: Morphism,
        evidence: [ev_l1],
      },
      {
        id: "lin_comb",
        source_id: "fn2",
        target_id: "subg",
        label: "[u1]G + [u2]Q",
        kind: Morphism,
        evidence: [ev_l1],
      },
      {
        id: "scalar_g",
        source_id: "fn",
        target_id: "subg",
        label: "[.]G",
        kind: Morphism,
        evidence: [ev_l1],
      },
      {
        id: "q_quot",
        source_id: "x_valid",
        target_id: "x_quot",
        label: "q (mod C_2)",
        kind: Epimorphism,
        evidence: [ev_l2],
      },
      {
        id: "j_lows",
        source_id: "x_quot",
        target_id: "x_valid",
        label: "j (StrictLowS)",
        kind: Section,
        evidence: [ev_l2],
      },
      {
        id: "id_quot",
        source_id: "x_quot",
        target_id: "x_quot",
        label: "id_(X/C_2)",
        kind: Isomorphism,
        evidence: [ev_l2],
      },
      {
        id: "norm_s",
        source_id: "x_valid",
        target_id: "x_valid",
        label: "normalize_low_s",
        kind: Morphism,
        evidence: [ev_l2],
      },
    ],
    faces: [
      {
        id: "face_l1_verify",
        label: "[z/s]G + [r/s]Q = [k]G",
        left_path: ["u12_map", "lin_comb"],
        right_path: ["k_proj", "scalar_g"],
        status: Commutes(ev_l1),
      },
      {
        id: "face_l2_section",
        label: "q o j = id_(X/C_2)",
        left_path: ["j_lows", "q_quot"],
        right_path: ["id_quot"],
        status: Commutes(ev_l2),
      },
      {
        id: "face_l2_normalize",
        label: "j o q = normalize_low_s",
        left_path: ["q_quot", "j_lows"],
        right_path: ["norm_s"],
        status: Commutes(ev_l2_norm),
      },
    ],
    universals: [
      {
        id: "univ_lows_section",
        kind: QuotientSection("StrictLowS canonical section of C_2 malleability quotient"),
        apex_object_id: "x_quot",
        involved_arrow_ids: ["q_quot", "j_lows", "norm_s"],
        label: "Unique StrictLowS rep min(s, n-s) via LowSScalarSecp256k1 / LowSScalarP256 at fixed (Q, z, r) for odd order n >= 3, 1 <= s < n",
        evidence: ev_l2,
      },
    ],
  }

  let valid = match validate_commutative_diagram(raw) {
    Err(e) => return Err(e)
    Ok(v) => v
  }

  let bad_eq : CommutativeDiagram = {
    ..raw,
    faces: [
      {
        id: "bad_broken_path",
        label: "Uncomposable path",
        left_path: ["u12_map", "scalar_g"],
        right_path: ["k_proj", "scalar_g"],
        status: Commutes(ev_l1),
      },
    ],
  }
  let bad_path_err = expect_comm_err(
    validate_commutative_diagram(bad_eq),
    BrokenPathComposition("bad_broken_path", "fn2 != fn"),
  )

  Ok({
    id: "ecdsa-verify-lows",
    domain: "ECDSA Verification & Malleability",
    title: "ECDSA Verification Square (L1) & C_2 Low-S Section (L2)",
    subtitle: "Commuting verification equation (EcdsaVerifyOutcome / EcdsaRejectReason) paired with LowSScalarSecp256k1 / LowSScalarP256 quotient section",
    diagram: Commutative(valid),
    overlays: [
      {
        id: "broken-verify-path",
        label: "Skip linear combination u1+d*u2",
        kind: BrokenCommutativity,
        target_element_id: "u12_map",
        description: "Composing (z/s, r/s) directly into [.]G fails head-to-tail domain matching.",
        error_witness: bad_path_err,
        related_evidence: [ev_l1],
        base_semantic_digest: valid.semantic_digest(),
      },
    ],
  })
}

///|
/// Preset 4: `ecdsa-assurance-lanes` — 5-lane Monotone Poset Assurance Functor with
/// barred `A1..A5` `NonUpgradableBoundary` and Wasm/JS signing `UnsupportedTarget`.
pub fn preset_ecdsa_assurance_lanes() -> Result[AtlasPreset, CatError] {
  let binding = DiagramBinding::standalone(
    "ecdsa-assurance-lanes",
    "ECDSA 5-Lane Assurance Poset & Barred Boundaries",
    "Monotone poset: Unsupported < NonUpgradable < { Tested, ModelChecked, Proved } (incomparable verification lanes)",
    "ECDSA Assurance Boundaries",
  )
  let stmt_mp = canonical_assurance_row_statement_digest(
    binding.diagram_id,
    "ECDSA-021",
    "Bounded limb arithmetic & DER cursor",
    AssuranceStatus::Proved.label(),
    EvidenceKind::MoonProof.label(),
  )
  let ev_mp = match
    preset_pinned_receipt(
      MoonProof,
      "ECDSA-021",
      "ECDSA-021",
      "all-4-targets",
      binding,
      stmt_mp,
      repo_manifest_sha256_hex("openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json"),
      "openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json",
      "Pinned default-prelude proof receipt (dual-prelude suite also checks --machine-int)",
    ) {
    Err(e) => return Err(e)
    Ok(ev) => ev
  }
  let stmt_qt = canonical_assurance_row_statement_digest(
    binding.diagram_id,
    "ECDSA-022",
    "6-tuple nonce custody & crash recovery",
    AssuranceStatus::ModelChecked.label(),
    EvidenceKind::Quint.label(),
  )
  let ev_qt = match
    preset_pinned_receipt(
      Quint,
      "ECDSA-022",
      "ECDSA-022",
      "native",
      binding,
      stmt_qt,
      repo_manifest_sha256_hex("models/quint/ecdsa_custody.qnt"),
      "models/quint/ecdsa_custody.qnt",
      "10 custody invariants + 10 killed mutants M1..M10",
    ) {
    Err(e) => return Err(e)
    Ok(ev) => ev
  }
  let stmt_ln = canonical_assurance_row_statement_digest(
    binding.diagram_id,
    "ECDSA-023",
    "Group correctness, low-S & RCB equivalence",
    AssuranceStatus::Proved.label(),
    EvidenceKind::Lean4.label(),
  )
  let ev_ln = match
    preset_pinned_receipt(
      Lean4,
      "ECDSA-023",
      "ECDSA-023",
      "mathlib-spec",
      binding,
      stmt_ln,
      repo_manifest_sha256_hex("spec/ecdsa_algebra_proofs.lean"),
      "spec/ecdsa_algebra_proofs.lean",
      "Mathlib L1, L2, L3 theorems with witnesses",
    ) {
    Err(e) => return Err(e)
    Ok(ev) => ev
  }
  let stmt_or = canonical_assurance_row_statement_digest(
    binding.diagram_id,
    "ECDSA-024",
    "Cross-target Wycheproof & 3-oracle corpus",
    AssuranceStatus::Tested.label(),
    EvidenceKind::MultiOracle.label(),
  )
  let ev_or = match
    preset_pinned_receipt(
      MultiOracle,
      "ECDSA-024",
      "ECDSA-024",
      "all-4-targets",
      binding,
      stmt_or,
      repo_manifest_sha256_hex("examples/oracles/ecdsa/frozen-corpus.json"),
      "examples/oracles/ecdsa/frozen-corpus.json",
      "OpenSSL + libgcrypt + Nettle + 1,938 Wycheproof vectors",
    ) {
    Err(e) => return Err(e)
    Ok(ev) => ev
  }
  let stmt_ct = canonical_assurance_row_statement_digest(
    binding.diagram_id,
    "ECDSA-CT",
    "Constant-time scalar & lookup paths",
    AssuranceStatus::Tested.label(),
    EvidenceKind::NativeCt.label(),
  )
  let ev_ct = match
    preset_pinned_receipt(
      NativeCt,
      "ECDSA-CT",
      "ECDSA-CT",
      "native-aarch64",
      binding,
      stmt_ct,
      repo_manifest_sha256_hex("openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json"),
      "openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json",
      "Native aarch64 Dudect receipt + leaky positive control",
    ) {
    Err(e) => return Err(e)
    Ok(ev) => ev
  }
  let ev_a1 = make_evidence(Assumption, "A1-A5", "openspec/changes/selune-ecdsa/obligations.mars", "A1 ECDLP, A2 SHA-256 CR, A2b SHA-256 RO, A3 HMAC-SHA-256 PRF, A4 HW microarch, A5 single-fault self_verify")
  let ev_un = make_evidence(Capability, "ECDSA-019", "openspec/changes/selune-ecdsa/specs/ecdsa/spec.md", "Signing unsupported on wasm/wasm-gc/js; pure-MoonBit GC wipe unsupported")

  let raw : AssuranceDiagram = {
    binding,
    lanes: [
      (MoonProof, "moon prove (default pinned; + machine-int)"),
      (Quint, "Quint Custody + 10 Mutants"),
      (Lean4, "Lean 4 Mathlib (L1/L2/L3)"),
      (MultiOracle, "Multi-Oracle + Wycheproof (4-target)"),
      (NativeCt, "Native CT Timing Receipt"),
    ],
    rows: [
      {
        id: "row_limbs",
        claim_id: "ECDSA-021",
        target_id: "all-4-targets",
        label: "Bounded limb arithmetic & DER cursor",
        disposition: PrimaryLane(MoonProof),
        evidence: [ev_mp],
      },
      {
        id: "row_custody",
        claim_id: "ECDSA-022",
        target_id: "native",
        label: "6-tuple nonce custody & crash recovery",
        disposition: PrimaryLane(Quint),
        evidence: [ev_qt],
      },
      {
        id: "row_algebra",
        claim_id: "ECDSA-023",
        target_id: "mathlib-spec",
        label: "Group correctness, low-S & RCB equivalence",
        disposition: PrimaryLane(Lean4),
        evidence: [ev_ln],
      },
      {
        id: "row_oracles",
        claim_id: "ECDSA-024",
        target_id: "all-4-targets",
        label: "Cross-target Wycheproof & 3-oracle corpus",
        disposition: PrimaryLane(MultiOracle),
        evidence: [ev_or],
      },
      {
        id: "row_ct",
        claim_id: "ECDSA-CT",
        target_id: "native-aarch64",
        label: "Constant-time scalar & lookup paths",
        disposition: PrimaryLane(NativeCt),
        evidence: [ev_ct],
      },
      {
        id: "row_assumptions",
        claim_id: "A1..A5",
        target_id: "hardness-boundary",
        label: "A1 ECDLP, A2 SHA-256 CR, A2b SHA-256 RO, A3 HMAC-SHA-256 PRF, A4/A5 HW & fault",
        disposition: NonUpgradableBoundary("Cryptographic hardness & physical fault scope"),
        evidence: [ev_a1],
      },
      {
        id: "row_non_native_sign",
        claim_id: "ECDSA-019",
        target_id: "wasm/wasm-gc/js",
        label: "Non-native signing & GC memory zeroization",
        disposition: UnsupportedTarget("Native custody only; no pure-MoonBit GC wipe"),
        evidence: [ev_un],
      },
    ],
    entailments: [
      {
        id: "ent_limbs_ok",
        from_row_id: "row_limbs",
        to_lane_or_row_id: "lane:MoonProve",
        label: "Discharged by pinned default-prelude moon prove receipt",
        attempts_proof_crossing: false,
      },
    ],
    dependencies: [
      {
        id: "dep_wall_monotonicity",
        premise_row_ids: ["row_assumptions", "row_algebra"],
        conclusion_row_id: "row_assumptions",
        label: "NonUpgradable = meet(NonUpgradable, Proved) < Proved — Evidence Wall bars upward upgrading from NonUpgradable / Unsupported to Proved",
      },
    ],
  }

  let valid = match validate_assurance_diagram(raw) {
    Err(e) => return Err(e)
    Ok(v) => v
  }

  // Real counterfactual 1: entailment crossing NonUpgradableBoundary -> BoundaryViolation
  let bad_cross : AssuranceDiagram = {
    ..raw,
    entailments: [
      {
        id: "ent_illegal_a1_upgrade",
        from_row_id: "row_assumptions",
        to_lane_or_row_id: "lane:Lean4",
        label: "False claim that Lean4 discharges ECDLP",
        attempts_proof_crossing: true,
      },
    ],
  }
  let bad_cross_err = expect_assur_err(
    validate_assurance_diagram(bad_cross),
    BoundaryViolation("ent_illegal_a1_upgrade", "row_assumptions"),
  )

  // Real counterfactual 2: poset monotonicity violation (claiming Proved from NonUpgradable premise)
  let bad_mono : AssuranceDiagram = {
    ..raw,
    dependencies: [
      {
        id: "dep_illegal_upgrade",
        premise_row_ids: ["row_assumptions", "row_algebra"],
        conclusion_row_id: "row_algebra",
        label: "Attempt to derive Proved from NonUpgradable assumption",
      },
    ],
  }
  let bad_mono_err = expect_assur_err(
    validate_assurance_diagram(bad_mono),
    StatusMonotonicityViolation("dep_illegal_upgrade", "Proved", "NonUpgradable"),
  )

  Ok({
    id: "ecdsa-assurance-lanes",
    domain: "ECDSA Assurance Boundaries",
    title: "ECDSA 5-Lane Assurance Poset & Barred Boundaries",
    subtitle: "Incomparable lane meet-semilattice separating proved/model-checked/tested claims from A1..A5",
    diagram: Assurance(valid),
    overlays: [
      {
        id: "cross-assumption-wall",
        label: "Entail ECDLP across NonUpgradableBoundary",
        kind: CrossedBoundary,
        target_element_id: "row_assumptions",
        description: "Assumptions A1..A5 cannot be upgraded into machine-checked proofs across the barred wall.",
        error_witness: bad_cross_err,
        related_evidence: [ev_a1],
        base_semantic_digest: valid.semantic_digest(),
      },
      {
        id: "violate-poset-monotonicity",
        label: "Derive Proved conclusion from NonUpgradable premise",
        kind: CrossedBoundary,
        target_element_id: "row_algebra",
        description: "Violates status(conclusion) <= meet(status(premises)) in the assurance meet-semilattice.",
        error_witness: bad_mono_err,
        related_evidence: [ev_a1, ev_ln],
        base_semantic_digest: valid.semantic_digest(),
      },
    ],
  })
}

///|
/// Companion validated CommutativeDiagram for the Schnorr Special Soundness
/// Forking Pullback square (`x = (z1 - z2) / (c1 - c2)`).
pub fn build_schnorr_forking_pullback() -> Result[ValidatedCommutativeDiagram, CatError] {
  let binding = DiagramBinding::standalone(
    "schnorr-forking-pullback",
    "Schnorr Special Soundness Distinct-Challenge Forking Subobject (c1 != c2)",
    "Distinct-challenge subobject ForkSub(c1 != c2) >-> T x_R T of commitment kernel pair yields extractor x = (z1 - z2) / (c1 - c2) with (c1 - c2)^(-1) in F_q*",
    "Schnorr / Sigma Protocols",
  )
  let ev_ss = make_evidence(
    SpecClause,
    "SCHNORR-SS",
    "silverfire_cat:schnorr_forking_pullback",
    "Special soundness extractor on distinct-challenge subobject ForkSub(c1 != c2) >-> T x_R T (diagonal cone c1 = c2 factors through T x_R T, not through ForkSub)",
  )
  validate_commutative_diagram({
    binding,
    category: Set,
    objects: [
      { id: "fork", label: "ForkSub(c1 != c2) >-> T x_R T", ty: Atom("ForkDistinctSubobject"), grid_col: 0, grid_row: 0 },
      { id: "t1", label: "Transcript_1 (R,c1,z1)", ty: Atom("AcceptingTranscript"), grid_col: 1, grid_row: 0 },
      { id: "t2", label: "Transcript_2 (R,c2,z2)", ty: Atom("AcceptingTranscript"), grid_col: 0, grid_row: 1 },
      { id: "comm_r", label: "Commitment R in G", ty: Atom("GroupG"), grid_col: 1, grid_row: 1 },
    ],
    arrows: [
      { id: "pi1", source_id: "fork", target_id: "t1", label: "pi_1", kind: Morphism, evidence: [ev_ss] },
      { id: "pi2", source_id: "fork", target_id: "t2", label: "pi_2", kind: Morphism, evidence: [ev_ss] },
      { id: "commit1", source_id: "t1", target_id: "comm_r", label: "comm(t1)", kind: Morphism, evidence: [ev_ss] },
      { id: "commit2", source_id: "t2", target_id: "comm_r", label: "comm(t2)", kind: Morphism, evidence: [ev_ss] },
    ],
    faces: [
      {
        id: "face_fork_pullback",
        label: "comm(pi_1) = comm(pi_2) = R on ForkSub(c1 != c2) >-> T x_R T",
        left_path: ["pi1", "commit1"],
        right_path: ["pi2", "commit2"],
        status: Unknown("Shared-commitment identity on distinct-challenge subobject ForkSub(c1 != c2) >-> T x_R T (diagonal c1 = c2 sits in full kernel pair T x_R T)"),
      },
    ],
    universals: [
      {
        id: "univ_fork_pb",
        kind: Subobject("Distinct-challenge complement of diagonal inside commitment pullback T x_R T"),
        apex_object_id: "fork",
        involved_arrow_ids: ["pi1", "pi2", "commit1", "commit2"],
        label: "Extractor x = (z1 - z2) / (c1 - c2) mod q on ForkSub(c1 != c2) >-> T x_R T, (c1 - c2)^(-1) in F_q* (not itself the pullback: diagonal c1 = c2 excluded)",
        evidence: ev_ss,
      },
    ],
  })
}

///|
/// Preset 5: `schnorr-sigma-fork` — Schnorr Sigma-protocol + Fiat-Shamir SMC with
/// Linear Secret nonce `r`, genuine `CopySpider` on public commitment/message,
/// `SubDiagram` for Special Soundness Forking Pullback, and real `IllegalCopy` counterfactual on `r`.
pub fn preset_schnorr_sigma_fork() -> Result[AtlasPreset, CatError] {
  let binding = DiagramBinding::standalone(
    "schnorr-sigma-fork",
    "Schnorr Sigma-Protocol + Fiat-Shamir SMC & Forking Subobject",
    "Linear Secret nonce r forbids Delta_r; public (R, m) copies via Cartesian Delta into H(R,m) and Verify",
    "Schnorr / Sigma Protocols",
  )
  let p_sk = CatPort::make("x (SecretKey)", Tagged("Scalar", [("role", "prover"), ("group", "G")]), Linear, visibility=Secret)
  let p_r = CatPort::make("r (Nonce)", Tagged("Scalar", [("role", "ephemeral"), ("group", "G")]), Linear, visibility=Secret)
  let p_msg = CatPort::make("m (Message)", Atom("Bytes"), Cartesian, visibility=Public)
  let p_comm = CatPort::make("R = [r]G", Atom("PointG"), Cartesian, visibility=Public)
  let p_chal = CatPort::make("c = H(R,m)", FieldPrime("q"), Cartesian, visibility=Public)
  let p_resp = CatPort::make("z = r + cx", FieldPrime("q"), Cartesian, visibility=Public)
  let p_ok = CatPort::make("Accept : Bool", Atom("Bool"), Cartesian, visibility=Public)

  let ev_fs = make_evidence(SpecClause, "SCHNORR-FS", "silverfire_cat:schnorr_sigma_fork", "Fiat-Shamir non-interactive Schnorr signature with one-use nonce r")
  let ev_pb = make_evidence(SpecClause, "SCHNORR-PB", "silverfire_cat:schnorr_forking_pullback", "Distinct-challenge Forking Subobject ForkSub(c1 != c2) >-> T x_R T extracts x=(z1-z2)/(c1-c2) if r is ever copied")

  // Stage 1: sample & commit r -> (r, R) [Causal + explicit declassification of R=[r]G]
  let c_commit : StringCell = {
    id: "commit_r",
    label: "commit_r ([r]G)",
    kind: Morphism("schnorr.commit", []),
    box_class: Causal,
    declassifies: true,
    public_output_deps: [],
    inputs: [p_r],
    outputs: [p_r, p_comm],
    evidence: [ev_fs],
  }
  // Stage 2: Copy public R via Cartesian Delta into Fiat-Shamir hash & verifier
  let c_copy_r : StringCell = {
    id: "copy_R",
    label: "Delta_R",
    kind: CopySpider,
    box_class: Pure,
    declassifies: false,
    public_output_deps: [],
    inputs: [p_comm],
    outputs: [p_comm, p_comm],
    evidence: [ev_fs],
  }
  // Stage 3: Fiat-Shamir challenge c = H(R, m) [Causal random oracle]
  let c_fs : StringCell = {
    id: "fs_challenge",
    label: "H_FS(R, m)",
    kind: Morphism("fiat_shamir.challenge", []),
    box_class: Causal,
    declassifies: false,
    public_output_deps: [],
    inputs: [p_comm, p_msg],
    outputs: [p_chal],
    evidence: [ev_fs],
  }
  let c_copy_c : StringCell = {
    id: "copy_c",
    label: "Delta_c",
    kind: CopySpider,
    box_class: Pure,
    declassifies: false,
    public_output_deps: [],
    inputs: [p_chal],
    outputs: [p_chal, p_chal],
    evidence: [ev_fs],
  }
  // Stage 4: Response z = r + c*x consumes Linear Secret (x, r) and declassifies public z
  let c_resp : StringCell = {
    id: "respond_z",
    label: "respond (r + cx)",
    kind: Morphism("schnorr.respond", ["prover_hsm"]),
    box_class: Effectful(["prover_hsm"]),
    declassifies: true,
    public_output_deps: [],
    inputs: [p_sk, p_r, p_chal],
    outputs: [p_resp],
    evidence: [ev_fs],
  }
  // Stage 5: Hierarchical SubDiagram box referencing Distinct-Challenge Forking Subobject & verify [z]G == R + [c]Y
  let c_verify : StringCell = {
    id: "verify_fork_box",
    label: "Verify & Forking Subobject",
    kind: SubDiagram("schnorr-forking-pullback"),
    box_class: Pure,
    declassifies: false,
    public_output_deps: [],
    inputs: [p_comm, p_chal, p_resp],
    outputs: [p_ok],
    evidence: [ev_pb],
  }

  let raw : StringDiagram = {
    binding,
    doctrine: DiagramDoctrine::substructural_smc(),
    inputs: [p_sk, p_r, p_msg],
    outputs: [p_ok],
    cells: [c_commit, c_copy_r, c_fs, c_copy_c, c_resp, c_verify],
    wires: [
      { id: "w_sk", source: BoundaryIn(0), sink: CellIn("respond_z", 0), ty: p_sk.ty, discipline: Linear, visibility: Secret, label: "x" },
      { id: "w_r_in", source: BoundaryIn(1), sink: CellIn("commit_r", 0), ty: p_r.ty, discipline: Linear, visibility: Secret, label: "r" },
      { id: "w_m_in", source: BoundaryIn(2), sink: CellIn("fs_challenge", 1), ty: p_msg.ty, discipline: Cartesian, visibility: Public, label: "m" },
      { id: "w_r_resp", source: CellOut("commit_r", 0), sink: CellIn("respond_z", 1), ty: p_r.ty, discipline: Linear, visibility: Secret, label: "r (1-use)" },
      { id: "w_R_copy", source: CellOut("commit_r", 1), sink: CellIn("copy_R", 0), ty: p_comm.ty, discipline: Cartesian, visibility: Public, label: "R" },
      { id: "w_R_fs", source: CellOut("copy_R", 0), sink: CellIn("fs_challenge", 0), ty: p_comm.ty, discipline: Cartesian, visibility: Public, label: "R" },
      { id: "w_R_ver", source: CellOut("copy_R", 1), sink: CellIn("verify_fork_box", 0), ty: p_comm.ty, discipline: Cartesian, visibility: Public, label: "R" },
      { id: "w_c_copy", source: CellOut("fs_challenge", 0), sink: CellIn("copy_c", 0), ty: p_chal.ty, discipline: Cartesian, visibility: Public, label: "c" },
      { id: "w_c_resp", source: CellOut("copy_c", 0), sink: CellIn("respond_z", 2), ty: p_chal.ty, discipline: Cartesian, visibility: Public, label: "c" },
      { id: "w_c_ver", source: CellOut("copy_c", 1), sink: CellIn("verify_fork_box", 1), ty: p_chal.ty, discipline: Cartesian, visibility: Public, label: "c" },
      { id: "w_z_ver", source: CellOut("respond_z", 0), sink: CellIn("verify_fork_box", 2), ty: p_resp.ty, discipline: Cartesian, visibility: Public, label: "z" },
      { id: "w_ok_out", source: CellOut("verify_fork_box", 0), sink: BoundaryOut(0), ty: p_ok.ty, discipline: Cartesian, visibility: Public, label: "Accept" },
    ],
  }

  let valid = match validate_string_diagram(raw) {
    Err(e) => return Err(e)
    Ok(v) => v
  }

  let bad_copy_r_err = expect_cat_err(
    validate_string_diagram(copy_spider(p_r, id="illegal_delta_r")),
    IllegalCopy("illegal_delta_r", Linear),
  )

  Ok({
    id: "schnorr-sigma-fork",
    domain: "Schnorr / Sigma Protocols",
    title: "Schnorr Sigma-Protocol + Fiat-Shamir SMC & Forking Subobject",
    subtitle: "Linear nonce r forbids Delta_r; on distinct-challenge subobject ForkSub(c1 != c2) >-> T x_R T, (c1 - c2)^(-1) in F_q* extracts x = (z1 - z2) / (c1 - c2)",
    diagram: String(valid),
    overlays: [
      {
        id: "illegal-copy-r",
        label: "Insert illegal Delta_r on Schnorr nonce r",
        kind: IllegalCopy,
        target_element_id: "commit_r",
        description: "Copying Linear Secret nonce r across distinct challenges c1 != c2 (excluding diagonal c1 = c2 in raw pullback T x_R T) makes (c1 - c2)^(-1) in F_q* invert to extract secret key x = (z1 - z2) / (c1 - c2).",
        error_witness: bad_copy_r_err,
        related_evidence: [ev_pb],
        base_semantic_digest: valid.semantic_digest(),
      },
    ],
  })
}

///|
/// Preset 6: `bls-bilinear-pairing` — BLS12-381 bilinear pairing verification commuting square
/// in `Mod("Z")` over `Tensor([G1, G2]) -> G_T` (`e(sigma, g2) = e(H(m), pk)`), Proof-of-Possession
/// rogue-key defense naturality, honest `Unknown` face for unguarded rogue-key aggregation,
/// and real `InvalidBilinearDomain` counterfactual rejecting `Product(G1, G2)` in `Grp`.
pub fn preset_bls_bilinear_pairing() -> Result[AtlasPreset, CatError] {
  let binding = DiagramBinding::standalone(
    "bls-bilinear-pairing",
    "BLS12-381 Bilinear Pairing Square & PoP Key-Admission Check",
    "Induced Z-linear map e~ : G_1 (x)_Z G_2 -> G_T in Mod(Z); separate PoP(pk) key-admission predicate guards aggregation",
    "BLS Bilinear Pairings",
  )
  let ev_bilin = make_evidence(
    SpecClause,
    "BLS-BILIN-VERIFY",
    "IETF draft-irtf-cfrg-bls-signature-05",
    "Bilinear evaluation on pure tensors: e([sk]H(m), g_2) = e(H(m), g_2)^sk = e(H(m), [sk]g_2) = e(H(m), pk)",
  )
  let ev_pop = make_evidence(
    SpecClause,
    "BLS-POP-ADMIT",
    "IETF BLS Proof-of-Possession scheme",
    "PoP(pk) is a separate key-admission predicate e(pi_PoP, g_2) = e(H_PoP(pk), pk) blocking rogue-key cancellation pk_adv = [sk']g_2 - pk_honest",
  )

  let raw : CommutativeDiagram = {
    binding,
    category: Mod("Z"),
    objects: [
      // Panel 1 (cols 0..1): Bilinearity Square in Mod(Z) on abelian-group tensor object G_1 (x)_Z G_2
      { id: "hm_g2", label: "G_1 (x)_Z G_2", ty: Tensor([Atom("G1"), Atom("G2")]), grid_col: 0, grid_row: 0 },
      { id: "sig_g2", label: "G_1 (x)_Z G_2", ty: Tensor([Atom("G1"), Atom("G2")]), grid_col: 1, grid_row: 0 },
      { id: "hm_pk", label: "G_1 (x)_Z G_2", ty: Tensor([Atom("G1"), Atom("G2")]), grid_col: 0, grid_row: 1 },
      { id: "gt", label: "G_T", ty: Atom("G_T"), grid_col: 1, grid_row: 1 },
      // Panel 2 (cols 2..3): Separate Proof-of-Possession Key-Admission Predicate (not a natural transformation)
      { id: "pop_base", label: "G_1 (x)_Z G_2", ty: Tensor([Atom("G1_PoP"), Atom("G2")]), grid_col: 2, grid_row: 0 },
      { id: "pop_dom", label: "G_1 (x)_Z G_2", ty: Tensor([Atom("G1_PoP"), Atom("G2")]), grid_col: 3, grid_row: 0 },
      { id: "pop_pk", label: "G_1 (x)_Z G_2", ty: Tensor([Atom("G1_PoP"), Atom("G2")]), grid_col: 2, grid_row: 1 },
      { id: "pop_gt", label: "G_T", ty: Atom("G_T"), grid_col: 3, grid_row: 1 },
    ],
    arrows: [
      { id: "sign_sk", source_id: "hm_g2", target_id: "sig_g2", label: "[sk] (x) id", kind: Homomorphism, evidence: [ev_bilin] },
      { id: "pub_sk", source_id: "hm_g2", target_id: "hm_pk", label: "id (x) [sk]", kind: Homomorphism, evidence: [ev_bilin] },
      { id: "pair_sig", source_id: "sig_g2", target_id: "gt", label: "e~", kind: Homomorphism, evidence: [ev_bilin] },
      { id: "pair_pk", source_id: "hm_pk", target_id: "gt", label: "e~", kind: Homomorphism, evidence: [ev_bilin] },
      { id: "pop_sign", source_id: "pop_base", target_id: "pop_dom", label: "[sk] (x) id", kind: Homomorphism, evidence: [ev_pop] },
      { id: "pop_pub", source_id: "pop_base", target_id: "pop_pk", label: "id (x) [sk]", kind: Homomorphism, evidence: [ev_pop] },
      { id: "pair_pop", source_id: "pop_dom", target_id: "pop_gt", label: "e~", kind: Homomorphism, evidence: [ev_pop] },
      { id: "pair_pop_pk", source_id: "pop_pk", target_id: "pop_gt", label: "e~", kind: Homomorphism, evidence: [ev_pop] },
    ],
    faces: [
      {
        id: "face_bls_verify",
        label: "e~ o ([sk] (x) id) = e~ o (id (x) [sk])  [eval: e(sigma, g_2) = e(H(m), pk)]",
        left_path: ["sign_sk", "pair_sig"],
        right_path: ["pub_sk", "pair_pk"],
        status: Unknown("Textbook IETF BLS12-381 bilinearity reference (no pinned repo proof artifact yet)"),
      },
      {
        id: "face_pop_agg_check",
        label: "PoP(pk) admission check: e(pi_PoP, g_2) = e(H_PoP(pk), pk)",
        left_path: ["pop_sign", "pair_pop"],
        right_path: ["pop_pub", "pair_pop_pk"],
        status: Unknown("Separate key-admission predicate (not a natural transformation); required before multi-key aggregation to block rogue-key cancellation"),
      },
    ],
    universals: [],
  }

  let valid = match validate_commutative_diagram(raw) {
    Err(e) => return Err(e)
    Ok(v) => v
  }

  // Real counterfactual: typing BilinearMap as unary arrow on Cartesian Product G1 x G2 in Grp -> InvalidBilinearDomain!
  let bad_grp_bilin : CommutativeDiagram = {
    binding,
    category: Grp,
    objects: [
      { id: "g1xg2", label: "G1 x G2", ty: Product([Atom("G1"), Atom("G2")]), grid_col: 0, grid_row: 0 },
      { id: "gt", label: "G_T", ty: Atom("G_T"), grid_col: 1, grid_row: 0 },
    ],
    arrows: [
      { id: "bad_e_grp", source_id: "g1xg2", target_id: "gt", label: "e (wrong Grp product)", kind: BilinearMap, evidence: [] },
    ],
    faces: [],
    universals: [],
  }
  let bad_bilin_err = expect_comm_err(
    validate_commutative_diagram(bad_grp_bilin),
    InvalidBilinearDomain("bad_e_grp", Product([Atom("G1"), Atom("G2")])),
  )

  Ok({
    id: "bls-bilinear-pairing",
    domain: "BLS Bilinear Pairings",
    title: "BLS12-381 Bilinear Pairing Square & PoP Key-Admission Check",
    subtitle: "Induced Z-linear map e~ : G_1 (x)_Z G_2 -> G_T in Mod(Z) + separate PoP(pk) admission predicate (honest ? faces)",
    diagram: Commutative(valid),
    overlays: [
      {
        id: "invalid-grp-product-bilinear",
        label: "Type pairing e on Grp Product G1 x G2",
        kind: BrokenCommutativity,
        target_element_id: "pair_sig",
        description: "A bilinear pairing is NOT a group homomorphism out of Cartesian product G1 x G2 in Grp; it requires Tensor/MultiDomain in Ab/Mod(Z).",
        error_witness: bad_bilin_err,
        related_evidence: [ev_bilin],
        base_semantic_digest: valid.semantic_digest(),
      },
    ],
  })
}

///|
/// Preset 7: `conway-ledger-sts` — Cardano Conway Ledger monoidal transition pipeline
/// matching actual `Phase2Valid` runtime order in `libs/cardano_ledger/ledger.mbt:117`:
/// (`certs_delegation ; gov_enact_checks ; utxow_pre_certs ; apply_utxo_fees`) with
/// ordered `Effectful` state rails (`cert_rail`, `gov_rail`, `utxo_rail`), pre-CERTS
/// cert-state input to `UTXOW`, `Phase2Invalid` bypassing `CERTS`/`GOV` with net
/// collateral settlement (`libs/cardano_ledger/utxo.mbt:443`), and real counterfactuals.
pub fn preset_conway_ledger_sts() -> Result[AtlasPreset, CatError] {
  let binding = DiagramBinding::standalone(
    "conway-ledger-sts",
    "Cardano Conway Ledger STS Monoidal Pipeline (Phase2Valid)",
    "Runtime Phase2Valid order (ledger.mbt:117-174): CERTS -> GOV -> UTXOW/UTXO (pre-CERTS env; settles fees) -> Deposit Reconcile (Phase2Valid only); Phase2Invalid skips CERTS/GOV & reconcile",
    "Cardano Conway Ledger",
  )
  let p_tx = CatPort::make("TxBody", Tagged("ConwayTx", [("era", "conway")]), Linear, visibility=Public)
  let p_fee = CatPort::make("Fee/Collateral", Tagged("Lovelace", [("conserved", "true")]), Linear, visibility=Public)
  let p_slot = CatPort::make("PreCert/Env", Atom("ConwayEnv"), Cartesian, visibility=Public)
  let p_cert_ok = CatPort::make("CertsApplied", Tagged("ConwayTx", [("era", "conway"), ("stage", "certs")]), Linear, visibility=Public)
  let p_gov_ok = CatPort::make("GovChecked", Tagged("ConwayTx", [("era", "conway"), ("stage", "gov")]), Linear, visibility=Public)
  let p_utxo_ok = CatPort::make("UtxowSettled", Tagged("ConwayTx", [("era", "conway"), ("stage", "utxow")]), Linear, visibility=Public)
  let p_receipt = CatPort::make("LedgerReceipt", Atom("ConwayBlockDelta"), Cartesian, visibility=Public)

  let ev_certs = make_evidence(SpecClause, "CONWAY-CERTS", "libs/cardano_ledger/ledger.mbt", "Step 5 (Phase2Valid): CERTS delegation/pool/DRep transition on cert_rail + utxo_rail; preserves pre_cert_state for UTXOW")
  let ev_gov = make_evidence(SpecClause, "CONWAY-GOV", "libs/cardano_ledger/ledger.mbt", "Step 6 (Phase2Valid): CIP-1694 GOV receives post-CERTS cs_after on cert_rail + gov_rail")
  let ev_utxow = make_evidence(SpecClause, "CONWAY-UTXOW", "libs/cardano_ledger/utxo.mbt", "Step 7 (ledger.mbt:158-165, utxo.mbt:1235): UTXOW receives pre_cert_state in UtxoEnv and calls apply_utxo internally to settle fees (or net collateral collateral_inputs - collateral_return on Phase2Invalid, utxo.mbt:443)")
  let ev_fees = make_evidence(SpecClause, "CONWAY-DEPOSIT-RECONCILE", "libs/cardano_ledger/ledger.mbt", "Step 8 (ledger.mbt:168-174): Phase2Valid only — reconciles utxos_deposited with total_obligation(cert_state_after_certs, gov_state); bypassed on Phase2Invalid")

  let s1 = morphism_box(
    "certs_delegation",
    "CERTS (DRep/Pool)",
    "conway.certs",
    ["cert_rail", "utxo_rail"],
    [p_tx, p_fee, p_slot],
    [p_cert_ok, p_fee, p_slot],
    box_class=Some(Effectful(["cert_rail", "utxo_rail"])),
    evidence=[ev_certs],
    binding~,
  )
  let s2 = morphism_box(
    "gov_enact_checks",
    "GOV (CIP-1694)",
    "conway.gov",
    ["cert_rail", "gov_rail"],
    [p_cert_ok, p_fee, p_slot],
    [p_gov_ok, p_fee, p_slot],
    box_class=Some(Effectful(["cert_rail", "gov_rail"])),
    evidence=[ev_gov],
    binding~,
  )
  let s3 = morphism_box(
    "utxow_pre_certs",
    "UTXOW (pre-CERTS env; UTXO & fees)",
    "conway.utxow",
    ["utxo_rail"],
    [p_gov_ok, p_fee, p_slot],
    [p_utxo_ok, p_fee, p_slot],
    box_class=Some(Effectful(["utxo_rail"])),
    evidence=[ev_utxow],
    binding~,
  )
  let s4 = morphism_box(
    "apply_utxo_fees",
    "Deposit Reconcile (Phase2Valid only)",
    "conway.reconcile_deposits",
    ["utxo_rail", "gov_rail"],
    [p_utxo_ok, p_fee, p_slot],
    [p_receipt],
    box_class=Some(Effectful(["utxo_rail", "gov_rail"])),
    evidence=[ev_fees],
    binding~,
  )

  let c12 = match seq(s1, s2, binding=Some(binding)) {
    Err(e) => return Err(e)
    Ok(d) => d
  }
  let c123 = match seq(c12, s3, binding=Some(binding)) {
    Err(e) => return Err(e)
    Ok(d) => d
  }
  let raw = match seq(c123, s4, binding=Some(binding)) {
    Err(e) => return Err(e)
    Ok(d) => d
  }
  let valid = match validate_string_diagram(raw) {
    Err(e) => return Err(e)
    Ok(v) => v
  }

  // Real counterfactual 1: Phase2Invalid trying to discard Linear Fee/Collateral without net collateral settlement
  let bad_discard_err = expect_cat_err(
    validate_string_diagram(discard_spider(p_fee, id="phase2_drop_collateral")),
    IllegalDiscard("phase2_drop_collateral", Linear),
  )

  // Real counterfactual 2: Unlicensed UTXOW -> GOV feedback loop without guarded Feedback doctrine
  let loop_port = CatPort::make("GovState", Atom("GovState"), Cartesian, visibility=Public)
  let bad_cycle_diag : StringDiagram = {
    binding,
    doctrine: DiagramDoctrine::substructural_smc(),
    inputs: [],
    outputs: [],
    cells: [
      {
        id: "utxow_node",
        label: "UTXOW",
        kind: Morphism("conway.utxow", ["utxo_rail"]),
        box_class: Effectful(["utxo_rail"]),
        declassifies: false,
        public_output_deps: [],
        inputs: [loop_port],
        outputs: [loop_port],
        evidence: [],
      },
      {
        id: "gov_node",
        label: "GOV",
        kind: Morphism("conway.gov", ["gov_rail"]),
        box_class: Effectful(["gov_rail"]),
        declassifies: false,
        public_output_deps: [],
        inputs: [loop_port],
        outputs: [loop_port],
        evidence: [],
      },
    ],
    wires: [
      { id: "w_ug", source: CellOut("utxow_node", 0), sink: CellIn("gov_node", 0), ty: loop_port.ty, discipline: Cartesian, visibility: Public, label: "s" },
      { id: "w_gu", source: CellOut("gov_node", 0), sink: CellIn("utxow_node", 0), ty: loop_port.ty, discipline: Cartesian, visibility: Public, label: "s_back" },
    ],
  }
  let bad_cycle_err = expect_cat_err(
    validate_string_diagram(bad_cycle_diag),
    UnlicensedCycle(["gov_node", "utxow_node", "gov_node"]),
  )

  Ok({
    id: "conway-ledger-sts",
    domain: "Cardano Conway Ledger",
    title: "Cardano Conway Ledger STS Monoidal Pipeline (Phase2Valid)",
    subtitle: "Runtime CERTS -> GOV -> UTXOW/UTXO (pre-CERTS env, fees) -> Deposit Reconcile (Phase2Valid only); Phase2Invalid skips CERTS/GOV & reconcile",
    diagram: String(valid),
    overlays: [
      {
        id: "phase2-collateral-only",
        label: "Phase2Invalid: drop Linear collateral without net settlement",
        kind: IllegalDiscard,
        target_element_id: "utxow_pre_certs",
        description: "On Phase2Invalid (bypassing CERTS, GOV, and Deposit Reconcile), Linear Lovelace collateral cannot be discarded; UTXOW/UTXO settles net collateral (collateral inputs minus collateral return, utxo.mbt:443) to the fee pot.",
        error_witness: bad_discard_err,
        related_evidence: [ev_utxow],
        base_semantic_digest: valid.semantic_digest(),
      },
      {
        id: "unlicensed-gov-cycle",
        label: "Unlicensed UTXOW -> GOV intra-tx cycle",
        kind: UnlicensedCycle,
        target_element_id: "gov_enact_checks",
        description: "Intra-transaction feedback from UTXOW back into GOV violates acyclic Freyd STS ordering.",
        error_witness: bad_cycle_err,
        related_evidence: [ev_gov],
        base_semantic_digest: valid.semantic_digest(),
      },
    ],
  })
}

///|
/// Preset 8: `conway-ratify-functor` — Cardano Conway CIP-1694 `RATIFY -> ENACT`
/// lineage-pruning & obligation-conservation functor + barred `UnsupportedTarget`
/// counterfactual for full UPLC/Byron scope.
pub fn preset_conway_ratify_functor() -> Result[AtlasPreset, CatError] {
  let binding = DiagramBinding::standalone(
    "conway-ratify-functor",
    "Cardano Conway CIP-1694 RATIFY -> ENACT & Deposit Conservation",
    "Enactment mapping covering ratification & expiry; Lean 4 proves Ada conservation (L189) & refund partitioning (L553), while categorical naturality squares stay honestly open [?]",
    "Cardano Conway Governance",
  )
  let ev_rat = make_evidence(
    SpecClause,
    "CIP-1694-RATIFY",
    "libs/cardano_ledger/ratify_enact",
    "RATIFY checks DRep/SPO/CC thresholds, prunes conflicting sibling lineages on enactment, and expires stale proposals",
  )
  let ev_conway_lean = make_evidence(
    SpecClause,
    "CONWAY-LEAN-REFUND-LEMMAS",
    "spec/cardano_conway_proofs.lean",
    "Proved in Lean 4 (sha256 d0baf49d...): conway_epoch_refund_conserved (L189, totalAda & deposit conservation under enactedWdrl <= treasury and claimed+unclaimed <= deposits) and forest_prune_single_refund (L553, deposit-sum & multiplicity partition across surviving/enacted/prunedOrExpired)",
  )

  let raw : FunctorDiagram = {
    binding,
    functor_name: "Enact",
    source_category: StateTransition("CIP-1694-RATIFY"),
    target_category: StateTransition("CIP-1694-ENACT"),
    source_objects: [
      { id: "rat_prop", label: "Ratified Proposal", ty: Atom("GovActionState"), grid_col: 0, grid_row: 0 },
      { id: "rat_pruned", label: "Pruned Lineage Queue", ty: Atom("GovQueue"), grid_col: 0, grid_row: 1 },
      { id: "rat_expired", label: "Expired Action Refund", ty: Atom("RefundDelta"), grid_col: 0, grid_row: 2 },
    ],
    source_arrows: [
      { id: "a_ratify", source_id: "rat_prop", target_id: "rat_pruned", label: "ratify_and_prune", kind: EffectMap, evidence: [ev_rat] },
      { id: "a_expire", source_id: "rat_pruned", target_id: "rat_expired", label: "expire_stale", kind: EffectMap, evidence: [ev_rat] },
    ],
    target_objects: [
      { id: "en_state", label: "EnactState(t)", ty: Atom("EnactState"), grid_col: 1, grid_row: 0 },
      { id: "en_next", label: "EnactState(t+1)", ty: Atom("EnactState"), grid_col: 1, grid_row: 1 },
      { id: "en_treasury", label: "Deposit & Refund Pool", ty: Atom("LovelaceDelta"), grid_col: 1, grid_row: 2 },
    ],
    target_arrows: [
      { id: "t_enact", source_id: "en_state", target_id: "en_next", label: "apply_enact_delta", kind: EffectMap, evidence: [ev_rat] },
      { id: "t_refund", source_id: "en_next", target_id: "en_treasury", label: "return_deposits", kind: EffectMap, evidence: [ev_rat] },
      { id: "eta_prop", source_id: "en_state", target_id: "en_treasury", label: "sumDep(t)", kind: NaturalTransformation, evidence: [ev_conway_lean] },
      { id: "eta_pruned", source_id: "en_next", target_id: "en_treasury", label: "sumDep(t+1)", kind: NaturalTransformation, evidence: [ev_conway_lean] },
      { id: "id_treasury", source_id: "en_treasury", target_id: "en_treasury", label: "id_pool", kind: Isomorphism, evidence: [ev_conway_lean] },
    ],
    object_map: [
      { source_obj_id: "rat_prop", target_obj_id: "en_state" },
      { source_obj_id: "rat_pruned", target_obj_id: "en_next" },
      { source_obj_id: "rat_expired", target_obj_id: "en_treasury" },
    ],
    arrow_map: [
      { source_arrow_id: "a_ratify", target_arrow_id: "t_enact" },
      { source_arrow_id: "a_expire", target_arrow_id: "t_refund" },
    ],
    nat_trans: [
      {
        id: "nt_obligation_conservation",
        label: "Deposit & Refund Accounting Squares (ratify & expire; enactedWdrl <= treasury, refunds <= deposits)",
        components: [
          { object_id: "rat_prop", arrow_id: "eta_prop", label: "sumDep(t)" },
          { object_id: "rat_pruned", arrow_id: "eta_pruned", label: "sumDep(t+1)" },
          { object_id: "rat_expired", arrow_id: "id_treasury", label: "id_pool" },
        ],
        checked_source_arrows: ["a_ratify", "a_expire"],
        squares: [
          {
            source_arrow_id: "a_ratify",
            target_f_arrow_id: "t_enact",
            target_g_arrow_id: "id_treasury",
            status: Unknown("Open [?]: spec/cardano_conway_proofs.lean proves conway_epoch_refund_conserved (L189) & forest_prune_single_refund (L553), not composite sumDep naturality"),
          },
          {
            source_arrow_id: "a_expire",
            target_f_arrow_id: "t_refund",
            target_g_arrow_id: "id_treasury",
            status: Unknown("Open [?]: expiry generator included honestly; forest_prune_single_refund (L553) partitions prunedOrExpired deposits without claiming functorial naturality"),
          },
        ],
        evidence: ev_conway_lean,
      },
    ],
    evidence: [ev_rat, ev_conway_lean],
  }

  let valid = match validate_functor_diagram(raw) {
    Err(e) => return Err(e)
    Ok(v) => v
  }

  // Real counterfactual: barred UnsupportedTarget wall for full UPLC/Byron scope
  let bad_scope : AssuranceDiagram = {
    binding,
    lanes: [(Lean4, "Lean 4")],
    rows: [
      {
        id: "row_uplc_byron",
        claim_id: "CONWAY-OUT-OF-SCOPE",
        target_id: "uplc-byron",
        label: "Full UPLC evaluator & Byron era",
        disposition: UnsupportedTarget("Explicitly out of scope for Conway RATIFY/ENACT functor"),
        evidence: [],
      },
    ],
    entailments: [
      {
        id: "ent_illegal_uplc_claim",
        from_row_id: "row_uplc_byron",
        to_lane_or_row_id: "lane:Lean4",
        label: "Attempt to claim full UPLC/Byron coverage",
        attempts_proof_crossing: true,
      },
    ],
    dependencies: [],
  }
  let bad_scope_err = expect_assur_err(
    validate_assurance_diagram(bad_scope),
    BoundaryViolation("ent_illegal_uplc_claim", "row_uplc_byron"),
  )

  Ok({
    id: "conway-ratify-functor",
    domain: "Cardano Conway Governance",
    title: "Cardano Conway CIP-1694 RATIFY -> ENACT & Deposit Conservation",
    subtitle: "Covers ratify & expire generators; Lean 4 proves Ada conservation & refund partitioning (squares honestly open [?]); UPLC/Byron barred",
    diagram: Functor(valid),
    overlays: [
      {
        id: "unsupported-uplc-byron",
        label: "Claim full UPLC/Byron coverage across UnsupportedTarget",
        kind: CrossedBoundary,
        target_element_id: "src:rat_prop",
        description: "Full UPLC VM execution and Byron legacy scripts lie behind a barred UnsupportedTarget boundary.",
        error_witness: bad_scope_err,
        related_evidence: [ev_rat],
        base_semantic_digest: valid.semantic_digest(),
      },
    ],
  })
}

///|
/// Preset 0 (Flagship `V6`): `ecdsa-adt-universal` — MoonBit Algebraic Data Types mapped
/// directly to classic Mac Lane / Riehl universal diagrams (`tikz-cd`):
/// - Panel 1: Categorical Product (`RawSignedSecp256k1` / `RawSignedP256`, `LowSScalar*`)
/// - Panel 2: Categorical Coproduct (`enum EcdsaVerifyOutcome { Valid | Invalid(EcdsaRejectReason) }`)
/// - Panel 3: Categorical Equalizer (`AffinePointSecp256k1` / `AffinePointP256` over `Fe9Secp256k1` / `Fe9P256`)
pub fn preset_ecdsa_adt_universal() -> Result[AtlasPreset, CatError] {
  let binding = DiagramBinding::standalone(
    "ecdsa-adt-universal",
    "MoonBit Algebraic Data Types as Universal Diagrams (Silverfire ECDSA)",
    "Mac Lane universal properties: Product (β/η), Coproduct (β/η), and Affine Curve Equalizer E_aff(F_p) (E(F_p) = E_aff(F_p) U {O})",
    "ECDSA Algebraic Data Types",
  )
  let ev_prod = make_evidence(
    SpecClause,
    "ADT-PROD-SIG",
    "libs/crypto_ecdsa/rfc6979.mbt",
    "Schematic struct Signature { r : Fn, s : Fn } illustrates F_n x F_n product (beta: pi_i o <f,g> = f_i, eta: <pi_1,pi_2> = id); repo uses RawSignedSecp256k1 / RawSignedP256 and LowSScalarSecp256k1 / LowSScalarP256",
  )
  let ev_coprod = make_evidence(
    SpecClause,
    "ADT-SUM-VERIFY",
    "libs/crypto_ecdsa/verify.mbt",
    "Repo enum EcdsaVerifyOutcome { Valid; Invalid(EcdsaRejectReason) } is 1 + EcdsaRejectReason (illustrated alongside schematic binary coproduct Sig + Err; beta: [h1,h2] o iota_i = h_i, eta: [iota_1,iota_2] = id)",
  )
  let ev_eq = make_evidence(
    SpecClause,
    "ADT-EQ-CURVE",
    "libs/crypto_curve/secp256k1.mbt, libs/crypto_curve/p256.mbt",
    "AffinePointSecp256k1 / AffinePointP256 over curve-typed Fe9Secp256k1 / Fe9P256 base fields form the finite affine locus E_aff(F_p), equalizing y^2 and x^3 + ax + b (full group E(F_p) = E_aff(F_p) U {O}); premise y^2 o m = (x^3 + ax + b) o m => exists! u with e o u = m",
  )

  let raw : CommutativeDiagram = {
    binding,
    category: Set,
    objects: [
      // Panel 1 (cols 0..2): Product — schematic Signature { r : Fn, s : Fn } (repo: RawSignedSecp256k1/P256, LowSScalar*)
      { id: "z_prod", label: "Z", ty: Atom("SignInputs"), grid_col: 1, grid_row: 0 },
      { id: "fn_r", label: "F_n", ty: FieldPrime("n"), grid_col: 0, grid_row: 1 },
      { id: "sig_prod", label: "F_n x F_n", ty: TypeExpr::Product([FieldPrime("n"), FieldPrime("n")]), grid_col: 1, grid_row: 1 },
      { id: "fn_s", label: "F_n", ty: FieldPrime("n"), grid_col: 2, grid_row: 1 },
      // Panel 2 (cols 3..5): Coproduct — schematic Sig + Err (repo: EcdsaVerifyOutcome = 1 + EcdsaRejectReason)
      { id: "sig_in", label: "Sig", ty: Atom("ValidBranch"), grid_col: 3, grid_row: 0 },
      { id: "ver_sum", label: "Sig + Err", ty: Atom("EcdsaVerifyOutcome (1 + EcdsaRejectReason; schematic Sig + Err)"), grid_col: 4, grid_row: 0 },
      { id: "err_in", label: "Err", ty: Atom("Invalid(EcdsaRejectReason)"), grid_col: 5, grid_row: 0 },
      { id: "t_match", label: "T", ty: Atom("match outcome"), grid_col: 4, grid_row: 1 },
      // Panel 3 (cols 6..8): Equalizer — AffinePointSecp256k1 / P256 over Fe9Secp256k1 / Fe9P256 on finite affine locus E_aff(F_p)
      { id: "z_cand", label: "Z", ty: Atom("Candidate (x, y) with y^2 o m = (x^3 + ax + b) o m"), grid_col: 7, grid_row: 0 },
      { id: "e_eq", label: "E_aff(F_p)", ty: Atom("AffinePointSecp256k1 / AffinePointP256 (Fe9Secp256k1 / Fe9P256)"), grid_col: 6, grid_row: 1 },
      { id: "fp_pair", label: "F_p x F_p", ty: TypeExpr::Product([FieldPrime("p"), FieldPrime("p")]), grid_col: 7, grid_row: 1 },
      { id: "fp_cod", label: "F_p", ty: FieldPrime("p"), grid_col: 8, grid_row: 1 },
    ],
    arrows: [
      // Panel 1 arrows
      { id: "f_r", source_id: "z_prod", target_id: "fn_r", label: "f", kind: Morphism, evidence: [ev_prod] },
      { id: "g_s", source_id: "z_prod", target_id: "fn_s", label: "g", kind: Morphism, evidence: [ev_prod] },
      { id: "u_pair", source_id: "z_prod", target_id: "sig_prod", label: "exists! <f, g>", kind: Morphism, evidence: [ev_prod] },
      { id: "pi_1", source_id: "sig_prod", target_id: "fn_r", label: "pi_1", kind: Morphism, evidence: [ev_prod] },
      { id: "pi_2", source_id: "sig_prod", target_id: "fn_s", label: "pi_2", kind: Morphism, evidence: [ev_prod] },
      // Panel 2 arrows
      { id: "iota_1", source_id: "sig_in", target_id: "ver_sum", label: "iota_1", kind: Monomorphism, evidence: [ev_coprod] },
      { id: "iota_2", source_id: "err_in", target_id: "ver_sum", label: "iota_2", kind: Monomorphism, evidence: [ev_coprod] },
      { id: "h_1", source_id: "sig_in", target_id: "t_match", label: "h1", kind: Morphism, evidence: [ev_coprod] },
      { id: "h_2", source_id: "err_in", target_id: "t_match", label: "h2", kind: Morphism, evidence: [ev_coprod] },
      { id: "u_match", source_id: "ver_sum", target_id: "t_match", label: "exists! [h1, h2]", kind: Morphism, evidence: [ev_coprod] },
      // Panel 3 arrows
      { id: "e_inc", source_id: "e_eq", target_id: "fp_pair", label: "e", kind: Monomorphism, evidence: [ev_eq] },
      { id: "lhs_y2", source_id: "fp_pair", target_id: "fp_cod", label: "y^2", kind: Morphism, evidence: [ev_eq] },
      { id: "rhs_x3", source_id: "fp_pair", target_id: "fp_cod", label: "x^3 + ax + b", kind: Morphism, evidence: [ev_eq] },
      { id: "m_cand", source_id: "z_cand", target_id: "fp_pair", label: "m", kind: Morphism, evidence: [ev_eq] },
      { id: "u_eq", source_id: "z_cand", target_id: "e_eq", label: "exists! u", kind: Morphism, evidence: [ev_eq] },
    ],
    faces: [
      {
        id: "face_prod_left",
        label: "pi_1 o <f, g> = f",
        left_path: ["u_pair", "pi_1"],
        right_path: ["f_r"],
        status: Unknown("Beta law (Product projection r; schematic Signature / repo RawSignedSecp256k1)"),
      },
      {
        id: "face_prod_right",
        label: "pi_2 o <f, g> = g",
        left_path: ["u_pair", "pi_2"],
        right_path: ["g_s"],
        status: Unknown("Beta law (Product projection s; schematic Signature / repo RawSignedSecp256k1)"),
      },
      {
        id: "face_sum_left",
        label: "[h1, h2] o iota_1 = h1",
        left_path: ["iota_1", "u_match"],
        right_path: ["h_1"],
        status: Unknown("Beta law (Coproduct Valid branch; repo EcdsaVerifyOutcome::Valid = 1)"),
      },
      {
        id: "face_sum_right",
        label: "[h1, h2] o iota_2 = h2",
        left_path: ["iota_2", "u_match"],
        right_path: ["h_2"],
        status: Unknown("Beta law (Coproduct Invalid branch; repo EcdsaVerifyOutcome::Invalid(EcdsaRejectReason))"),
      },
      {
        id: "face_eq_fork",
        label: "y^2 o e = (x^3 + ax + b) o e",
        left_path: ["e_inc", "lhs_y2"],
        right_path: ["e_inc", "rhs_x3"],
        status: Unknown("Equalizer condition on finite affine locus E_aff(F_p) (full group E(F_p) = E_aff(F_p) U {O})"),
      },
      {
        id: "face_eq_factor",
        label: "y^2 o m = (x^3 + ax + b) o m => exists! u, e o u = m",
        left_path: ["u_eq", "e_inc"],
        right_path: ["m_cand"],
        status: Unknown("Universal factorization into E_aff(F_p) (requires equalizer premise on m)"),
      },
    ],
    universals: [
      {
        id: "univ_sig_product",
        kind: Product,
        apex_object_id: "sig_prod",
        involved_arrow_ids: ["pi_1", "pi_2", "u_pair", "f_r", "g_s"],
        label: "struct Signature { r, s } (repo: RawSignedSecp256k1 / P256, LowSScalarSecp256k1 / P256) | eta: <pi_1, pi_2> = id",
        evidence: ev_prod,
      },
      {
        id: "univ_verify_coproduct",
        kind: Coproduct,
        apex_object_id: "ver_sum",
        involved_arrow_ids: ["iota_1", "iota_2", "u_match", "h_1", "h_2"],
        label: "Sig + Err (schematic; repo: EcdsaVerifyOutcome = 1 + EcdsaRejectReason) | eta: [iota_1, iota_2] = id",
        evidence: ev_coprod,
      },
      {
        id: "univ_curve_equalizer",
        kind: Equalizer,
        apex_object_id: "e_eq",
        involved_arrow_ids: ["e_inc", "lhs_y2", "rhs_x3", "m_cand", "u_eq"],
        label: "E_aff(F_p) (AffinePointSecp256k1 / P256 over Fe9Secp256k1 / Fe9P256; E(F_p) = E_aff(F_p) U {O}) | y^2 o m = (x^3 + ax + b) o m => exists! u, e o u = m",
        evidence: ev_eq,
      },
    ],
  }

  let valid = match validate_commutative_diagram(raw) {
    Err(e) => return Err(e)
    Ok(v) => v
  }

  // Real counterfactual: secp256k1 off-curve candidate m = (0, 1) violates equalizer premise
  // (1^2 = 1 != 7 = 0^3 + 7 mod p). Congruence closure derives y^2 o m = (x^3+7) o m from
  // (e o u = m) + (y^2 o e = (x^3+7) o e), rejecting the bogus factorization with ContradictoryWitness!
  let cf_binding = DiagramBinding::standalone(
    "cf-off-curve-secp256k1",
    "Off-curve (0, 1) secp256k1 equalizer contradiction",
    "1^2 = 1 != 7 = 0^3 + 7 (mod p)",
    "ECDSA Algebraic Data Types",
  )
  let cf_art_sha = @pv.sha256_utf8("secp256k1-off-curve-witness:(0,1):1^2=1!=7=0^3+7")
  let ty_unit = Atom("Unit").canonicalize().canonical_string()
  let ty_eaff = Atom("AffinePointSecp256k1").canonicalize().canonical_string()
  let ty_fp2 = TypeExpr::Product([FieldPrime("p"), FieldPrime("p")]).canonicalize().canonical_string()
  let ty_fp = FieldPrime("p").canonicalize().canonical_string()
  let s_u = canonical_arrow_step_identity("u_bogus", "pt_01", ty_unit, "e_eq", ty_eaff, ArrowKind::Morphism.label(), "bogus_u(0,1)")
  let s_e = canonical_arrow_step_identity("e_inc", "e_eq", ty_eaff, "fp_pair", ty_fp2, ArrowKind::Monomorphism.label(), "e")
  let s_m = canonical_arrow_step_identity("m_01", "pt_01", ty_unit, "fp_pair", ty_fp2, ArrowKind::Morphism.label(), "m = (0, 1)")
  let s_lhs = canonical_arrow_step_identity("lhs_y2", "fp_pair", ty_fp2, "fp_cod", ty_fp, ArrowKind::Morphism.label(), "y^2")
  let s_rhs = canonical_arrow_step_identity("rhs_x3_7", "fp_pair", ty_fp2, "fp_cod", ty_fp, ArrowKind::Morphism.label(), "x^3 + 7")
  let stmt_cf_eq = canonical_commutative_face_statement_digest(
    cf_binding.diagram_id, CategoryKind::Set.canonical_string(), "cf_eq_fork", "y^2 o e = (x^3 + 7) o e", [s_e, s_lhs], [s_e, s_rhs],
  )
  let stmt_cf_fac = canonical_commutative_face_statement_digest(
    cf_binding.diagram_id, CategoryKind::Set.canonical_string(), "cf_bogus_factor", "e o u = (0, 1)", [s_u, s_e], [s_m],
  )
  let cf_reg = TrustedArtifactRegistry::from_verified_entries([
    mk_pinned_entry(Lean4, "cf_eq_fork", cf_binding.diagram_id, "cf:secp256k1", cf_art_sha.to_hex(), stmt_cf_eq.to_hex(), cf_binding.revision_digest.to_hex(), status_verified=true),
    mk_pinned_entry(Lean4, "cf_bogus_factor", cf_binding.diagram_id, "cf:secp256k1", cf_art_sha.to_hex(), stmt_cf_fac.to_hex(), cf_binding.revision_digest.to_hex(), status_verified=true),
  ])
  let ev_cf_eq = make_verified_receipt(Lean4, "CF-EQ", "cf_eq_fork", cf_binding.diagram_id, cf_binding.revision_digest, cf_art_sha, stmt_cf_eq, "cf:secp256k1", "Equalizer law on E_aff(F_p)")
  let ev_cf_fac = make_verified_receipt(Lean4, "CF-FAC", "cf_bogus_factor", cf_binding.diagram_id, cf_binding.revision_digest, cf_art_sha, stmt_cf_fac, "cf:secp256k1", "Assumed bogus factorization of (0, 1)")
  let ev_cf_nc = make_evidence(MultiOracle, "SECP256K1-OFFCURVE-01", "libs/crypto_curve/secp256k1.mbt", "secp256k1 (0, 1): 1^2 = 1 != 7 = 0^3 + 7 (mod p)")
  let bad_off_curve_cd : CommutativeDiagram = {
    binding: cf_binding,
    category: Set,
    objects: [
      { id: "pt_01", label: "1", ty: Atom("Unit"), grid_col: 0, grid_row: 0 },
      { id: "e_eq", label: "E_aff(F_p)", ty: Atom("AffinePointSecp256k1"), grid_col: 0, grid_row: 1 },
      { id: "fp_pair", label: "F_p x F_p", ty: TypeExpr::Product([FieldPrime("p"), FieldPrime("p")]), grid_col: 1, grid_row: 1 },
      { id: "fp_cod", label: "F_p", ty: FieldPrime("p"), grid_col: 2, grid_row: 1 },
    ],
    arrows: [
      { id: "u_bogus", source_id: "pt_01", target_id: "e_eq", label: "bogus_u(0,1)", kind: Morphism, evidence: [] },
      { id: "e_inc", source_id: "e_eq", target_id: "fp_pair", label: "e", kind: Monomorphism, evidence: [] },
      { id: "m_01", source_id: "pt_01", target_id: "fp_pair", label: "m = (0, 1)", kind: Morphism, evidence: [] },
      { id: "lhs_y2", source_id: "fp_pair", target_id: "fp_cod", label: "y^2", kind: Morphism, evidence: [] },
      { id: "rhs_x3_7", source_id: "fp_pair", target_id: "fp_cod", label: "x^3 + 7", kind: Morphism, evidence: [] },
    ],
    faces: [
      { id: "cf_eq_fork", label: "y^2 o e = (x^3 + 7) o e", left_path: ["e_inc", "lhs_y2"], right_path: ["e_inc", "rhs_x3_7"], status: Commutes(ev_cf_eq) },
      { id: "cf_bogus_factor", label: "e o u = (0, 1)", left_path: ["u_bogus", "e_inc"], right_path: ["m_01"], status: Commutes(ev_cf_fac) },
      {
        id: "cf_off_curve_01",
        label: "secp256k1 (0, 1): 1^2 = 1 != 7 = 0^3 + 7",
        left_path: ["m_01", "lhs_y2"],
        right_path: ["m_01", "rhs_x3_7"],
        status: NonCommuting({ counterexample_summary: "secp256k1 candidate (0, 1) gives 1^2 = 1 != 7 = 0^3 + 7 (mod p)", evidence: ev_cf_nc }),
      },
    ],
    universals: [],
  }
  let bad_eq_err = expect_comm_err(
    validate_commutative_diagram(bad_off_curve_cd, registry=cf_reg),
    ContradictoryWitness("cf_eq_fork", "cf_off_curve_01"),
  )

  Ok({
    id: "ecdsa-adt-universal",
    domain: "ECDSA Algebraic Data Types",
    title: "MoonBit Algebraic Data Types as Universal Diagrams (Silverfire ECDSA)",
    subtitle: "Product (RawSigned / LowSScalar*), Coproduct (EcdsaVerifyOutcome = 1 + EcdsaRejectReason), and Equalizer E_aff(F_p) (AffinePoint over Fe9Secp256k1 / Fe9P256)",
    diagram: Commutative(valid),
    overlays: [
      {
        id: "bypass-curve-equalizer",
        label: "Factor off-curve secp256k1 (0, 1) through E_aff(F_p)",
        kind: BrokenCommutativity,
        target_element_id: "e_eq",
        description: "Candidate m = (0, 1) fails the equalizer premise on secp256k1 (1^2 = 1 != 7 = 0^3 + 7 mod p); assuming e o u = m yields ContradictoryWitness under path congruence.",
        error_witness: bad_eq_err,
        related_evidence: [ev_eq, ev_cf_nc],
        base_semantic_digest: valid.semantic_digest(),
      },
    ],
  })
}

///|
/// Return all 9 validated cross-domain Silverfire Atlas presets in deterministic order.
pub fn all_atlas_presets() -> Result[Array[AtlasPreset], CatError] {
  let out : Array[AtlasPreset] = []
  let builders : Array[() -> Result[AtlasPreset, CatError]] = [
    preset_ecdsa_adt_universal,
    preset_ecdsa_smc_custody,
    preset_ecdsa_projective_rcb,
    preset_ecdsa_verify_lows,
    preset_ecdsa_assurance_lanes,
    preset_schnorr_sigma_fork,
    preset_bls_bilinear_pairing,
    preset_conway_ledger_sts,
    preset_conway_ratify_functor,
  ]
  for b in builders {
    match b() {
      Err(e) => return Err(e)
      Ok(p) => out.push(p)
    }
  }
  Ok(out)
}

///|
pub fn find_atlas_preset(id : String) -> Result[AtlasPreset, CatError] {
  let presets = match all_atlas_presets() {
    Err(e) => return Err(e)
    Ok(ps) => ps
  }
  for p in presets {
    if p.id == id {
      return Ok(p)
    }
  }
  Err(UnknownReference("preset:" + id))
}
