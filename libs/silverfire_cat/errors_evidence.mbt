///|
/// Core errors, substructural multiplicities, secret/public visibility, box effect
/// classes, doctrine capabilities, algebraic type expressions, cryptographically
/// bound evidence receipts, RFC 8259 / XML 1.0 escaping, and deterministic hashing
/// utilities for `hoskinson/silverfire_cat`.
///
/// Digest guarantee (honest scope): canonical semantic digests and `silverfire.cat.v1`
/// JSON bytes are invariant under node-table, wire-table, and naturality-table
/// permutation and bit-identical across `native`, `wasm`, `wasm-gc`, and `js`, while
/// preserving boundary port order and causal state-rail order (not claiming canonical
/// forms up to alpha-renaming or general SMC isomorphism).

///|
/// Substructural multiplicity on object wires.
#derive(Eq, Debug)
pub(all) enum Multiplicity {
  One
  AtMostOne
  AtLeastOne
  Many
}

///|
pub fn Multiplicity::label(self : Multiplicity) -> String {
  match self {
    One => "One"
    AtMostOne => "AtMostOne"
    AtLeastOne => "AtLeastOne"
    Many => "Many"
  }
}

///|
/// Cryptographic visibility separation (`Secret` values carry a lock glyph and
/// require explicit declassification or checked public-only dependency when
/// producing `Public` outputs).
#derive(Eq, Debug)
pub(all) enum Visibility {
  Secret
  Public
}

///|
pub fn Visibility::label(self : Visibility) -> String {
  match self {
    Secret => "Secret"
    Public => "Public"
  }
}

///|
/// Substructural resource discipline on string-diagram wires.
#derive(Eq, Debug)
pub(all) enum WireDiscipline {
  Linear
  Affine
  Relevant
  Cartesian
  Effect
}

///|
pub fn WireDiscipline::label(self : WireDiscipline) -> String {
  match self {
    Linear => "Linear"
    Affine => "Affine"
    Relevant => "Relevant"
    Cartesian => "Cartesian"
    Effect => "Effect"
  }
}

///|
pub fn WireDiscipline::default_multiplicity(
  self : WireDiscipline,
) -> Multiplicity {
  match self {
    Linear => One
    Affine => AtMostOne
    Relevant => AtLeastOne
    Cartesian => Many
    Effect => One
  }
}

///|
/// Strict compatibility check between `WireDiscipline` and `Multiplicity` (`SF-CAT-03`).
pub fn WireDiscipline::is_compatible_with(
  self : WireDiscipline,
  mult : Multiplicity,
) -> Bool {
  self.default_multiplicity() == mult
}

///|
pub fn WireDiscipline::badge(self : WireDiscipline) -> String {
  match self {
    Linear => "1"
    Affine => "<=1"
    Relevant => ">=1"
    Cartesian => "w"
    Effect => "rail"
  }
}

///|
/// Freyd / Markov / effectful box classification controlling naturality slide rules:
/// - `Pure`: slides through both `Copy` and `Discard`,
/// - `Causal`: randomized / Markov slides through `Discard` only,
/// - `Effectful(rails)`: threads non-empty ordered linear state rails; slides through
///   neither `Copy` nor `Discard`; two effectful boxes interchange iff their rail sets
///   are disjoint.
#derive(Eq, Debug)
pub(all) enum BoxClass {
  Pure
  Causal
  Effectful(Array[String])
}

///|
pub fn BoxClass::deep_clone(self : BoxClass) -> BoxClass {
  match self {
    Pure => Pure
    Causal => Causal
    Effectful(rails) => Effectful(rails.copy())
  }
}

///|
pub fn BoxClass::label(self : BoxClass) -> String {
  match self {
    Pure => "Pure"
    Causal => "Causal"
    Effectful(rails) => "Effectful(" + join_strs(rails, ",") + ")"
  }
}

///|
pub fn BoxClass::canonical_string(self : BoxClass) -> String {
  let enc = @pv.CanonicalEncoder::new("box-class")
  match self {
    Pure => enc.field("k", "Pure")
    Causal => enc.field("k", "Causal")
    Effectful(rails) => {
      enc.field("k", "Effectful")
      enc.list_field("rails", rails)
    }
  }
  enc.to_string()
}

///|
pub fn BoxClass::rails(self : BoxClass) -> Array[String] {
  match self {
    Effectful(rs) => rs.copy()
    Pure | Causal => []
  }
}

///|
pub fn BoxClass::slides_through_copy(self : BoxClass) -> Bool {
  match self {
    Pure => true
    Causal | Effectful(_) => false
  }
}

///|
pub fn BoxClass::slides_through_discard(self : BoxClass) -> Bool {
  match self {
    Pure | Causal => true
    Effectful(_) => false
  }
}

///|
pub fn BoxClass::interchanges_with(self : BoxClass, other : BoxClass) -> Bool {
  let r1 = self.rails()
  let r2 = other.rails()
  for a in r1 {
    if r2.contains(a) {
      return false
    }
  }
  true
}

///|
/// Doctrine capability declaration scoping opt-in `Dagger` and guarded `Feedback`.
/// `feedback_guards` declares the authorized `(guard_predicate, init_state_expr, state_carrier)`
/// triples resolved by `Feedback(FeedbackSpec)` cells (`R2-03`).
#derive(Eq, Debug)
pub(all) struct DiagramDoctrine {
  label : String
  has_dagger : Bool
  has_feedback : Bool
  feedback_guards : Array[(String, String, TypeExpr)]
}

///|
pub fn DiagramDoctrine::deep_clone(self : DiagramDoctrine) -> DiagramDoctrine {
  {
    label: self.label,
    has_dagger: self.has_dagger,
    has_feedback: self.has_feedback,
    feedback_guards: self.feedback_guards.map(fn(g) { (g.0, g.1, g.2.deep_clone()) }),
  }
}

///|
pub fn DiagramDoctrine::substructural_smc(
  label? : String = "SubstructuralFreydSMC",
) -> DiagramDoctrine {
  { label, has_dagger: false, has_feedback: false, feedback_guards: [] }
}

///|
pub fn DiagramDoctrine::with_feedback_guards(
  guards : Array[(String, String, TypeExpr)],
  label? : String = "GuardedFeedbackSMC",
) -> DiagramDoctrine {
  {
    label,
    has_dagger: false,
    has_feedback: true,
    feedback_guards: guards.map(fn(g) { (g.0, g.1, g.2.deep_clone()) }),
  }
}

///|
pub fn DiagramDoctrine::resolves_feedback_guard(
  self : DiagramDoctrine,
  guard_predicate : String,
  init_state_expr : String,
  state_carrier : TypeExpr,
) -> Bool {
  let canon_carrier = state_carrier.canonicalize()
  for g in self.feedback_guards {
    if g.0 == guard_predicate &&
      g.1 == init_state_expr &&
      g.2.canonicalize() == canon_carrier {
      return true
    }
  }
  false
}

///|
pub fn DiagramDoctrine::canonical_string(self : DiagramDoctrine) -> String {
  let enc = @pv.CanonicalEncoder::new("doctrine")
  enc.field("label", self.label)
  enc.bool_field("dagger", self.has_dagger)
  enc.bool_field("feedback", self.has_feedback)
  let gs = self.feedback_guards.map(fn(g) {
    let ge = @pv.CanonicalEncoder::new("fb_guard")
    ge.field("g", g.0)
    ge.field("init", g.1)
    ge.field("ty", g.2.canonical_string())
    ge.to_string()
  })
  enc.list_field("fb_guards", @pv.sort_strings(gs))
  enc.to_string()
}

///|
/// Structured algebraic object / wire type expression.
#derive(Eq, Debug)
pub(all) enum TypeExpr {
  Atom(String)
  FieldPrime(String)
  Tagged(String, Array[(String, String)])
  Product(Array[TypeExpr])
  Tensor(Array[TypeExpr])
  MultiDomain(Array[TypeExpr])
  Quotient(TypeExpr, String)
  Unit
  Dual(TypeExpr)
}

