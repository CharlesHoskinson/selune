///|
/// Functors, checked Natural Transformation squares (`SF-CAT-13`, `SF-CAT-21`, `SF-CAT-22`),
/// algebraic arrow checks on functor categories (Audit `SF-CAT-09`), Monotone Poset
/// Assurance Diagrams (`SF-CAT-10`, `SF-CAT-11`, `SF-CAT-12`, Audit `SF-CAT-28`),
/// length-prefixed framed canonical digests (Audit `SF-CAT-12`), deep-cloned immutable
/// wrappers (`SF-CAT-01`), segregated verified `CounterfactualOverlay` (Audit `SF-CAT-20`),
/// and `pub(all) enum ValidatedDiagram` (Audit `SF-CAT-25`).

///|
#derive(Eq, Debug)
pub(all) struct FunctorObjMap {
  source_obj_id : String
  target_obj_id : String
}

///|
#derive(Eq, Debug)
pub(all) struct FunctorArrowMap {
  source_arrow_id : String
  target_arrow_id : String
}

///|
#derive(Eq, Debug)
pub(all) struct NatTransComponent {
  object_id : String
  arrow_id : String
  label : String
}

///|
/// Checked naturality square for source arrow `f : A -> B`:
/// compares top-right composite `[F(f), eta_B]` against left-bottom `[eta_A, G(f)]`
/// with explicit three-state `FaceStatus` (`Commutes(verified_ev) | NonCommuting | Unknown`).
#derive(Eq, Debug)
pub(all) struct NatSquareDecl {
  source_arrow_id : String
  target_f_arrow_id : String
  target_g_arrow_id : String
  status : FaceStatus
}

///|
#derive(Eq, Debug)
pub(all) struct NaturalTransformationDecl {
  id : String
  label : String
  components : Array[NatTransComponent]
  checked_source_arrows : Array[String]
  squares : Array[NatSquareDecl]
  evidence : EvidenceRef
}

///|
pub fn NaturalTransformationDecl::deep_clone(
  self : NaturalTransformationDecl,
) -> NaturalTransformationDecl {
  {
    id: self.id,
    label: self.label,
    components: self.components.copy(),
    checked_source_arrows: self.checked_source_arrows.copy(),
    squares: self.squares.copy(),
    evidence: self.evidence,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct FunctorDiagram {
  binding : DiagramBinding
  functor_name : String
  source_category : CategoryKind
  target_category : CategoryKind
  source_objects : Array[CommObject]
  source_arrows : Array[CommArrow]
  target_objects : Array[CommObject]
  target_arrows : Array[CommArrow]
  object_map : Array[FunctorObjMap]
  arrow_map : Array[FunctorArrowMap]
  nat_trans : Array[NaturalTransformationDecl]
  evidence : Array[EvidenceRef]
}

///|
pub fn FunctorDiagram::deep_clone(self : FunctorDiagram) -> FunctorDiagram {
  {
    binding: self.binding,
    functor_name: self.functor_name,
    source_category: self.source_category,
    target_category: self.target_category,
    source_objects: self.source_objects.map(fn(o) { o.deep_clone() }),
    source_arrows: self.source_arrows.map(fn(a) { a.deep_clone() }),
    target_objects: self.target_objects.map(fn(o) { o.deep_clone() }),
    target_arrows: self.target_arrows.map(fn(a) { a.deep_clone() }),
    object_map: self.object_map.copy(),
    arrow_map: self.arrow_map.copy(),
    nat_trans: self.nat_trans.map(fn(nt) { nt.deep_clone() }),
    evidence: self.evidence.copy(),
  }
}

///|
/// Private-constructor validated functor diagram (`SF-CAT-01`: returns deep clones).
pub struct ValidatedFunctorDiagram {
  priv diagram : FunctorDiagram
  priv semantic_digest : @ct.Digest32
}

///|
pub fn ValidatedFunctorDiagram::diagram(
  self : ValidatedFunctorDiagram,
) -> FunctorDiagram {
  self.diagram.deep_clone()
}

///|
pub fn ValidatedFunctorDiagram::semantic_digest(
  self : ValidatedFunctorDiagram,
) -> @ct.Digest32 {
  self.semantic_digest
}

///|
pub fn ValidatedFunctorDiagram::binding(
  self : ValidatedFunctorDiagram,
) -> DiagramBinding {
  self.diagram.binding
}

///|
fn sort_obj_maps(xs : Array[FunctorObjMap]) -> Array[FunctorObjMap] {
  let out = xs.copy()
  let n = out.length()
  for i = 0; i < n; i = i + 1 {
    let mut best = i
    for j = i + 1; j < n; j = j + 1 {
      if out[j].source_obj_id < out[best].source_obj_id {
        best = j
      }
    }
    if best != i {
      let tmp = out[i]
      out[i] = out[best]
      out[best] = tmp
    }
  }
  out
}

///|
fn sort_arrow_maps(xs : Array[FunctorArrowMap]) -> Array[FunctorArrowMap] {
  let out = xs.copy()
  let n = out.length()
  for i = 0; i < n; i = i + 1 {
    let mut best = i
    for j = i + 1; j < n; j = j + 1 {
      if out[j].source_arrow_id < out[best].source_arrow_id {
        best = j
      }
    }
    if best != i {
      let tmp = out[i]
      out[i] = out[best]
      out[best] = tmp
    }
  }
  out
}

///|
fn sort_nat_components(
  xs : Array[NatTransComponent],
) -> Array[NatTransComponent] {
  let out = xs.copy()
  let n = out.length()
  for i = 0; i < n; i = i + 1 {
    let mut best = i
    for j = i + 1; j < n; j = j + 1 {
      if out[j].object_id < out[best].object_id {
        best = j
      }
    }
    if best != i {
      let tmp = out[i]
      out[i] = out[best]
      out[best] = tmp
    }
  }
  out
}

///|
fn sort_nat_squares(xs : Array[NatSquareDecl]) -> Array[NatSquareDecl] {
  let out = xs.copy()
  let n = out.length()
  for i = 0; i < n; i = i + 1 {
    let mut best = i
    for j = i + 1; j < n; j = j + 1 {
      if out[j].source_arrow_id < out[best].source_arrow_id {
        best = j
      }
    }
    if best != i {
      let tmp = out[i]
      out[i] = out[best]
      out[best] = tmp
    }
  }
  out
}

///|
fn sort_nat_trans(
  xs : Array[NaturalTransformationDecl],
) -> Array[NaturalTransformationDecl] {
  let out = xs.map(fn(nt) {
    {
      id: nt.id,
      label: nt.label,
      components: sort_nat_components(nt.components),
      checked_source_arrows: @pv.sort_strings(nt.checked_source_arrows),
      squares: sort_nat_squares(nt.squares),
      evidence: nt.evidence,
    }
  })
  let n = out.length()
  for i = 0; i < n; i = i + 1 {
    let mut best = i
    for j = i + 1; j < n; j = j + 1 {
      if out[j].id < out[best].id {
        best = j
      }
    }
    if best != i {
      let tmp = out[i]
      out[i] = out[best]
      out[best] = tmp
    }
  }
  out
}

///|
fn encode_comm_obj_framed(o : CommObject) -> String {
  let oe = @pv.CanonicalEncoder::new("obj")
  oe.field("id", o.id)
  oe.field("ty", o.ty.canonical_string())
  oe.to_string()
}

///|
fn encode_comm_arrow_framed(a : CommArrow) -> String {
  let ae = @pv.CanonicalEncoder::new("arr")
  ae.field("id", a.id)
  ae.field("s", a.source_id)
  ae.field("t", a.target_id)
  ae.field("k", a.kind.label())
  ae.list_field("ev", a.evidence.map(fn(e) { e.canonical_string() }))
  ae.to_string()
}

///|
/// Framed length-prefixed functor digest (`SF-CAT-21`, `SF-CAT-22`, Audit `SF-CAT-11`/`SF-CAT-12`):
/// binds arrow kinds, arrow evidence, sorted naturality declarations, and framed records.
fn compute_functor_digest(d : FunctorDiagram) -> @ct.Digest32 {
  let enc = @pv.CanonicalEncoder::new("silverfire-functor-diagram-v2")
  enc.field("binding", d.binding.canonical_string())
  enc.field("name", d.functor_name)
  enc.field("src_cat", d.source_category.label())
  enc.field("tgt_cat", d.target_category.label())
  enc.list_field("so", d.source_objects.map(encode_comm_obj_framed))
  enc.list_field("sa", d.source_arrows.map(encode_comm_arrow_framed))
  enc.list_field("to", d.target_objects.map(encode_comm_obj_framed))
  enc.list_field("ta", d.target_arrows.map(encode_comm_arrow_framed))
  enc.list_field(
    "omap",
    d.object_map.map(fn(m) {
      let me = @pv.CanonicalEncoder::new("om")
      me.field("s", m.source_obj_id)
      me.field("t", m.target_obj_id)
      me.to_string()
    }),
  )
  enc.list_field(
    "amap",
    d.arrow_map.map(fn(m) {
      let me = @pv.CanonicalEncoder::new("am")
      me.field("s", m.source_arrow_id)
      me.field("t", m.target_arrow_id)
      me.to_string()
    }),
  )
  enc.list_field(
    "nt",
    d.nat_trans.map(fn(nt) {
      let ne = @pv.CanonicalEncoder::new("nt")
      ne.field("id", nt.id)
      ne.list_field(
        "c",
        nt.components.map(fn(c) {
          let ce = @pv.CanonicalEncoder::new("nc")
          ce.field("o", c.object_id)
          ce.field("a", c.arrow_id)
          ce.to_string()
        }),
      )
      ne.list_field("s", nt.checked_source_arrows)
      ne.list_field(
        "sq",
        nt.squares.map(fn(sq) {
          let se = @pv.CanonicalEncoder::new("nsq")
          se.field("src", sq.source_arrow_id)
          se.field("f", sq.target_f_arrow_id)
          se.field("g", sq.target_g_arrow_id)
          se.field("st", sq.status.canonical_string())
          se.to_string()
        }),
      )
      ne.field("ev", nt.evidence.canonical_string())
      ne.to_string()
    }),
  )
  enc.list_field("ev", d.evidence.map(fn(e) { e.canonical_string() }))
  enc.digest()
}

///|
fn check_category_arrow_algebra(
  cat : CategoryKind,
  a : CommArrow,
  src : CommObject,
  tgt : CommObject,
) -> Result[Unit, CatError] {
  if a.kind == BilinearMap {
    if !cat.permits_bilinear_map() || !src.ty.is_valid_bilinear_domain() {
      return Err(InvalidBilinearDomain(a.id, src.ty))
    }
  }
  if a.kind == SetMap {
    match cat {
      Ring | Field =>
        return Err(ForbiddenSetMapInAlgebraicCategory(a.id, cat.label()))
      _ => ()
    }
  }
  match a.kind {
    Homomorphism | Isomorphism | Monomorphism | Epimorphism =>
      match (src.ty.field_characteristic(), tgt.ty.field_characteristic()) {
        (Some(c1), Some(c2)) =>
          if c1 != c2 {
            return Err(CharacteristicMismatch(a.id, c1, c2))
          }
        _ => ()
      }
    _ => ()
  }
  Ok(())
}

///|
/// Validate functoriality (`F(f : A -> B) : F(A) -> F(B)`), category arrow algebra
/// (Audit `SF-CAT-09`), connected parallel naturality squares (`SF-CAT-13`), unique
/// `nat_trans` & component IDs, and canonical sorted digests (`SF-CAT-21`, `SF-CAT-22`).
pub fn validate_functor_diagram(
  raw_d : FunctorDiagram,
  registry? : TrustedArtifactRegistry = TrustedArtifactRegistry::repo_default(),
) -> Result[ValidatedFunctorDiagram, CatError] {
  let d = raw_d.deep_clone()

  let src_objs : Map[String, CommObject] = Map([])
  for o in d.source_objects {
    if src_objs.contains(o.id) {
      return Err(DuplicateId(o.id))
    }
    src_objs.set(o.id, { ..o, ty: o.ty.canonicalize() })
  }
  let tgt_objs : Map[String, CommObject] = Map([])
  for o in d.target_objects {
    if tgt_objs.contains(o.id) {
      return Err(DuplicateId(o.id))
    }
    tgt_objs.set(o.id, { ..o, ty: o.ty.canonicalize() })
  }

  let src_arrows : Map[String, CommArrow] = Map([])
  for a in d.source_arrows {
    if src_arrows.contains(a.id) {
      return Err(DuplicateId(a.id))
    }
    let s = match src_objs.get(a.source_id) {
      Some(o) => o
      None => return Err(UnknownReference(a.source_id))
    }
    let t = match src_objs.get(a.target_id) {
      Some(o) => o
      None => return Err(UnknownReference(a.target_id))
    }
    match check_category_arrow_algebra(d.source_category, a, s, t) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    src_arrows.set(a.id, a)
  }
  let tgt_arrows : Map[String, CommArrow] = Map([])
  for a in d.target_arrows {
    if tgt_arrows.contains(a.id) {
      return Err(DuplicateId(a.id))
    }
    let s = match tgt_objs.get(a.source_id) {
      Some(o) => o
      None => return Err(UnknownReference(a.source_id))
    }
    let t = match tgt_objs.get(a.target_id) {
      Some(o) => o
      None => return Err(UnknownReference(a.target_id))
    }
    match check_category_arrow_algebra(d.target_category, a, s, t) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    tgt_arrows.set(a.id, a)
  }

  let obj_f : Map[String, String] = Map([])
  for m in d.object_map {
    if !src_objs.contains(m.source_obj_id) {
      return Err(UnknownReference(m.source_obj_id))
    }
    if !tgt_objs.contains(m.target_obj_id) {
      return Err(UnknownReference(m.target_obj_id))
    }
    if obj_f.contains(m.source_obj_id) {
      return Err(DuplicateId(m.source_obj_id))
    }
    obj_f.set(m.source_obj_id, m.target_obj_id)
  }
  for o in d.source_objects {
    if !obj_f.contains(o.id) {
      return Err(
        FunctorEndpointMismatch(
          d.functor_name,
          o.id,
          "source object missing from object_map",
        ),
      )
    }
  }

  let arr_f : Map[String, String] = Map([])
  for m in d.arrow_map {
    let sa = match src_arrows.get(m.source_arrow_id) {
      Some(a) => a
      None => return Err(UnknownReference(m.source_arrow_id))
    }
    let ta = match tgt_arrows.get(m.target_arrow_id) {
      Some(a) => a
      None => return Err(UnknownReference(m.target_arrow_id))
    }
    if arr_f.contains(m.source_arrow_id) {
      return Err(DuplicateId(m.source_arrow_id))
    }
    let expected_src = obj_f.get(sa.source_id).unwrap_or("")
    let expected_tgt = obj_f.get(sa.target_id).unwrap_or("")
    if ta.source_id != expected_src || ta.target_id != expected_tgt {
      return Err(
        FunctorEndpointMismatch(
          d.functor_name,
          sa.id,
          "expected " +
          expected_src +
          "->" +
          expected_tgt +
          ", got " +
          ta.source_id +
          "->" +
          ta.target_id,
        ),
      )
    }
    arr_f.set(m.source_arrow_id, m.target_arrow_id)
  }
  for a in d.source_arrows {
    if !arr_f.contains(a.id) {
      return Err(
        FunctorEndpointMismatch(
          d.functor_name,
          a.id,
          "source arrow missing from arrow_map",
        ),
      )
    }
  }

  // SF-CAT-13 & Audit SF-CAT-10: Unique nat_trans IDs, unique components, connected parallel squares!
  let nt_ids : Map[String, Bool] = Map([])
  for nt in d.nat_trans {
    if nt_ids.contains(nt.id) {
      return Err(DuplicateId(nt.id))
    }
    nt_ids.set(nt.id, true)

    let comp_map : Map[String, CommArrow] = Map([])
    for comp in nt.components {
      if comp_map.contains(comp.object_id) {
        return Err(DuplicateId(nt.id + ":" + comp.object_id))
      }
      let fa = match obj_f.get(comp.object_id) {
        Some(t) => t
        None =>
          return Err(
            NaturalitySquareMismatch(
              nt.id,
              "unknown source object " + comp.object_id,
            ),
          )
      }
      let eta = match tgt_arrows.get(comp.arrow_id) {
        Some(a) => a
        None => return Err(UnknownReference(comp.arrow_id))
      }
      if eta.source_id != fa {
        return Err(
          NaturalitySquareMismatch(
            nt.id,
            "component '" +
            comp.arrow_id +
            "' starts at '" +
            eta.source_id +
            "', expected F(" +
            comp.object_id +
            ")='" +
            fa +
            "'",
          ),
        )
      }
      comp_map.set(comp.object_id, eta)
    }

    let sq_by_src : Map[String, NatSquareDecl] = Map([])
    for sq in nt.squares {
      if sq_by_src.contains(sq.source_arrow_id) {
        return Err(DuplicateId(nt.id + ":sq:" + sq.source_arrow_id))
      }
      let sa = match src_arrows.get(sq.source_arrow_id) {
        Some(a) => a
        None => return Err(UnknownReference(sq.source_arrow_id))
      }
      let mapped_f = arr_f.get(sa.id).unwrap_or("")
      if sq.target_f_arrow_id != mapped_f {
        return Err(
          NaturalitySquareMismatch(
            nt.id,
            "square F-arrow '" +
            sq.target_f_arrow_id +
            "' does not match F(" +
            sa.id +
            ")='" +
            mapped_f +
            "'",
          ),
        )
      }
      let fa_arr = match tgt_arrows.get(sq.target_f_arrow_id) {
        Some(a) => a
        None => return Err(UnknownReference(sq.target_f_arrow_id))
      }
      let ga_arr = match tgt_arrows.get(sq.target_g_arrow_id) {
        Some(a) => a
        None => return Err(UnknownReference(sq.target_g_arrow_id))
      }
      let eta_a = match comp_map.get(sa.source_id) {
        Some(a) => a
        None =>
          return Err(
            NaturalitySquareMismatch(
              nt.id,
              "missing component eta_" + sa.source_id,
            ),
          )
      }
      let eta_b = match comp_map.get(sa.target_id) {
        Some(a) => a
        None =>
          return Err(
            NaturalitySquareMismatch(
              nt.id,
              "missing component eta_" + sa.target_id,
            ),
          )
      }
      // Verify both composites compose head-to-tail AND are parallel:
      // Top-right: fa_arr ; eta_b : F(A) -> F(B) -> G(B)
      // Left-bottom: eta_a ; ga_arr : F(A) -> G(A) -> G(B)
      if fa_arr.target_id != eta_b.source_id {
        return Err(
          NaturalitySquareMismatch(
            nt.id,
            "F(f) target '" +
            fa_arr.target_id +
            "' does not match eta_B source '" +
            eta_b.source_id +
            "'",
          ),
        )
      }
      if eta_a.target_id != ga_arr.source_id {
        return Err(
          NaturalitySquareMismatch(
            nt.id,
            "eta_A target '" +
            eta_a.target_id +
            "' does not connect to G(f) source '" +
            ga_arr.source_id +
            "'",
          ),
        )
      }
      if ga_arr.target_id != eta_b.target_id {
        return Err(
          NaturalitySquareMismatch(
            nt.id,
            "G(f) target '" +
            ga_arr.target_id +
            "' does not match eta_B target '" +
            eta_b.target_id +
            "'",
          ),
        )
      }
      match sq.status {
        Commutes(ev) => {
          let sq_stmt = canonical_naturality_square_statement_digest(
            d.binding.diagram_id,
            d.functor_name,
            d.source_category.canonical_string(),
            d.target_category.canonical_string(),
            nt.id,
            nt.label,
            format_comm_arrow_step(sa, src_objs),
            format_comm_arrow_step(fa_arr, tgt_objs),
            format_comm_arrow_step(ga_arr, tgt_objs),
            format_comm_arrow_step(eta_a, tgt_objs),
            format_comm_arrow_step(eta_b, tgt_objs),
          )
          match
            verify_evidence_receipt_for(
              ev,
              nt.id + ":" + sq.source_arrow_id,
              nt.id,
              d.binding.diagram_id,
              d.binding.revision_digest,
              sq_stmt,
              registry~,
            ) {
            Err(e) => return Err(e)
            Ok(_) => ()
          }
        }
        NonCommuting(_) | Unknown(_) => ()
      }
      sq_by_src.set(sq.source_arrow_id, sq)
    }

    for said in nt.checked_source_arrows {
      if !src_arrows.contains(said) {
        return Err(UnknownReference(said))
      }
      if !sq_by_src.contains(said) {
        return Err(
          NaturalitySquareMismatch(
            nt.id,
            "checked source arrow '" +
            said +
            "' has no connected naturality square in squares",
          ),
        )
      }
    }
  }

  let canonical : FunctorDiagram = {
    binding: d.binding,
    functor_name: d.functor_name,
    source_category: d.source_category,
    target_category: d.target_category,
    source_objects: sort_comm_objects(d.source_objects),
    source_arrows: sort_comm_arrows(d.source_arrows),
    target_objects: sort_comm_objects(d.target_objects),
    target_arrows: sort_comm_arrows(d.target_arrows),
    object_map: sort_obj_maps(d.object_map),
    arrow_map: sort_arrow_maps(d.arrow_map),
    nat_trans: sort_nat_trans(d.nat_trans),
    evidence: sort_evidence_refs(d.evidence),
  }
  let digest = compute_functor_digest(canonical)
  Ok({ diagram: canonical, semantic_digest: digest })
}

///|
/// Meet-semilattice Assurance Status Poset (`SF-CAT-12`):
/// `Unsupported < NonUpgradable < { Tested, ModelChecked, Proved }` where
/// `Tested`, `ModelChecked`, and `Proved` are pairwise INCOMPARABLE verification
/// lanes (`meet(Proved, Tested) = NonUpgradable`) so proof alone cannot establish
/// a test pass and a test pass alone cannot establish proof!
#derive(Eq, Debug)
pub(all) enum AssuranceStatus {
  Unsupported
  NonUpgradable
  Tested
  ModelChecked
  Proved
}

///|
pub fn AssuranceStatus::rank(self : AssuranceStatus) -> Int {
  match self {
    Unsupported => 0
    NonUpgradable => 1
    Tested => 2
    ModelChecked => 2
    Proved => 2
  }
}

///|
pub fn AssuranceStatus::label(self : AssuranceStatus) -> String {
  match self {
    Unsupported => "Unsupported"
    NonUpgradable => "NonUpgradable"
    Tested => "Tested"
    ModelChecked => "ModelChecked"
    Proved => "Proved"
  }
}

///|
/// Partial order `a <= b` in the assurance poset (`SF-CAT-12`).
pub fn AssuranceStatus::leq(a : AssuranceStatus, b : AssuranceStatus) -> Bool {
  if a == b {
    return true
  }
  match (a, b) {
    (Unsupported, _) => true
    (NonUpgradable, Tested | ModelChecked | Proved) => true
    _ => false
  }
}

///|
/// Greatest lower bound (`meet`) in the assurance meet-semilattice (`SF-CAT-12`).
/// For incomparable verification lanes (e.g. `Proved` and `Tested`), `meet` is `NonUpgradable`.
pub fn AssuranceStatus::meet(
  a : AssuranceStatus,
  b : AssuranceStatus,
) -> AssuranceStatus {
  if AssuranceStatus::leq(a, b) {
    a
  } else if AssuranceStatus::leq(b, a) {
    b
  } else {
    NonUpgradable
  }
}

///|
#derive(Eq, Debug)
pub(all) enum AssuranceDisposition {
  PrimaryLane(EvidenceKind)
  NonUpgradableBoundary(String)
  UnsupportedTarget(String)
}

///|
pub fn AssuranceDisposition::status(
  self : AssuranceDisposition,
) -> AssuranceStatus {
  match self {
    UnsupportedTarget(_) => Unsupported
    NonUpgradableBoundary(_) => NonUpgradable
    PrimaryLane(MultiOracle) | PrimaryLane(NativeCt) => Tested
    PrimaryLane(Quint) => ModelChecked
    PrimaryLane(MoonProof) | PrimaryLane(Lean4) => Proved
    PrimaryLane(_) => Unsupported
  }
}

///|
pub fn AssuranceDisposition::canonical_string(
  self : AssuranceDisposition,
) -> String {
  match self {
    PrimaryLane(k) => "PrimaryLane:" + k.label()
    NonUpgradableBoundary(reason) => "NonUpgradableBoundary:" + reason
    UnsupportedTarget(reason) => "UnsupportedTarget:" + reason
  }
}

///|
pub fn AssuranceDisposition::is_barred(self : AssuranceDisposition) -> Bool {
  match self {
    PrimaryLane(_) => false
    NonUpgradableBoundary(_) | UnsupportedTarget(_) => true
  }
}

///|
#derive(Eq, Debug)
pub(all) struct AssuranceRow {
  id : String
  claim_id : String
  target_id : String
  label : String
  disposition : AssuranceDisposition
  evidence : Array[EvidenceRef]
}

///|
pub fn AssuranceRow::deep_clone(self : AssuranceRow) -> AssuranceRow {
  { ..self, evidence: self.evidence.copy() }
}

///|
#derive(Eq, Debug)
pub(all) struct AssuranceEntailment {
  id : String
  from_row_id : String
  to_lane_or_row_id : String
  label : String
  attempts_proof_crossing : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct AssuranceDependency {
  id : String
  premise_row_ids : Array[String]
  conclusion_row_id : String
  label : String
}

///|
pub fn AssuranceDependency::deep_clone(
  self : AssuranceDependency,
) -> AssuranceDependency {
  { ..self, premise_row_ids: self.premise_row_ids.copy() }
}

///|
#derive(Eq, Debug)
pub(all) struct AssuranceDiagram {
  binding : DiagramBinding
  lanes : Array[(EvidenceKind, String)]
  rows : Array[AssuranceRow]
  entailments : Array[AssuranceEntailment]
  dependencies : Array[AssuranceDependency]
}

///|
pub fn AssuranceDiagram::deep_clone(self : AssuranceDiagram) -> AssuranceDiagram {
  {
    binding: self.binding,
    lanes: self.lanes.copy(),
    rows: self.rows.map(fn(r) { r.deep_clone() }),
    entailments: self.entailments.copy(),
    dependencies: self.dependencies.map(fn(dep) { dep.deep_clone() }),
  }
}

///|
/// Private-constructor validated assurance diagram (`SF-CAT-01`: returns deep clones).
pub struct ValidatedAssuranceDiagram {
  priv diagram : AssuranceDiagram
  priv semantic_digest : @ct.Digest32
}

///|
pub fn ValidatedAssuranceDiagram::diagram(
  self : ValidatedAssuranceDiagram,
) -> AssuranceDiagram {
  self.diagram.deep_clone()
}

///|
pub fn ValidatedAssuranceDiagram::semantic_digest(
  self : ValidatedAssuranceDiagram,
) -> @ct.Digest32 {
  self.semantic_digest
}

///|
pub fn ValidatedAssuranceDiagram::binding(
  self : ValidatedAssuranceDiagram,
) -> DiagramBinding {
  self.diagram.binding
}

///|
fn sort_lanes(
  xs : Array[(EvidenceKind, String)],
) -> Array[(EvidenceKind, String)] {
  let out = xs.copy()
  let n = out.length()
  for i = 0; i < n; i = i + 1 {
    let mut best = i
    for j = i + 1; j < n; j = j + 1 {
      let kj = out[j].0.label()
      let kb = out[best].0.label()
      if kj < kb || (kj == kb && out[j].1 < out[best].1) {
        best = j
      }
    }
    if best != i {
      let tmp = out[i]
      out[i] = out[best]
      out[best] = tmp
    }
  }
  out
}

///|
fn sort_assurance_rows(xs : Array[AssuranceRow]) -> Array[AssuranceRow] {
  let out = xs.map(fn(r) { { ..r.deep_clone(), evidence: sort_evidence_refs(r.evidence) } })
  let n = out.length()
  for i = 0; i < n; i = i + 1 {
    let mut best = i
    for j = i + 1; j < n; j = j + 1 {
      if out[j].id < out[best].id {
        best = j
      }
    }
    if best != i {
      let tmp = out[i]
      out[i] = out[best]
      out[best] = tmp
    }
  }
  out
}

///|
fn sort_entailments(
  xs : Array[AssuranceEntailment],
) -> Array[AssuranceEntailment] {
  let out = xs.copy()
  let n = out.length()
  for i = 0; i < n; i = i + 1 {
    let mut best = i
    for j = i + 1; j < n; j = j + 1 {
      if out[j].id < out[best].id {
        best = j
      }
    }
    if best != i {
      let tmp = out[i]
      out[i] = out[best]
      out[best] = tmp
    }
  }
  out
}

///|
fn sort_dependencies(
  xs : Array[AssuranceDependency],
) -> Array[AssuranceDependency] {
  let out = xs.map(fn(dep) {
    { ..dep.deep_clone(), premise_row_ids: @pv.sort_strings(dep.premise_row_ids) }
  })
  let n = out.length()
  for i = 0; i < n; i = i + 1 {
    let mut best = i
    for j = i + 1; j < n; j = j + 1 {
      if out[j].id < out[best].id {
        best = j
      }
    }
    if best != i {
      let tmp = out[i]
      out[i] = out[best]
      out[best] = tmp
    }
  }
  out
}

///|
/// Framed length-prefixed assurance digest (Audit `SF-CAT-12`, `SF-CAT-28`).
fn compute_assurance_digest(d : AssuranceDiagram) -> @ct.Digest32 {
  let enc = @pv.CanonicalEncoder::new("silverfire-assurance-diagram-v2")
  enc.field("binding", d.binding.canonical_string())
  enc.list_field(
    "lanes",
    sort_lanes(d.lanes).map(fn(l) {
      let le = @pv.CanonicalEncoder::new("lane")
      le.field("k", l.0.label())
      le.field("lbl", l.1)
      le.to_string()
    }),
  )
  enc.list_field(
    "rows",
    d.rows.map(fn(r) {
      let re = @pv.CanonicalEncoder::new("row")
      re.field("id", r.id)
      re.field("claim", r.claim_id)
      re.field("target", r.target_id)
      re.field("disp", r.disposition.canonical_string())
      re.field("status", r.disposition.status().label())
      re.list_field("ev", r.evidence.map(fn(e) { e.canonical_string() }))
      re.to_string()
    }),
  )
  enc.list_field(
    "ents",
    d.entailments.map(fn(e) {
      let ee = @pv.CanonicalEncoder::new("ent")
      ee.field("id", e.id)
      ee.field("from", e.from_row_id)
      ee.field("to", e.to_lane_or_row_id)
      ee.to_string()
    }),
  )
  enc.list_field(
    "deps",
    d.dependencies.map(fn(dep) {
      let de = @pv.CanonicalEncoder::new("dep")
      de.field("id", dep.id)
      de.list_field("prems", dep.premise_row_ids)
      de.field("conc", dep.conclusion_row_id)
      de.to_string()
    }),
  )
  enc.digest()
}

///|
/// Validate an `AssuranceDiagram`, enforcing `SF-CAT-01`, `SF-CAT-10`, `SF-CAT-11`,
/// `SF-CAT-12`, and Audit `SF-CAT-28`.
pub fn validate_assurance_diagram(
  raw_d : AssuranceDiagram,
  registry? : TrustedArtifactRegistry = TrustedArtifactRegistry::repo_default(),
) -> Result[ValidatedAssuranceDiagram, CatError] {
  let d = raw_d.deep_clone()

  let lane_kinds : Map[String, Bool] = Map([])
  for l in d.lanes {
    if !l.0.is_verification_lane() {
      return Err(InvalidPrimaryLane(l.1, l.0.label()))
    }
    if lane_kinds.contains(l.0.label()) {
      return Err(DuplicateId("lane:" + l.0.label()))
    }
    lane_kinds.set(l.0.label(), true)
  }

  let row_map : Map[String, AssuranceRow] = Map([])
  for r in d.rows {
    if row_map.contains(r.id) {
      return Err(DuplicateId(r.id))
    }
    match r.disposition {
      PrimaryLane(k) => {
        if !k.is_verification_lane() || !lane_kinds.contains(k.label()) {
          return Err(InvalidPrimaryLane(r.id, k.label()))
        }
        // SF-CAT-10, R2-02, R3-B1: PrimaryLane rows MUST carry a verified receipt bound to
        // (claim_id, target_id, revision, canonical row statement digest, lane)
        if r.evidence.is_empty() {
          return Err(
            UnverifiedEvidence(
              r.id,
              "PrimaryLane(" + k.label() + ") requires a verified receipt",
            ),
          )
        }
        let row_stmt = canonical_assurance_row_statement_digest(
          d.binding.diagram_id,
          r.claim_id,
          r.label,
          r.disposition.status().label(),
          k.label(),
        )
        let mut has_verified = false
        let mut last_err : CatError? = None
        for ev in r.evidence {
          match
            verify_evidence_receipt_for(
              ev,
              r.id,
              r.claim_id,
              r.target_id,
              d.binding.revision_digest,
              row_stmt,
              required_lane=Some(k),
              registry~,
            ) {
            Ok(_) => has_verified = true
            Err(e) => last_err = Some(e)
          }
        }
        if !has_verified {
          match last_err {
            Some(e) => return Err(e)
            None =>
              return Err(
                UnverifiedEvidence(r.id, "no verified receipt matching lane"),
              )
          }
        }
      }
      NonUpgradableBoundary(_) | UnsupportedTarget(_) => ()
    }
    row_map.set(r.id, r)
  }

  // SF-CAT-11: Mechanically resolve entailment destination and derive boundary crossing
  // directly from endpoints (ignoring caller `attempts_proof_crossing` flag!)
  let ent_ids : Map[String, Bool] = Map([])
  for ent in d.entailments {
    if ent_ids.contains(ent.id) {
      return Err(DuplicateId(ent.id))
    }
    ent_ids.set(ent.id, true)
    let from_row = match row_map.get(ent.from_row_id) {
      Some(r) => r
      None => return Err(UnknownReference(ent.from_row_id))
    }
    let dest_is_verification : Bool = if ent.to_lane_or_row_id.has_prefix("lane:") {
      let lane_name = ent.to_lane_or_row_id[5:].to_owned()
      if !lane_kinds.contains(lane_name) {
        return Err(UnknownReference(ent.to_lane_or_row_id))
      }
      true
    } else {
      match row_map.get(ent.to_lane_or_row_id) {
        Some(dest_row) => !dest_row.disposition.is_barred()
        None => return Err(UnknownReference(ent.to_lane_or_row_id))
      }
    }
    if from_row.disposition.is_barred() && dest_is_verification {
      return Err(BoundaryViolation(ent.id, from_row.id))
    }
  }

  // SF-CAT-12: Poset monotonicity with incomparable Tested / ModelChecked / Proved
  let dep_ids : Map[String, Bool] = Map([])
  for dep in d.dependencies {
    if dep_ids.contains(dep.id) {
      return Err(DuplicateId(dep.id))
    }
    dep_ids.set(dep.id, true)
    let conc = match row_map.get(dep.conclusion_row_id) {
      Some(r) => r
      None => return Err(UnknownReference(dep.conclusion_row_id))
    }
    if dep.premise_row_ids.is_empty() {
      return Err(UnknownReference(dep.id + ":empty_premises"))
    }
    let first_prem = match row_map.get(dep.premise_row_ids[0]) {
      Some(r) => r
      None => return Err(UnknownReference(dep.premise_row_ids[0]))
    }
    let mut meet_status = first_prem.disposition.status()
    for i = 1; i < dep.premise_row_ids.length(); i = i + 1 {
      let pid = dep.premise_row_ids[i]
      let prem = match row_map.get(pid) {
        Some(r) => r
        None => return Err(UnknownReference(pid))
      }
      meet_status = AssuranceStatus::meet(meet_status, prem.disposition.status())
    }
    let conc_status = conc.disposition.status()
    if !AssuranceStatus::leq(conc_status, meet_status) {
      return Err(
        StatusMonotonicityViolation(
          dep.id,
          conc_status.label(),
          meet_status.label(),
        ),
      )
    }
  }

  let canonical : AssuranceDiagram = {
    binding: d.binding,
    lanes: sort_lanes(d.lanes),
    rows: sort_assurance_rows(d.rows),
    entailments: sort_entailments(d.entailments),
    dependencies: sort_dependencies(d.dependencies),
  }
  let digest = compute_assurance_digest(canonical)
  Ok({ diagram: canonical, semantic_digest: digest })
}

///|
#derive(Eq, Debug)
pub(all) enum CounterfactualKind {
  IllegalCopy
  IllegalDiscard
  ErasedTag
  UnlicensedCycle
  BrokenCommutativity
  CrossedBoundary
}

///|
pub fn CounterfactualKind::label(self : CounterfactualKind) -> String {
  match self {
    IllegalCopy => "IllegalCopy"
    IllegalDiscard => "IllegalDiscard"
    ErasedTag => "ErasedTag"
    UnlicensedCycle => "UnlicensedCycle"
    BrokenCommutativity => "BrokenCommutativity"
    CrossedBoundary => "CrossedBoundary"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct CounterfactualOverlay {
  id : String
  label : String
  kind : CounterfactualKind
  target_element_id : String
  description : String
  error_witness : CatError
  related_evidence : Array[EvidenceRef]
  base_semantic_digest : @ct.Digest32
}

///|
/// Unified `pub(all)` sum type of all four validated Silverfire diagram families
/// (Audit `SF-CAT-25`; safe because each wrapped `Validated*` struct keeps its `priv` constructor).
pub(all) enum ValidatedDiagram {
  String(ValidatedStringDiagram)
  Commutative(ValidatedCommutativeDiagram)
  Functor(ValidatedFunctorDiagram)
  Assurance(ValidatedAssuranceDiagram)
}

///|
pub fn ValidatedDiagram::semantic_digest(
  self : ValidatedDiagram,
) -> @ct.Digest32 {
  match self {
    String(v) => v.semantic_digest()
    Commutative(v) => v.semantic_digest()
    Functor(v) => v.semantic_digest()
    Assurance(v) => v.semantic_digest()
  }
}

///|
pub fn ValidatedDiagram::binding(self : ValidatedDiagram) -> DiagramBinding {
  match self {
    String(v) => v.binding()
    Commutative(v) => v.binding()
    Functor(v) => v.binding()
    Assurance(v) => v.binding()
  }
}

///|
pub fn ValidatedDiagram::kind_label(self : ValidatedDiagram) -> String {
  match self {
    String(_) => "string_diagram"
    Commutative(_) => "commutative_diagram"
    Functor(_) => "functor_diagram"
    Assurance(_) => "assurance_diagram"
  }
}

///|
/// Verify that a `CounterfactualOverlay` genuinely belongs to `diagram` (Audit `SF-CAT-20`).
pub fn validate_counterfactual_overlay(
  diagram : ValidatedDiagram,
  overlay : CounterfactualOverlay,
) -> Result[Unit, CatError] {
  if !ct_digests_equal(overlay.base_semantic_digest, diagram.semantic_digest()) {
    return Err(
      BindingMismatch(
        "CounterfactualOverlay '" +
        overlay.id +
        "' base_semantic_digest does not match diagram semantic_digest",
      ),
    )
  }
  Ok(())
}