///|
pub fn sort_tag_pairs(
  tags : Array[(String, String)],
) -> Array[(String, String)] {
  let out = tags.copy()
  let n = out.length()
  for i = 0; i < n; i = i + 1 {
    let mut best = i
    for j = i + 1; j < n; j = j + 1 {
      let a = out[j]
      let b = out[best]
      if a.0 < b.0 || (a.0 == b.0 && a.1 < b.1) {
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
pub fn TypeExpr::deep_clone(self : TypeExpr) -> TypeExpr {
  match self {
    Atom(s) => Atom(s)
    FieldPrime(p) => FieldPrime(p)
    Tagged(base, tags) => Tagged(base, tags.copy())
    Product(xs) => Product(xs.map(fn(x) { x.deep_clone() }))
    Tensor(xs) => Tensor(xs.map(fn(x) { x.deep_clone() }))
    MultiDomain(xs) => MultiDomain(xs.map(fn(x) { x.deep_clone() }))
    Quotient(inner, rel) => Quotient(inner.deep_clone(), rel)
    Unit => Unit
    Dual(inner) => Dual(inner.deep_clone())
  }
}

///|
pub fn TypeExpr::canonicalize(self : TypeExpr) -> TypeExpr {
  match self {
    Atom(s) => Atom(s)
    FieldPrime(p) => FieldPrime(p)
    Tagged(base, tags) => Tagged(base, sort_tag_pairs(tags))
    Product(xs) => Product(xs.map(fn(x) { x.canonicalize() }))
    Tensor(xs) => Tensor(xs.map(fn(x) { x.canonicalize() }))
    MultiDomain(xs) => MultiDomain(xs.map(fn(x) { x.canonicalize() }))
    Quotient(inner, rel) => Quotient(inner.canonicalize(), rel)
    Unit => Unit
    Dual(inner) => Dual(inner.canonicalize())
  }
}

///|
pub fn TypeExpr::canonical_string(self : TypeExpr) -> String {
  let c = self.canonicalize()
  let enc = @pv.CanonicalEncoder::new("type-expr")
  match c {
    Atom(s) => {
      enc.field("k", "Atom")
      enc.field("v", s)
    }
    FieldPrime(p) => {
      enc.field("k", "FieldPrime")
      enc.field("p", p)
    }
    Tagged(base, tags) => {
      enc.field("k", "Tagged")
      enc.field("b", base)
      enc.list_field(
        "t",
        tags.map(fn(kv) {
          let te = @pv.CanonicalEncoder::new("kv")
          te.field("k", kv.0)
          te.field("v", kv.1)
          te.to_string()
        }),
      )
    }
    Product(xs) => {
      enc.field("k", "Product")
      enc.list_field("xs", xs.map(fn(x) { x.canonical_string() }))
    }
    Tensor(xs) => {
      enc.field("k", "Tensor")
      enc.list_field("xs", xs.map(fn(x) { x.canonical_string() }))
    }
    MultiDomain(xs) => {
      enc.field("k", "MultiDomain")
      enc.list_field("xs", xs.map(fn(x) { x.canonical_string() }))
    }
    Quotient(inner, rel) => {
      enc.field("k", "Quotient")
      enc.field("i", inner.canonical_string())
      enc.field("r", rel)
    }
    Unit => enc.field("k", "Unit")
    Dual(inner) => {
      enc.field("k", "Dual")
      enc.field("i", inner.canonical_string())
    }
  }
  enc.to_string()
}

///|
pub fn TypeExpr::display_label(self : TypeExpr) -> String {
  match self {
    Atom(s) => s
    FieldPrime(p) => "F_" + p
    Tagged(base, tags) => {
      let sorted = sort_tag_pairs(tags)
      if sorted.is_empty() {
        base
      } else {
        let mut s = base + "["
        for i = 0; i < sorted.length(); i = i + 1 {
          if i > 0 {
            s = s + ","
          }
          s = s + sorted[i].0 + ":" + sorted[i].1
        }
        s + "]"
      }
    }
    Product(xs) => join_strs(xs.map(fn(x) { x.display_label() }), " x ")
    Tensor(xs) => join_strs(xs.map(fn(x) { x.display_label() }), " (x) ")
    MultiDomain(xs) => "(" + join_strs(xs.map(fn(x) { x.display_label() }), ", ") + ")"
    Quotient(inner, rel) => inner.display_label() + "/" + rel
    Unit => "I"
    Dual(inner) => inner.display_label() + "*"
  }
}

///|
pub fn TypeExpr::field_characteristic(self : TypeExpr) -> String? {
  match self {
    FieldPrime(p) => Some(p)
    Tagged(base, tags) =>
      if base == "Field" || base == "F" {
        for kv in tags {
          if kv.0 == "char" || kv.0 == "p" {
            return Some(kv.1)
          }
        }
        None
      } else {
        None
      }
    _ => None
  }
}

///|
/// Strict binary bilinearity domain check (`SF-CAT-08`):
/// pairings are strictly 2-ary multi-arrows `(G1, G2) -> GT` or binary tensor maps
/// `G1 (x)_Z G2 -> GT` (`length == 2`, NOT `>= 2` and NEVER Cartesian `Product` in `Grp`).
pub fn TypeExpr::is_valid_bilinear_domain(self : TypeExpr) -> Bool {
  match self {
    Tensor(xs) => xs.length() == 2
    MultiDomain(xs) => xs.length() == 2
    _ => false
  }
}

///|
/// Typed categorical validation error covering all 22 Round-1 closure classes.
#derive(Eq, Debug)
pub(all) enum CatError {
  DanglingPort(String)
  MultiplyBoundPort(String)
  PortOutOfRange(String, Int)
  WireTypeMismatch(String, TypeExpr, TypeExpr)
  WireDisciplineMismatch(String, WireDiscipline, WireDiscipline)
  InvalidPortMultiplicity(String, WireDiscipline, Multiplicity)
  VisibilityMismatch(String, Visibility, Visibility)
  UnmarkedDeclassification(String)
  ErasedTag(String, String, String, String)
  IllegalCopy(String, WireDiscipline)
  IllegalDiscard(String, WireDiscipline)
  LinearPortViolation(String, Int)
  InvalidEffectRail(String, String)
  UnorderedEffectRail(String, String, String)
  InvalidFeedbackSpec(String, String)
  UnlicensedCycle(Array[String])
  FeedbackOnOneUseWire(String, String)
  DaggerForbiddenOnEffect(String, String)
  DuplicateId(String)
  UnknownReference(String)
  InvalidBilinearDomain(String, TypeExpr)
  ForbiddenSetMapInAlgebraicCategory(String, String)
  CharacteristicMismatch(String, String, String)
  BrokenPathComposition(String, String)
  PathEndpointMismatch(String, String, String)
  ContradictoryWitness(String, String)
  InconclusiveCommutativity(String, String)
  FunctorEndpointMismatch(String, String, String)
  NaturalitySquareMismatch(String, String)
  BoundaryViolation(String, String)
  StatusMonotonicityViolation(String, String, String)
  InvalidPrimaryLane(String, String)
  UnverifiedEvidence(String, String)
  UnsupportedBranchTerm(String)
  BindingMismatch(String)
  ArityMismatch(Int, Int)
  InvalidCustomJson(String)
}

///|
pub fn CatError::code(self : CatError) -> String {
  match self {
    DanglingPort(_) => "DanglingPort"
    MultiplyBoundPort(_) => "MultiplyBoundPort"
    PortOutOfRange(_, _) => "PortOutOfRange"
    WireTypeMismatch(_, _, _) => "WireTypeMismatch"
    WireDisciplineMismatch(_, _, _) => "WireDisciplineMismatch"
    InvalidPortMultiplicity(_, _, _) => "InvalidPortMultiplicity"
    VisibilityMismatch(_, _, _) => "VisibilityMismatch"
    UnmarkedDeclassification(_) => "UnmarkedDeclassification"
    ErasedTag(_, _, _, _) => "ErasedTag"
    IllegalCopy(_, _) => "IllegalCopy"
    IllegalDiscard(_, _) => "IllegalDiscard"
    LinearPortViolation(_, _) => "LinearPortViolation"
    InvalidEffectRail(_, _) => "InvalidEffectRail"
    UnorderedEffectRail(_, _, _) => "UnorderedEffectRail"
    InvalidFeedbackSpec(_, _) => "InvalidFeedbackSpec"
    UnlicensedCycle(_) => "UnlicensedCycle"
    FeedbackOnOneUseWire(_, _) => "FeedbackOnOneUseWire"
    DaggerForbiddenOnEffect(_, _) => "DaggerForbiddenOnEffect"
    DuplicateId(_) => "DuplicateId"
    UnknownReference(_) => "UnknownReference"
    InvalidBilinearDomain(_, _) => "InvalidBilinearDomain"
    ForbiddenSetMapInAlgebraicCategory(_, _) => "ForbiddenSetMapInAlgebraicCategory"
    CharacteristicMismatch(_, _, _) => "CharacteristicMismatch"
    BrokenPathComposition(_, _) => "BrokenPathComposition"
    PathEndpointMismatch(_, _, _) => "PathEndpointMismatch"
    ContradictoryWitness(_, _) => "ContradictoryWitness"
    InconclusiveCommutativity(_, _) => "InconclusiveCommutativity"
    FunctorEndpointMismatch(_, _, _) => "FunctorEndpointMismatch"
    NaturalitySquareMismatch(_, _) => "NaturalitySquareMismatch"
    BoundaryViolation(_, _) => "BoundaryViolation"
    StatusMonotonicityViolation(_, _, _) => "StatusMonotonicityViolation"
    InvalidPrimaryLane(_, _) => "InvalidPrimaryLane"
    UnverifiedEvidence(_, _) => "UnverifiedEvidence"
    UnsupportedBranchTerm(_) => "UnsupportedBranchTerm"
    BindingMismatch(_) => "BindingMismatch"
    ArityMismatch(_, _) => "ArityMismatch"
    InvalidCustomJson(_) => "InvalidCustomJson"
  }
}

///|
pub fn CatError::message(self : CatError) -> String {
  match self {
    DanglingPort(p) => "Dangling unbound port: " + p
    MultiplyBoundPort(p) => "Port bound multiple times: " + p
    PortOutOfRange(owner, idx) =>
      "Port index out of range on " + owner + ": " + idx.to_string()
    WireTypeMismatch(w, expected, actual) =>
      "Wire " +
      w +
      " type mismatch: expected " +
      expected.display_label() +
      ", got " +
      actual.display_label()
    WireDisciplineMismatch(w, expected, actual) =>
      "Wire " +
      w +
      " discipline mismatch: expected " +
      expected.label() +
      ", got " +
      actual.label()
    InvalidPortMultiplicity(owner, disc, mult) =>
      "Incompatible port discipline/multiplicity on '" +
      owner +
      "': " +
      disc.label() +
      " requires " +
      disc.default_multiplicity().label() +
      ", got " +
      mult.label()
    VisibilityMismatch(w, expected, actual) =>
      "Wire " +
      w +
      " visibility mismatch: expected " +
      expected.label() +
      ", got " +
      actual.label()
    UnmarkedDeclassification(cell_id) =>
      "Cell '" +
      cell_id +
      "' exposes Secret input on a Public output without declassifies=true or checked public-only dependency"
    ErasedTag(w, k, exp, act) =>
      "Wire " +
      w +
      " erased/altered tag '" +
      k +
      "': expected '" +
      exp +
      "', got '" +
      act +
      "'"
    IllegalCopy(cell, disc) =>
      "Illegal CopySpider on cell '" +
      cell +
      "' with non-copyable discipline " +
      disc.label()
    IllegalDiscard(cell, disc) =>
      "Illegal DiscardSpider on cell '" +
      cell +
      "' with non-discardable discipline " +
      disc.label()
    LinearPortViolation(p, count) =>
      "Linear port '" +
      p +
      "' must be used exactly once, found " +
      count.to_string()
    InvalidEffectRail(cell, detail) =>
      "Invalid effect rail declaration on '" + cell + "': " + detail
    UnorderedEffectRail(rail, c1, c2) =>
      "Unordered shared effect rail '" +
      rail +
      "' between incomparable cells '" +
      c1 +
      "' and '" +
      c2 +
      "'"
    InvalidFeedbackSpec(cell, detail) =>
      "Invalid Feedback specification on '" + cell + "': " + detail
    UnlicensedCycle(nodes) => "Unlicensed cycle detected: " + join_strs(nodes, " -> ")
    FeedbackOnOneUseWire(cell, port) =>
      "Guarded Feedback cell '" +
      cell +
      "' forbidden on one-use (Linear/One) wire '" +
      port +
      "'"
    DaggerForbiddenOnEffect(cell, reason) =>
      "Dagger cell '" + cell + "' forbidden: " + reason
    DuplicateId(id) => "Duplicate identifier: " + id
    UnknownReference(id) => "Unknown reference: " + id
    InvalidBilinearDomain(arrow, ty) =>
      "BilinearMap '" +
      arrow +
      "' requires binary Tensor or 2-ary MultiDomain in Ab/Mod/Vect, got " +
      ty.display_label()
    ForbiddenSetMapInAlgebraicCategory(arrow, cat) =>
      "Raw SetMap '" + arrow + "' is forbidden inside algebraic category " + cat
    CharacteristicMismatch(arrow, c1, c2) =>
      "Homomorphism '" +
      arrow +
      "' forbidden between prime fields of distinct characteristics: char=" +
      c1 +
      " vs char=" +
      c2
    BrokenPathComposition(eq_id, detail) =>
      "Broken path composition in '" + eq_id + "': " + detail
    PathEndpointMismatch(eq_id, left_ep, right_ep) =>
      "Path endpoint mismatch in '" + eq_id + "': left=" + left_ep + " vs right=" + right_ep
    ContradictoryWitness(comm_id, noncomm_id) =>
      "Contradictory 2-cell witness: commuting closure from '" +
      comm_id +
      "' identifies paths of non-commuting witness '" +
      noncomm_id +
      "'"
    InconclusiveCommutativity(witness_id, detail) =>
      "Inconclusive commutativity check on '" +
      witness_id +
      "': " +
      detail
    FunctorEndpointMismatch(fn_name, arr_id, detail) =>
      "Functor '" + fn_name + "' fails endpoint preservation on " + arr_id + ": " + detail
    NaturalitySquareMismatch(nt_id, detail) =>
      "Naturality square mismatch in '" + nt_id + "': " + detail
    BoundaryViolation(ent_id, row_id) =>
      "Entailment '" +
      ent_id +
      "' illegally crosses barred boundary from '" +
      row_id +
      "'"
    StatusMonotonicityViolation(dep_id, conc, meet) =>
      "Assurance dependency '" +
      dep_id +
      "' violates poset monotonicity: conclusion status " +
      conc +
      " is not <= meet of premises " +
      meet
    InvalidPrimaryLane(row_id, lane) =>
      "Assurance row '" + row_id + "' cannot use non-verification primary lane: " + lane
    UnverifiedEvidence(owner_id, detail) =>
      "Unverified or missing evidence receipt on '" + owner_id + "': " + detail
    UnsupportedBranchTerm(lbl) =>
      "Single-diagram bridge cannot drop branches on ProtocolTerm::Branch('" +
      lbl +
      "'); use string_diagrams_from_checked_branches"
    BindingMismatch(msg) => "Protocol binding mismatch: " + msg
    ArityMismatch(l, r) =>
      "Composition arity mismatch: left outputs=" +
      l.to_string() +
      " vs right inputs=" +
      r.to_string()
    InvalidCustomJson(msg) => "Invalid custom SMC JSON: " + msg
  }
}

///|
/// Assurance / evidence classification kinds.
#derive(Eq, Debug)
pub(all) enum EvidenceKind {
  MoonProof
  Quint
  Lean4
  MultiOracle
  NativeCt
  Assumption
  Capability
  SpecClause
}

///|
pub fn EvidenceKind::label(self : EvidenceKind) -> String {
  match self {
    MoonProof => "MoonProve"
    Quint => "Quint"
    Lean4 => "Lean4"
    MultiOracle => "MultiOracle"
    NativeCt => "NativeCT"
    Assumption => "Assumption"
    Capability => "Capability"
    SpecClause => "SpecClause"
  }
}

///|
pub fn EvidenceKind::is_verification_lane(self : EvidenceKind) -> Bool {
  match self {
    MoonProof | Quint | Lean4 | MultiOracle | NativeCt => true
    Assumption | Capability | SpecClause => false
  }
}

///|
/// Pinned, claim-bound, target-bound, statement-bound, revision-bound evidence receipt
/// (`SF-CAT-10`, `R2-02`, `R3-B1`). Verification lanes (`Proved`, `ModelChecked`,
/// `Tested`) and `Commutes` faces/squares require a verified receipt whose
/// `receipt_binding_digest` commits to `(kind, id, claim_id, target_id, revision_digest,
/// artifact_digest, statement_digest, source_label)` AND matches a verifier-owned
/// `TrustedArtifactRegistry` entry on both `statement_digest` and `trusted_revision_digest`.
#derive(Eq, Debug)
pub(all) struct EvidenceRef {
  kind : EvidenceKind
  id : String
  claim_id : String
  target_id : String
  revision_digest : @ct.Digest32
  artifact_digest : @ct.Digest32
  statement_digest : @ct.Digest32
  source_label : String
  summary : String
  receipt_binding_digest : @ct.Digest32
}

///|
/// Framed canonical identity of a single resolved morphism arrow (endpoints, endpoint types,
/// morphism kind, and label) used inside commutative face and naturality square statements (`R3-B1`).
pub fn canonical_arrow_step_identity(
  arrow_id : String,
  source_id : String,
  source_type : String,
  target_id : String,
  target_type : String,
  kind_label : String,
  arrow_label : String,
) -> String {
  let enc = @pv.CanonicalEncoder::new("sf-cat:arrow-step:v1")
  enc.field("id", arrow_id)
  enc.field("src", source_id)
  enc.field("src_ty", source_type)
  enc.field("tgt", target_id)
  enc.field("tgt_ty", target_type)
  enc.field("kind", kind_label)
  enc.field("label", arrow_label)
  enc.to_string()
}

///|
/// Framed canonical SHA-256 statement digest for a commutative diagram face (`R3-B1`).
/// Length-prefixed domain `"sf-cat:face-claim:v1"` commits to binding ID, category,
/// face ID, face label, and exact arrow sequences on both `left_path` and `right_path`.
pub fn canonical_commutative_face_statement_digest(
  binding_id : String,
  category_name : String,
  face_id : String,
  face_label : String,
  left_path : Array[String],
  right_path : Array[String],
) -> @ct.Digest32 {
  let enc = @pv.CanonicalEncoder::new("sf-cat:face-claim:v1")
  enc.field("binding_id", binding_id)
  enc.field("category", category_name)
  enc.field("face_id", face_id)
  enc.field("face_label", face_label)
  enc.int_field("left_len", left_path.length())
  for i = 0; i < left_path.length(); i = i + 1 {
    enc.field("l" + i.to_string(), left_path[i])
  }
  enc.int_field("right_len", right_path.length())
  for i = 0; i < right_path.length(); i = i + 1 {
    enc.field("r" + i.to_string(), right_path[i])
  }
  enc.digest()
}

///|
/// Framed canonical SHA-256 statement digest for an assurance diagram row (`R3-B1`).
/// Length-prefixed domain `"sf-cat:assurance-claim:v1"` commits to binding ID,
/// claim ID, obligation label, assurance tier tag, and verification lane tag.
pub fn canonical_assurance_row_statement_digest(
  binding_id : String,
  claim_id : String,
  obligation_label : String,
  tier_tag : String,
  lane_tag : String,
) -> @ct.Digest32 {
  let enc = @pv.CanonicalEncoder::new("sf-cat:assurance-claim:v1")
  enc.field("binding_id", binding_id)
  enc.field("claim_id", claim_id)
  enc.field("obligation_label", obligation_label)
  enc.field("tier_tag", tier_tag)
  enc.field("lane_tag", lane_tag)
  enc.digest()
}

///|
/// Framed canonical SHA-256 statement digest for a functor naturality square (`R3-B1`).
/// Length-prefixed domain `"sf-cat:nat-square-claim:v1"` commits to binding ID,
/// functor name, categories, natural transformation ID/label, and all 5 square arrows.
pub fn canonical_naturality_square_statement_digest(
  binding_id : String,
  functor_name : String,
  source_category : String,
  target_category : String,
  nat_trans_id : String,
  nat_trans_label : String,
  source_arrow_step : String,
  target_f_arrow_step : String,
  target_g_arrow_step : String,
  eta_a_step : String,
  eta_b_step : String,
) -> @ct.Digest32 {
  let enc = @pv.CanonicalEncoder::new("sf-cat:nat-square-claim:v1")
  enc.field("binding_id", binding_id)
  enc.field("functor", functor_name)
  enc.field("src_cat", source_category)
  enc.field("tgt_cat", target_category)
  enc.field("nt_id", nat_trans_id)
  enc.field("nt_label", nat_trans_label)
  enc.field("src_arr", source_arrow_step)
  enc.field("f_arr", target_f_arrow_step)
  enc.field("g_arr", target_g_arrow_step)
  enc.field("eta_a", eta_a_step)
  enc.field("eta_b", eta_b_step)
  enc.digest()
}

///|
pub fn compute_evidence_receipt_binding(
  kind : EvidenceKind,
  id : String,
  claim_id : String,
  target_id : String,
  revision_digest : @ct.Digest32,
  artifact_digest : @ct.Digest32,
  statement_digest : @ct.Digest32,
  source_label : String,
) -> @ct.Digest32 {
  let enc = @pv.CanonicalEncoder::new("silverfire-verified-receipt-v2")
  enc.field("kind", kind.label())
  enc.field("id", id)
  enc.field("claim", claim_id)
  enc.field("target", target_id)
  enc.field("rev", revision_digest.to_hex())
  enc.field("art", artifact_digest.to_hex())
  enc.field("stmt", statement_digest.to_hex())
  enc.field("src", source_label)
  enc.digest()
}

///|
pub fn EvidenceRef::canonical_string(self : EvidenceRef) -> String {
  let enc = @pv.CanonicalEncoder::new("evidence-ref-v3")
  enc.field("kind", self.kind.label())
  enc.field("id", self.id)
  enc.field("claim", self.claim_id)
  enc.field("target", self.target_id)
  enc.field("rev", self.revision_digest.to_hex())
  enc.field("digest", self.artifact_digest.to_hex())
  enc.field("stmt", self.statement_digest.to_hex())
  enc.field("src", self.source_label)
  enc.field("bind", self.receipt_binding_digest.to_hex())
  enc.to_string()
}

///|
fn parse_hex_nibble(c : Int) -> Int? {
  if c >= 48 && c <= 57 {
    Some(c - 48)
  } else if c >= 97 && c <= 102 {
    Some(c - 87)
  } else if c >= 65 && c <= 70 {
    Some(c - 55)
  } else {
    None
  }
}

///|
/// Decode a 64-hex-char SHA-256 string into an exact `@ct.Digest32`.
pub fn digest32_from_hex(hex : String) -> @ct.Digest32? {
  if hex.length() != 64 {
    return None
  }
  let arr : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    let hi = match parse_hex_nibble(hex.code_unit_at(i * 2).to_int()) {
      Some(v) => v
      None => return None
    }
    let lo = match parse_hex_nibble(hex.code_unit_at(i * 2 + 1).to_int()) {
      Some(v) => v
      None => return None
    }
    arr[i] = ((hi << 4) | lo).to_byte()
  }
  @ct.Digest32::from_fixed(arr)
}

///|
/// A verifier-owned pinned artifact entry (`R2-02`, `R3-B1`) binding an actual
/// SHA-256 digest of a verified proof/model/oracle/CT artifact to its exact lane,
/// claim, target, source path, canonical statement digest, trusted revision digest,
/// and verification status.
#derive(Eq, Debug)
pub(all) struct PinnedArtifactEntry {
  lane : EvidenceKind
  claim_id : String
  target_id : String
  source_path : String
  artifact_sha256 : @ct.Digest32
  statement_digest : String
  trusted_revision_digest : String
  status_verified : Bool
}

///|
/// Opaque, verifier-owned trusted artifact registry (`R2-02`, `R3-B1`).
/// Callers CANNOT certify `Commutes` or `PrimaryLane` by hashing metadata strings
/// or substituting unrelated statements: every verification receipt MUST match a
/// pinned, `status_verified = true` entry in the verifier's `TrustedArtifactRegistry`
/// on `(lane, claim_id, target_id, source_path, artifact_sha256, statement_digest,
/// trusted_revision_digest)` with NO empty-string wildcards.
pub struct TrustedArtifactRegistry {
  priv entries : Array[PinnedArtifactEntry]
  priv disk_verified : Bool
}

///|
/// Return a shallow copy of the pinned artifact entries in this registry.
pub fn TrustedArtifactRegistry::entries(
  self : TrustedArtifactRegistry,
) -> Array[PinnedArtifactEntry] {
  self.entries.copy()
}

///|
/// Whether every entry in this registry was freshly re-hashed and verified
/// against real artifact files on disk (`B6.5`).
pub fn TrustedArtifactRegistry::is_disk_verified(
  self : TrustedArtifactRegistry,
) -> Bool {
  self.disk_verified
}

///|
/// Single-source-of-truth manifest SHA-256 hex digest for each cited repository
/// artifact checked against disk by `verify_evidence_registry_on_disk_native` (`B6.5`).
pub fn repo_manifest_sha256_hex(source_path : String) -> String {
  match source_path {
    "spec/ecdsa_algebra_proofs.lean" =>
      "466310566b1fd445fdcb1510f707a70fefdb79e713eac55c4fb8f0d5e1bad1a1"
    "models/quint/ecdsa_custody.qnt" =>
      "d692b5e98983a7a1f997278022cba522c18e41754c09378a8cadab48e9e1cdee"
    "openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json" =>
      "6f1c107ac3b101d92b143d3b2f76e671f6cf5b6db45b9c0f5d208df000cfc2e9"
    "examples/oracles/ecdsa/frozen-corpus.json" =>
      "fa95f0a8e25e385b49aef8154c8e28345d0679aaae3f0459769c96e54965b4bd"
    "openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json" =>
      "0d6489dd17c9d8e599622ece93d82df8d6563a782ce4cdec5dae4e319abaaa9e"
    "openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json" =>
      "6d5dc6ce21f252b4b6ed86509d59584f07902ebc85304ca4926d07a91a8f522c"
    "openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks-huginn.json" =>
      "c1b61acf3453c1b3026904ab0eed553cf511f3a31f0ba971966f56465322a442"
    _ => ""
  }
}

///|
fn mk_pinned_entry(
  lane : EvidenceKind,
  claim_id : String,
  target_id : String,
  source_path : String,
  sha256_hex : String,
  statement_digest : String,
  trusted_revision_digest : String,
  status_verified? : Bool = false,
) -> PinnedArtifactEntry {
  let (d, digest_ok) = match digest32_from_hex(sha256_hex) {
    Some(v) => (v, !ct_digests_equal(v, @ct.Digest32::zero()))
    None => (@ct.Digest32::zero(), false)
  }
  let stmt_ok = digest32_from_hex(statement_digest) is Some(_)
  let rev_ok = digest32_from_hex(trusted_revision_digest) is Some(_)
  let verified = status_verified &&
    digest_ok &&
    stmt_ok &&
    rev_ok &&
    claim_id != "" &&
    target_id != "" &&
    source_path != ""
  {
    lane,
    claim_id,
    target_id,
    source_path,
    artifact_sha256: d,
    statement_digest,
    trusted_revision_digest,
    status_verified: verified,
  }
}

///|
/// Build a verifier-owned `TrustedArtifactRegistry` from pinned artifact entries.
pub fn TrustedArtifactRegistry::from_verified_entries(
  entries : Array[PinnedArtifactEntry],
) -> TrustedArtifactRegistry {
  { entries: entries.copy(), disk_verified: false }
}

///|
/// Unverified repository manifest (`B6.5`): every pinned artifact entry starts
/// with `status_verified: false` until its actual bytes are re-hashed and matched
/// via `verify_with_reader` or `verify_evidence_registry_on_disk_native`.
pub fn TrustedArtifactRegistry::repo_manifest_unverified() -> TrustedArtifactRegistry {
  let sha_ecdsa_lean = repo_manifest_sha256_hex("spec/ecdsa_algebra_proofs.lean")
  let sha_ecdsa_quint = repo_manifest_sha256_hex("models/quint/ecdsa_custody.qnt")
  let sha_moonprove_rec = repo_manifest_sha256_hex(
    "openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json",
  )
  let sha_ecdsa_oracle = repo_manifest_sha256_hex(
    "examples/oracles/ecdsa/frozen-corpus.json",
  )
  let sha_ecdsa_ct = repo_manifest_sha256_hex(
    "openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json",
  )
  let rev_rcb = "cbcc317a0d85e522bc8d9c92396be098d37d0b7c35d168ef7b4361cb2232de16"
  let rev_verify = "3d38c6559f759f13daa1b0a996ccefa41ddcad6adf8cedcf509b6921ad32e016"
  let rev_assur = "b6215f23efaf518165e89aa91c6f1a3c41ee731a77bca76cc6ce7036a6ec54cc"
  {
    entries: [
      // Preset 2: ecdsa-projective-rcb (Lean 4 L3 proof in spec/ecdsa_algebra_proofs.lean)
      mk_pinned_entry(
        Lean4,
        "face_rcb_l3",
        "ecdsa-projective-rcb",
        "spec/ecdsa_algebra_proofs.lean",
        sha_ecdsa_lean,
        "a279f622891b492cffbef32f42e094683d755b5757a0e749362602f0c3c00fda",
        rev_rcb,
      ),
      // Preset 3: ecdsa-verify-lows (Lean 4 L1 & L2 proofs in spec/ecdsa_algebra_proofs.lean)
      mk_pinned_entry(
        Lean4,
        "face_l1_verify",
        "ecdsa-verify-lows",
        "spec/ecdsa_algebra_proofs.lean",
        sha_ecdsa_lean,
        "e59607c6ebf09adb041282f441fd5d41c4cf0a4bddf4b676d5422bc7628b4fc3",
        rev_verify,
      ),
      mk_pinned_entry(
        Lean4,
        "face_l2_section",
        "ecdsa-verify-lows",
        "spec/ecdsa_algebra_proofs.lean",
        sha_ecdsa_lean,
        "3c6bede67e8c8d78efca968a211903fa04fb9bb496d69881b81ea250e04ea0dd",
        rev_verify,
      ),
      mk_pinned_entry(
        Lean4,
        "face_l2_normalize",
        "ecdsa-verify-lows",
        "spec/ecdsa_algebra_proofs.lean",
        sha_ecdsa_lean,
        "f466f99dff1184efa7f76ae92feeb87746408991ece4b495db700bceea3a4c37",
        rev_verify,
      ),
      // Preset 4: ecdsa-assurance-lanes (all 5 real verification lane artifacts)
      mk_pinned_entry(
        MoonProof,
        "ECDSA-021",
        "all-4-targets",
        "openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json",
        sha_moonprove_rec,
        "e978ede48afeb49f93833482a2b033c0959b06b8e94552c900538d63f5fcbccc",
        rev_assur,
      ),
      mk_pinned_entry(
        Quint,
        "ECDSA-022",
        "native",
        "models/quint/ecdsa_custody.qnt",
        sha_ecdsa_quint,
        "eff5fc31ab6890c263485b2bf81ca7b9076ba074a8d0686908bbd5318b77dda2",
        rev_assur,
      ),
      mk_pinned_entry(
        Lean4,
        "ECDSA-023",
        "mathlib-spec",
        "spec/ecdsa_algebra_proofs.lean",
        sha_ecdsa_lean,
        "882518728d428843b55d921374bd4817a287c7ae8523bdd48746bef37ffce9a1",
        rev_assur,
      ),
      mk_pinned_entry(
        MultiOracle,
        "ECDSA-024",
        "all-4-targets",
        "examples/oracles/ecdsa/frozen-corpus.json",
        sha_ecdsa_oracle,
        "02a09136b22ba308085562886917985ed448731fc0b0f25b13156433a4271444",
        rev_assur,
      ),
      mk_pinned_entry(
        NativeCt,
        "ECDSA-CT",
        "native-aarch64",
        "openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json",
        sha_ecdsa_ct,
        "c08cec51564dda9a5edc883d1370af6807afe7bf3043876fbbe2331c8c1e8b91",
        rev_assur,
      ),
    ],
    disk_verified: false,
  }
}

///|
/// Re-hash every entry's real bytes via `read_bytes` and promote `status_verified`
/// to `true` ONLY when the live SHA-256 equals the pinned `artifact_sha256` (`B6.5`).
/// Fails closed with `Err(UnverifiedEvidence)` if ANY cited file is missing, empty,
/// unreadable, or mismatched.
pub fn TrustedArtifactRegistry::verify_with_reader(
  self : TrustedArtifactRegistry,
  read_bytes : (String) -> Result[Bytes, String],
) -> Result[TrustedArtifactRegistry, CatError] {
  if self.entries.is_empty() {
    return Err(
      UnverifiedEvidence(
        "registry",
        "cannot verify an empty TrustedArtifactRegistry",
      ),
    )
  }
  let verified : Array[PinnedArtifactEntry] = []
  for e in self.entries {
    if e.source_path == "" || e.claim_id == "" || e.target_id == "" {
      return Err(
        UnverifiedEvidence(
          e.claim_id,
          "pinned entry missing claim_id, target_id, or source_path",
        ),
      )
    }
    if ct_digests_equal(e.artifact_sha256, @ct.Digest32::zero()) {
      return Err(
        UnverifiedEvidence(
          e.claim_id,
          "pinned entry has invalid zero artifact_sha256 for " + e.source_path,
        ),
      )
    }
    let bytes = match read_bytes(e.source_path) {
      Ok(b) => b
      Err(msg) =>
        return Err(
          UnverifiedEvidence(
            e.claim_id,
            "cited artifact missing or unreadable on disk ('" +
            e.source_path +
            "'): " +
            msg,
          ),
        )
    }
    if bytes.length() == 0 {
      return Err(
        UnverifiedEvidence(
          e.claim_id,
          "cited artifact is empty on disk: " + e.source_path,
        ),
      )
    }
    let live_sha = @pv.sha256_bytes(bytes)
    if !ct_digests_equal(live_sha, e.artifact_sha256) {
      return Err(
        UnverifiedEvidence(
          e.claim_id,
          "on-disk SHA-256 mismatch for '" +
          e.source_path +
          "': pinned " +
          e.artifact_sha256.to_hex() +
          " != live " +
          live_sha.to_hex(),
        ),
      )
    }
    verified.push({ ..e, status_verified: true })
  }
  Ok({ entries: verified, disk_verified: true })
}

///|
/// Default trusted artifact registry pinning the ACTUAL on-disk SHA-256 digests
/// of real verified Lean 4, Quint, MoonProve, MultiOracle, and NativeCT artifacts
/// in this repository (`R2-02`, `R3-B1`, `B6.5`).
/// On `native`, every entry is live re-hashed from disk so `status_verified` is
/// NEVER granted unconditionally from compile-time constants alone!
pub fn TrustedArtifactRegistry::repo_default() -> TrustedArtifactRegistry {
  platform_build_repo_default_registry(
    TrustedArtifactRegistry::repo_manifest_unverified(),
  )
}

///|
/// Check whether `(lane, claim_id, target_id, source_path, artifact_digest,
/// statement_digest, revision_digest)` matches an actual `status_verified = true`
/// entry in this registry (`R2-02`, `R3-B1`, `D-2`: empty strings NEVER wildcard!).
pub fn TrustedArtifactRegistry::matches_verified_artifact(
  self : TrustedArtifactRegistry,
  lane : EvidenceKind,
  claim_id : String,
  target_id : String,
  source_path : String,
  artifact_digest : @ct.Digest32,
  statement_digest : @ct.Digest32,
  revision_digest : @ct.Digest32,
) -> Bool {
  if !lane.is_verification_lane() ||
    claim_id == "" ||
    target_id == "" ||
    source_path == "" {
    return false
  }
  for e in self.entries {
    if !e.status_verified ||
      e.claim_id == "" ||
      e.target_id == "" ||
      e.source_path == "" {
      continue
    }
    let entry_stmt = match digest32_from_hex(e.statement_digest) {
      Some(d) => d
      None => continue
    }
    let entry_rev = match digest32_from_hex(e.trusted_revision_digest) {
      Some(d) => d
      None => continue
    }
    if e.lane == lane &&
      e.claim_id == claim_id &&
      e.target_id == target_id &&
      e.source_path == source_path &&
      ct_digests_equal(e.artifact_sha256, artifact_digest) &&
      ct_digests_equal(entry_stmt, statement_digest) &&
      ct_digests_equal(entry_rev, revision_digest) {
      return true
    }
  }
  false
}

///|
/// Package-sealed opaque verified evidence receipt (`R2-02`, `R3-B1`).
/// External callers cannot construct this type via record literals; it can only
/// be minted after verifying actual artifact bytes or pinned SHA-256 digests,
/// canonical statement digest, and trusted revision digest against a verifier-owned
/// `TrustedArtifactRegistry`.
pub struct VerifiedEvidenceReceipt {
  priv inner : EvidenceRef
}

///|
pub fn VerifiedEvidenceReceipt::to_evidence_ref(
  self : VerifiedEvidenceReceipt,
) -> EvidenceRef {
  self.inner
}

///|
/// Mint a package-sealed `VerifiedEvidenceReceipt` by hashing ACTUAL `artifact_bytes`
/// with SHA-256 and verifying `(lane, claim_id, target_id, source_label, actual_sha256,
/// statement_digest, revision_digest)` against `registry` (`R2-02`, `R3-B1`, `D-2`).
pub fn verify_artifact_receipt(
  registry : TrustedArtifactRegistry,
  kind : EvidenceKind,
  id : String,
  claim_id : String,
  target_id : String,
  revision_digest : @ct.Digest32,
  statement_digest : @ct.Digest32,
  artifact_bytes : Bytes,
  source_label : String,
  summary : String,
) -> Result[VerifiedEvidenceReceipt, CatError] {
  if !kind.is_verification_lane() {
    return Err(
      UnverifiedEvidence(
        id,
        "evidence kind '" + kind.label() + "' is not a verification lane",
      ),
    )
  }
  if id == "" || claim_id == "" || target_id == "" || source_label == "" {
    return Err(
      UnverifiedEvidence(
        id,
        "receipt id, claim_id, target_id, and source_label must be non-empty",
      ),
    )
  }
  let actual_sha256 = @pv.sha256_bytes(artifact_bytes)
  if !registry.matches_verified_artifact(
      kind,
      claim_id,
      target_id,
      source_label,
      actual_sha256,
      statement_digest,
      revision_digest,
    ) {
    return Err(
      UnverifiedEvidence(
        id,
        "actual artifact bytes SHA-256 " +
        actual_sha256.to_hex() +
        " / statement " +
        statement_digest.to_hex() +
        " / revision " +
        revision_digest.to_hex() +
        " is not verified in TrustedArtifactRegistry for (" +
        kind.label() +
        ", " +
        claim_id +
        ", " +
        target_id +
        ", " +
        source_label +
        ")",
      ),
    )
  }
  let ev = make_verified_receipt(
    kind,
    id,
    claim_id,
    target_id,
    revision_digest,
    actual_sha256,
    statement_digest,
    source_label,
    summary,
  )
  Ok({ inner: ev })
}

///|
/// Mint a verified receipt from a pinned SHA-256 hex digest validated against
/// `registry` including exact `statement_digest` and `revision_digest` (`R2-02`, `R3-B1`).
pub fn mint_pinned_repo_receipt(
  registry : TrustedArtifactRegistry,
  kind : EvidenceKind,
  id : String,
  claim_id : String,
  target_id : String,
  revision_digest : @ct.Digest32,
  statement_digest : @ct.Digest32,
  artifact_sha256_hex : String,
  source_label : String,
  summary : String,
) -> Result[VerifiedEvidenceReceipt, CatError] {
  if id == "" || claim_id == "" || target_id == "" || source_label == "" {
    return Err(
      UnverifiedEvidence(
        id,
        "receipt id, claim_id, target_id, and source_label must be non-empty",
      ),
    )
  }
  let art_digest = match digest32_from_hex(artifact_sha256_hex) {
    Some(d) => d
    None =>
      return Err(
        UnverifiedEvidence(id, "invalid 64-char SHA-256 hex artifact digest"),
      )
  }
  if !registry.matches_verified_artifact(
      kind,
      claim_id,
      target_id,
      source_label,
      art_digest,
      statement_digest,
      revision_digest,
    ) {
    return Err(
      UnverifiedEvidence(
        id,
        "pinned artifact SHA-256 " +
        artifact_sha256_hex +
        " / statement " +
        statement_digest.to_hex() +
        " / revision " +
        revision_digest.to_hex() +
        " is not verified in TrustedArtifactRegistry for (" +
        kind.label() +
        ", " +
        claim_id +
        ", " +
        target_id +
        ", " +
        source_label +
        ")",
      ),
    )
  }
  let ev = make_verified_receipt(
    kind,
    id,
    claim_id,
    target_id,
    revision_digest,
    art_digest,
    statement_digest,
    source_label,
    summary,
  )
  Ok({ inner: ev })
}

///|
/// Construct a cryptographically bound receipt record for `(claim_id, target_id,
/// revision_digest, artifact_digest, statement_digest)`. NOTE (`R2-02`, `R3-B1`):
/// calling this alone does NOT authorize `Commutes` or `PrimaryLane` — validators
/// ALSO verify `artifact_digest`, `statement_digest`, and `revision_digest`
/// against a verifier-owned `TrustedArtifactRegistry`!
pub fn make_verified_receipt(
  kind : EvidenceKind,
  id : String,
  claim_id : String,
  target_id : String,
  revision_digest : @ct.Digest32,
  artifact_digest : @ct.Digest32,
  statement_digest : @ct.Digest32,
  source_label : String,
  summary : String,
) -> EvidenceRef {
  let binding = compute_evidence_receipt_binding(
    kind,
    id,
    claim_id,
    target_id,
    revision_digest,
    artifact_digest,
    statement_digest,
    source_label,
  )
  {
    kind,
    id,
    claim_id,
    target_id,
    revision_digest,
    artifact_digest,
    statement_digest,
    source_label,
    summary,
    receipt_binding_digest: binding,
  }
}

///|
/// Construct an informational/clause/assumption evidence reference (NOT valid as
/// a standalone proof receipt!).
pub fn make_evidence(
  kind : EvidenceKind,
  id : String,
  source_label : String,
  summary : String,
) -> EvidenceRef {
  let art = @pv.sha256_utf8(kind.label() + ":" + id + ":" + source_label)
  let zero = @pv.sha256_utf8("unpinned")
  {
    kind,
    id,
    claim_id: "",
    target_id: "",
    revision_digest: zero,
    artifact_digest: art,
    statement_digest: zero,
    source_label,
    summary,
    receipt_binding_digest: zero,
  }
}

///|
/// Verify that an `EvidenceRef` is a valid, non-assumption, cryptographically bound
/// verification receipt matching non-empty `expected_claim`, non-empty `expected_target`,
/// `expected_revision`, `expected_statement`, optional `required_lane`, AND an actual
/// `status_verified = true` pinned entry in `registry` (`SF-CAT-10`, `R2-02`, `R3-B1`, `D-2`).
pub fn verify_evidence_receipt_for(
  ev : EvidenceRef,
  owner_id : String,
  expected_claim : String,
  expected_target : String,
  expected_revision : @ct.Digest32,
  expected_statement : @ct.Digest32,
  required_lane? : EvidenceKind? = None,
  registry? : TrustedArtifactRegistry = TrustedArtifactRegistry::repo_default(),
) -> Result[Unit, CatError] {
  if !ev.kind.is_verification_lane() {
    return Err(
      UnverifiedEvidence(
        owner_id,
        "evidence kind '" +
        ev.kind.label() +
        "' is not a verification lane (assumptions/specs cannot discharge proofs)",
      ),
    )
  }
  match required_lane {
    Some(lane) =>
      if ev.kind != lane {
        return Err(
          UnverifiedEvidence(
            owner_id,
            "receipt lane '" +
            ev.kind.label() +
            "' does not match required lane '" +
            lane.label() +
            "'",
          ),
        )
      }
    None => ()
  }
  if ev.id == "" || ev.source_label == "" {
    return Err(UnverifiedEvidence(owner_id, "receipt id and source_label must be non-empty"))
  }
  if expected_claim == "" || ev.claim_id == "" {
    return Err(UnverifiedEvidence(owner_id, "claim_id must be non-empty"))
  }
  if ev.claim_id != expected_claim {
    return Err(
      UnverifiedEvidence(
        owner_id,
        "receipt claim_id '" +
        ev.claim_id +
        "' does not match expected claim '" +
        expected_claim +
        "'",
      ),
    )
  }
  if expected_target == "" || ev.target_id == "" {
    return Err(UnverifiedEvidence(owner_id, "target_id must be non-empty (wildcards disallowed)"))
  }
  if ev.target_id != expected_target {
    return Err(
      UnverifiedEvidence(
        owner_id,
        "receipt target_id '" +
        ev.target_id +
        "' does not match expected target '" +
        expected_target +
        "'",
      ),
    )
  }
  if !ct_digests_equal(ev.revision_digest, expected_revision) {
    return Err(
      UnverifiedEvidence(
        owner_id,
        "receipt revision_digest does not match diagram revision_digest",
      ),
    )
  }
  if !ct_digests_equal(ev.statement_digest, expected_statement) {
    return Err(
      UnverifiedEvidence(
        owner_id,
        "receipt statement_digest " +
        ev.statement_digest.to_hex() +
        " does not match computed claim statement_digest " +
        expected_statement.to_hex(),
      ),
    )
  }
  let expected_bind = compute_evidence_receipt_binding(
    ev.kind,
    ev.id,
    ev.claim_id,
    ev.target_id,
    ev.revision_digest,
    ev.artifact_digest,
    ev.statement_digest,
    ev.source_label,
  )
  if !ct_digests_equal(ev.receipt_binding_digest, expected_bind) {
    return Err(
      UnverifiedEvidence(
        owner_id,
        "receipt_binding_digest failed cryptographic verification",
      ),
    )
  }
  if !registry.matches_verified_artifact(
      ev.kind,
      ev.claim_id,
      ev.target_id,
      ev.source_label,
      ev.artifact_digest,
      expected_statement,
      expected_revision,
    ) {
    return Err(
      UnverifiedEvidence(
        owner_id,
        "artifact_digest " +
        ev.artifact_digest.to_hex() +
        " / statement_digest " +
        expected_statement.to_hex() +
        " / revision_digest " +
        expected_revision.to_hex() +
        " is not attested as verified in TrustedArtifactRegistry for (" +
        ev.kind.label() +
        ", " +
        ev.claim_id +
        ", " +
        ev.target_id +
        ", " +
        ev.source_label +
        ")",
      ),
    )
  }
  Ok(())
}

///|
pub fn sort_evidence_refs(xs : Array[EvidenceRef]) -> Array[EvidenceRef] {
  let out = xs.copy()
  let n = out.length()
  for i = 0; i < n; i = i + 1 {
    let mut best = i
    for j = i + 1; j < n; j = j + 1 {
      if out[j].canonical_string() < out[best].canonical_string() {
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
/// Cryptographic provenance binding for every validated Silverfire diagram (`silverfire.cat.v1`).
#derive(Eq, Debug)
pub(all) struct DiagramBinding {
  schema_version : Int
  diagram_id : String
  title : String
  subtitle : String
  domain : String
  description_digest : @ct.Digest32
  checked_term_digest : @ct.Digest32
  profile_digest : @ct.Digest32
  registry_digest : @ct.Digest32
  revision_digest : @ct.Digest32
}

///|
pub fn DiagramBinding::standalone(
  diagram_id : String,
  title : String,
  subtitle : String,
  domain : String,
) -> DiagramBinding {
  let desc_d = @pv.sha256_utf8("standalone:" + domain + ":" + diagram_id)
  let zero = @pv.sha256_utf8("standalone:none:" + diagram_id)
  {
    schema_version: 1,
    diagram_id,
    title,
    subtitle,
    domain,
    description_digest: desc_d,
    checked_term_digest: zero,
    profile_digest: zero,
    registry_digest: zero,
    revision_digest: @pv.sha256_utf8("rev:" + diagram_id + ":" + desc_d.to_hex()),
  }
}

///|
pub fn DiagramBinding::canonical_string(self : DiagramBinding) -> String {
  let enc = @pv.CanonicalEncoder::new("diagram-binding")
  enc.int_field("v", self.schema_version)
  enc.field("id", self.diagram_id)
  enc.field("domain", self.domain)
  enc.field("desc", self.description_digest.to_hex())
  enc.field("term", self.checked_term_digest.to_hex())
  enc.field("prof", self.profile_digest.to_hex())
  enc.field("reg", self.registry_digest.to_hex())
  enc.field("rev", self.revision_digest.to_hex())
  enc.to_string()
}

///|
pub fn ct_digests_equal(a : @ct.Digest32, b : @ct.Digest32) -> Bool {
  @core.ct_eq_digest32(a, b).to_bool()
}

///|
pub fn join_strs(xs : Array[String], sep : String) -> String {
  let sb = StringBuilder()
  for i = 0; i < xs.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(sep)
    }
    sb.write_string(xs[i])
  }
  sb.to_string()
}

///|
fn hex_nibble_lower(v : Int) -> Char {
  let d = v & 0xF
  if d < 10 {
    Int::unsafe_to_char('0'.to_int() + d)
  } else {
    Int::unsafe_to_char('a'.to_int() + (d - 10))
  }
}

///|
/// RFC 8259 + HTML-safe JSON string escaping (`SF-CAT-19`, Audit `SF-CAT-27`, `R2-07` + `R2-F3`):
/// scans UTF-16 code units, escapes quotes, backslash, `<`/`>`/`&`, ALL C0 controls `< 0x20`,
/// preserves valid UTF-16 surrogate pairs, and replaces unpaired lone surrogates with `\ufffd`
/// so emitted JSON is always well-formed UTF-16 and safe inside `<script>` contexts.
pub fn escape_json_str(s : String) -> String {
  let sb = StringBuilder()
  let n = s.length()
  let mut i = 0
  while i < n {
    let cu = s.code_unit_at(i).to_int()
    if cu >= 0xD800 && cu <= 0xDBFF {
      if i + 1 < n {
        let lo = s.code_unit_at(i + 1).to_int()
        if lo >= 0xDC00 && lo <= 0xDFFF {
          let cp = 0x10000 + ((cu - 0xD800) << 10) + (lo - 0xDC00)
          sb.write_char(cp.unsafe_to_char())
          i = i + 2
          continue
        }
      }
      sb.write_string("\\ufffd")
      i = i + 1
      continue
    }
    if cu >= 0xDC00 && cu <= 0xDFFF {
      sb.write_string("\\ufffd")
      i = i + 1
      continue
    }
    if cu == 0x22 {
      sb.write_string("\\\"")
    } else if cu == 0x5C {
      sb.write_string("\\\\")
    } else if cu == 0x3C {
      sb.write_string("\\u003c")
    } else if cu == 0x3E {
      sb.write_string("\\u003e")
    } else if cu == 0x26 {
      sb.write_string("\\u0026")
    } else if cu == 0x08 {
      sb.write_string("\\b")
    } else if cu == 0x0C {
      sb.write_string("\\f")
    } else if cu == 0x0A {
      sb.write_string("\\n")
    } else if cu == 0x0D {
      sb.write_string("\\r")
    } else if cu == 0x09 {
      sb.write_string("\\t")
    } else if cu < 0x20 {
      sb.write_string("\\u00")
      sb.write_char(hex_nibble_lower((cu >> 4) & 0xF))
      sb.write_char(hex_nibble_lower(cu & 0xF))
    } else if cu == 0x2028 {
      sb.write_string("\\u2028")
    } else if cu == 0x2029 {
      sb.write_string("\\u2029")
    } else if cu == 0xFFFE {
      sb.write_string("\\ufffe")
    } else if cu == 0xFFFF {
      sb.write_string("\\uffff")
    } else {
      sb.write_char(cu.unsafe_to_char())
    }
    i = i + 1
  }
  sb.to_string()
}

///|
/// Strict XML 1.0 `Char` predicate + escaping (`SF-CAT-19`, `R2-07`, `R2-F3`):
/// scans UTF-16 code units directly and enforces the full XML 1.0 `Char` production
/// `#x9 | #xA | #xD | [#x20-#xD7FF] | [#xE000-#xFFFD] | [#x10000-#x10FFFF]`.
/// Replaces C0 controls (except `\t`, `\n`, `\r`), `U+FFFE`, `U+FFFF`, AND any unpaired
/// UTF-16 surrogate (`0xD800..0xDFFF`) with `U+FFFD` so strict XML 1.0 parsers and
/// UTF-16 `isWellFormed()` ALWAYS succeed.
pub fn escape_xml_str(s : String) -> String {
  let sb = StringBuilder()
  let n = s.length()
  let mut i = 0
  while i < n {
    let cu = s.code_unit_at(i).to_int()
    // High surrogate: valid ONLY when paired with a following low surrogate
    if cu >= 0xD800 && cu <= 0xDBFF {
      if i + 1 < n {
        let lo = s.code_unit_at(i + 1).to_int()
        if lo >= 0xDC00 && lo <= 0xDFFF {
          let cp = 0x10000 + ((cu - 0xD800) << 10) + (lo - 0xDC00)
          sb.write_char(cp.unsafe_to_char())
          i = i + 2
          continue
        }
      }
      sb.write_char('\u{FFFD}')
      i = i + 1
      continue
    }
    // Unpaired low surrogate
    if cu >= 0xDC00 && cu <= 0xDFFF {
      sb.write_char('\u{FFFD}')
      i = i + 1
      continue
    }
    if cu == 0x26 {
      sb.write_string("&amp;")
    } else if cu == 0x3C {
      sb.write_string("&lt;")
    } else if cu == 0x3E {
      sb.write_string("&gt;")
    } else if cu == 0x22 {
      sb.write_string("&quot;")
    } else if cu == 0x27 {
      sb.write_string("&#39;")
    } else if cu == 0x09 ||
      cu == 0x0A ||
      cu == 0x0D ||
      (cu >= 0x20 && cu <= 0xD7FF) ||
      (cu >= 0xE000 && cu <= 0xFFFD) {
      sb.write_char(cu.unsafe_to_char())
    } else {
      // Forbidden C0 controls, U+FFFE, U+FFFF
      sb.write_char('\u{FFFD}')
    }
    i = i + 1
  }
  sb.to_string()
}

///|
pub fn utf8_bytes_of(s : String) -> Bytes {
  @utf8.encode(s)
}

///|
/// Compare two `TypeExpr` values with exact tag preservation; returns `ErasedTag`
/// specifically when a tagged wire loses or changes a tag key/value.
pub fn check_type_expr_compat(
  wire_id : String,
  expected : TypeExpr,
  actual : TypeExpr,
) -> Result[Unit, CatError] {
  let e = expected.canonicalize()
  let a = actual.canonicalize()
  if e == a {
    return Ok(())
  }
  match (e, a) {
    (Tagged(eb, etags), Tagged(ab, atags)) =>
      if eb == ab {
        let amap : Map[String, String] = Map([])
        for kv in atags {
          amap.set(kv.0, kv.1)
        }
        for kv in etags {
          match amap.get(kv.0) {
            None => return Err(ErasedTag(wire_id, kv.0, kv.1, "<erased>"))
            Some(av) =>
              if av != kv.1 {
                return Err(ErasedTag(wire_id, kv.0, kv.1, av))
              }
          }
        }
        let emap : Map[String, String] = Map([])
        for kv in etags {
          emap.set(kv.0, kv.1)
        }
        for kv in atags {
          match emap.get(kv.0) {
            None => return Err(ErasedTag(wire_id, kv.0, "<absent>", kv.1))
            Some(_) => ()
          }
        }
        Err(WireTypeMismatch(wire_id, expected, actual))
      } else {
        Err(WireTypeMismatch(wire_id, expected, actual))
      }
    (Tagged(eb, etags), Atom(ab)) =>
      if eb == ab && !etags.is_empty() {
        Err(ErasedTag(wire_id, etags[0].0, etags[0].1, "<erased>"))
      } else {
        Err(WireTypeMismatch(wire_id, expected, actual))
      }
    (Atom(eb), Tagged(ab, atags)) =>
      if eb == ab && !atags.is_empty() {
        Err(ErasedTag(wire_id, atags[0].0, "<erased>", atags[0].1))
      } else {
        Err(WireTypeMismatch(wire_id, expected, actual))
      }
    _ => Err(WireTypeMismatch(wire_id, expected, actual))
  }
}
