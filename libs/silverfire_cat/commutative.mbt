///|
/// Commutative diagrams with honest `CategoryKind`, strict binary `BilinearMap`
/// validation (`SF-CAT-08`), `SetMap` prohibition inside `Ring`/`Field` (`SF-CAT-09`),
/// prime-field characteristic homomorphism checks, congruence-closure witness
/// consistency (`SF-CAT-06`) over length-prefixed path keys (`SF-CAT-07`),
/// verified proof receipts on `Commutes` faces (`SF-CAT-10`), and deep-cloned
/// immutable snapshots (`SF-CAT-01`).

///|
#derive(Eq, Debug)
pub(all) enum CategoryKind {
  Set
  Grp
  Ab
  Ring
  Field
  Mod(String)
  Vect(String)
  Rel
  StateTransition(String)
  DiscreteIndex
  Custom(String)
}

///|
pub fn CategoryKind::label(self : CategoryKind) -> String {
  match self {
    Set => "Set"
    Grp => "Grp"
    Ab => "Ab"
    Ring => "Ring"
    Field => "Field"
    Mod(r) => "Mod(" + r + ")"
    Vect(k) => "Vect(" + k + ")"
    Rel => "Rel"
    StateTransition(sem) => "StateTransition(" + sem + ")"
    DiscreteIndex => "DiscreteIndex"
    Custom(s) => "Custom(" + s + ")"
  }
}

///|
/// Strictly injective framed canonical string for `CategoryKind`.
pub fn CategoryKind::canonical_string(self : CategoryKind) -> String {
  let enc = @pv.CanonicalEncoder::new("sf-cat:category:v1")
  match self {
    Set => enc.field("k", "Set")
    Grp => enc.field("k", "Grp")
    Ab => enc.field("k", "Ab")
    Ring => enc.field("k", "Ring")
    Field => enc.field("k", "Field")
    Mod(r) => {
      enc.field("k", "Mod")
      enc.field("p", r)
    }
    Vect(k) => {
      enc.field("k", "Vect")
      enc.field("p", k)
    }
    Rel => enc.field("k", "Rel")
    StateTransition(sem) => {
      enc.field("k", "StateTransition")
      enc.field("p", sem)
    }
    DiscreteIndex => enc.field("k", "DiscreteIndex")
    Custom(s) => {
      enc.field("k", "Custom")
      enc.field("p", s)
    }
  }
  enc.to_string()
}

///|
pub fn CategoryKind::permits_bilinear_map(self : CategoryKind) -> Bool {
  match self {
    Ab | Mod(_) | Vect(_) => true
    _ => false
  }
}

///|
#derive(Eq, Debug)
pub(all) enum ArrowKind {
  Morphism
  Homomorphism
  Monomorphism
  Epimorphism
  Isomorphism
  BilinearMap
  SetMap
  Section
  Retraction
  NaturalTransformation
  PartialMap
  EffectMap
}

///|
pub fn ArrowKind::label(self : ArrowKind) -> String {
  match self {
    Morphism => "Morphism"
    Homomorphism => "Homomorphism"
    Monomorphism => "Monomorphism"
    Epimorphism => "Epimorphism"
    Isomorphism => "Isomorphism"
    BilinearMap => "BilinearMap"
    SetMap => "SetMap"
    Section => "Section"
    Retraction => "Retraction"
    NaturalTransformation => "NaturalTransformation"
    PartialMap => "PartialMap"
    EffectMap => "EffectMap"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct CommObject {
  id : String
  label : String
  ty : TypeExpr
  grid_col : Int
  grid_row : Int
}

///|
pub fn CommObject::deep_clone(self : CommObject) -> CommObject {
  { ..self, ty: self.ty.deep_clone() }
}

///|
#derive(Eq, Debug)
pub(all) struct CommArrow {
  id : String
  source_id : String
  target_id : String
  label : String
  kind : ArrowKind
  evidence : Array[EvidenceRef]
}

///|
pub fn CommArrow::deep_clone(self : CommArrow) -> CommArrow {
  { ..self, evidence: self.evidence.copy() }
}

///|
#derive(Eq, Debug)
pub(all) struct NonCommutingWitness {
  counterexample_summary : String
  evidence : EvidenceRef
}

///|
#derive(Eq, Debug)
pub(all) enum FaceStatus {
  Commutes(EvidenceRef)
  NonCommuting(NonCommutingWitness)
  Unknown(String)
}

///|
pub fn FaceStatus::kind_label(self : FaceStatus) -> String {
  match self {
    Commutes(_) => "Commutes"
    NonCommuting(_) => "NonCommuting"
    Unknown(_) => "Unknown"
  }
}

///|
pub fn FaceStatus::canonical_string(self : FaceStatus) -> String {
  let enc = @pv.CanonicalEncoder::new("face-status")
  match self {
    Commutes(ev) => {
      enc.field("k", "Commutes")
      enc.field("ev", ev.canonical_string())
    }
    NonCommuting(w) => {
      enc.field("k", "NonCommuting")
      enc.field("cx", w.counterexample_summary)
      enc.field("ev", w.evidence.canonical_string())
    }
    Unknown(note) => {
      enc.field("k", "Unknown")
      enc.field("note", note)
    }
  }
  enc.to_string()
}

///|
#derive(Eq, Debug)
pub(all) struct CommFace {
  id : String
  label : String
  left_path : Array[String]
  right_path : Array[String]
  status : FaceStatus
}

///|
pub fn CommFace::deep_clone(self : CommFace) -> CommFace {
  {
    id: self.id,
    label: self.label,
    left_path: self.left_path.copy(),
    right_path: self.right_path.copy(),
    status: self.status,
  }
}

///|
#derive(Eq, Debug)
pub(all) enum UniversalKind {
  Pullback
  Pushout
  Equalizer
  Coequalizer
  Product
  Coproduct
  QuotientSection(String)
  Subobject(String)
}

///|
pub fn UniversalKind::label(self : UniversalKind) -> String {
  match self {
    Pullback => "Pullback"
    Pushout => "Pushout"
    Equalizer => "Equalizer"
    Coequalizer => "Coequalizer"
    Product => "Product"
    Coproduct => "Coproduct"
    QuotientSection(desc) => "QuotientSection(" + desc + ")"
    Subobject(desc) => "Subobject(" + desc + ")"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct UniversalClaim {
  id : String
  kind : UniversalKind
  apex_object_id : String
  involved_arrow_ids : Array[String]
  label : String
  evidence : EvidenceRef
}

///|
pub fn UniversalClaim::deep_clone(self : UniversalClaim) -> UniversalClaim {
  { ..self, involved_arrow_ids: self.involved_arrow_ids.copy() }
}

///|
#derive(Eq, Debug)
pub(all) struct CommutativeDiagram {
  binding : DiagramBinding
  category : CategoryKind
  objects : Array[CommObject]
  arrows : Array[CommArrow]
  faces : Array[CommFace]
  universals : Array[UniversalClaim]
}

///|
pub fn CommutativeDiagram::deep_clone(
  self : CommutativeDiagram,
) -> CommutativeDiagram {
  {
    binding: self.binding,
    category: self.category,
    objects: self.objects.map(fn(o) { o.deep_clone() }),
    arrows: self.arrows.map(fn(a) { a.deep_clone() }),
    faces: self.faces.map(fn(f) { f.deep_clone() }),
    universals: self.universals.map(fn(u) { u.deep_clone() }),
  }
}

///|
/// Private-constructor validated commutative diagram (`SF-CAT-01`: returns deep clones).
pub struct ValidatedCommutativeDiagram {
  priv diagram : CommutativeDiagram
  priv semantic_digest : @ct.Digest32
}

///|
pub fn ValidatedCommutativeDiagram::diagram(
  self : ValidatedCommutativeDiagram,
) -> CommutativeDiagram {
  self.diagram.deep_clone()
}

///|
pub fn ValidatedCommutativeDiagram::semantic_digest(
  self : ValidatedCommutativeDiagram,
) -> @ct.Digest32 {
  self.semantic_digest
}

///|
pub fn ValidatedCommutativeDiagram::binding(
  self : ValidatedCommutativeDiagram,
) -> DiagramBinding {
  self.diagram.binding
}

///|
/// Injective length-prefixed path framing (`SF-CAT-07`):
/// single arrow `["a;b"]` encodes as `[1|3:a;b]`, never colliding with `["a", "b"]` `[2|1:a,1:b]`.
pub fn framed_path_key(path : Array[String]) -> String {
  let sb = StringBuilder()
  sb.write_char('[')
  sb.write_string(path.length().to_string())
  sb.write_char('|')
  for i = 0; i < path.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(path[i].length().to_string())
    sb.write_char(':')
    sb.write_string(path[i])
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn validate_arrow_path(
  owner_id : String,
  path : Array[String],
  arrow_map : Map[String, CommArrow],
) -> Result[(String, String), CatError] {
  if path.is_empty() {
    return Err(BrokenPathComposition(owner_id, "path must be non-empty"))
  }
  let first = match arrow_map.get(path[0]) {
    Some(a) => a
    None => return Err(UnknownReference(path[0]))
  }
  let start_obj = first.source_id
  let mut cur_target = first.target_id
  for i = 1; i < path.length(); i = i + 1 {
    let next = match arrow_map.get(path[i]) {
      Some(a) => a
      None => return Err(UnknownReference(path[i]))
    }
    if next.source_id != cur_target {
      return Err(
        BrokenPathComposition(
          owner_id,
          "arrow '" +
          path[i - 1] +
          "' ends at '" +
          cur_target +
          "' but '" +
          path[i] +
          "' starts at '" +
          next.source_id +
          "'",
        ),
      )
    }
    cur_target = next.target_id
  }
  Ok((start_obj, cur_target))
}

///|
fn concat_paths(a : Array[String], b : Array[String]) -> Array[String] {
  let out = a.copy()
  for x in b {
    out.push(x)
  }
  out
}

///|
fn slice_path(p : Array[String], start : Int, end_excl : Int) -> Array[String] {
  let out : Array[String] = []
  for i = start; i < end_excl; i = i + 1 {
    out.push(p[i])
  }
  out
}

///|
/// Detect whether the arrow graph contains any directed cycle, and for acyclic
/// graphs compute the exact longest composable path length (`R2-01` + `R2-F1`).
fn analyze_arrow_graph_cycles_and_max_len(
  objects : Array[CommObject],
  arrow_map : Map[String, CommArrow],
) -> (Bool, Int) {
  let out_arrows : Map[String, Array[CommArrow]] = Map([])
  for o in objects {
    out_arrows.set(o.id, [])
  }
  arrow_map.each(fn(_, a) {
    match out_arrows.get(a.source_id) {
      Some(xs) => xs.push(a)
      None => ()
    }
  })

  let color : Map[String, Int] = Map([])
  let memo_len : Map[String, Int] = Map([])
  let mut has_cycle = false

  fn dfs(u : String) -> Int {
    if has_cycle {
      return 0
    }
    let c = color.get(u).unwrap_or(0)
    if c == 1 {
      has_cycle = true
      return 0
    }
    if c == 2 {
      return memo_len.get(u).unwrap_or(0)
    }
    color.set(u, 1)
    let mut best = 0
    for a in out_arrows.get(u).unwrap_or([]) {
      let sub = 1 + dfs(a.target_id)
      if sub > best {
        best = sub
      }
    }
    color.set(u, 2)
    memo_len.set(u, best)
    best
  }

  let mut global_max = 1
  for o in objects {
    let d = dfs(o.id)
    if d > global_max {
      global_max = d
    }
  }
  (has_cycle, global_max)
}

///|
/// Congruence closure check (`SF-CAT-06`, `R2-01`, `R2-F1`) over framed path keys (`SF-CAT-07`):
/// - For acyclic arrow graphs: computes exact congruence closure over the full finite
///   composable path set (bounded by the DAG's longest simple path, NOT the longest
///   declared face path!).
/// - For cyclic arrow graphs with `NonCommuting` witnesses, or whenever any path/iteration
///   budget truncates before a fixed point: returns `ContradictoryWitness` if derived,
///   and otherwise **FAILS CLOSED** with `InconclusiveCommutativity` (never certifies `Ok`
///   after truncating!).
fn check_face_congruence_consistency(
  faces : Array[CommFace],
  objects : Array[CommObject],
  arrow_map : Map[String, CommArrow],
) -> Result[Unit, CatError] {
  let comm_faces : Array[CommFace] = []
  let noncomm_faces : Array[CommFace] = []
  let mut longest_declared = 1

  for f in faces {
    if f.left_path.length() > longest_declared {
      longest_declared = f.left_path.length()
    }
    if f.right_path.length() > longest_declared {
      longest_declared = f.right_path.length()
    }
    match f.status {
      Commutes(_) => comm_faces.push(f)
      NonCommuting(_) => noncomm_faces.push(f)
      Unknown(_) => ()
    }
  }
  if noncomm_faces.is_empty() {
    return Ok(())
  }

  let (has_cycle, dag_max_len) = analyze_arrow_graph_cycles_and_max_len(
    objects,
    arrow_map,
  )
  let max_len = if !has_cycle {
    if dag_max_len > longest_declared { dag_max_len } else { longest_declared }
  } else {
    let bump = longest_declared + 3
    if bump > 6 { bump } else { 6 }
  }
  let max_paths = 2048
  let max_iters = if !has_cycle { 64 } else { 32 }

  // Union-Find over framed path keys
  let parent : Map[String, String] = Map([])
  let key_to_path : Map[String, Array[String]] = Map([])
  let all_keys : Array[String] = []
  let mut truncated = false

  fn ensure_path(p : Array[String]) -> String? {
    let k = framed_path_key(p)
    if parent.contains(k) {
      return Some(k)
    }
    if all_keys.length() >= max_paths {
      truncated = true
      return None
    }
    parent.set(k, k)
    key_to_path.set(k, p.copy())
    all_keys.push(k)
    Some(k)
  }

  fn uf_find(k : String) -> String {
    let mut cur = k
    while true {
      let p = parent.get(cur).unwrap_or(cur)
      if p == cur {
        break
      }
      cur = p
    }
    cur
  }

  fn uf_union(a : String, b : String) -> Bool {
    let ra = uf_find(a)
    let rb = uf_find(b)
    if ra == rb {
      false
    } else {
      if ra < rb {
        parent.set(rb, ra)
      } else {
        parent.set(ra, rb)
      }
      true
    }
  }

  // Seed universe with all face paths and all their contiguous subpaths
  for f in faces {
    for p in [f.left_path, f.right_path] {
      let n = p.length()
      for i = 0; i < n; i = i + 1 {
        for j = i + 1; j <= n; j = j + 1 {
          let _ = ensure_path(slice_path(p, i, j))
        }
      }
    }
  }

  let first_comm_id = if comm_faces.is_empty() { "" } else { comm_faces[0].id }

  // 1. Reflexive check on every NonCommuting witness
  for nc in noncomm_faces {
    let lk = framed_path_key(nc.left_path)
    let rk = framed_path_key(nc.right_path)
    if lk == rk {
      return Err(ContradictoryWitness(nc.id, nc.id))
    }
  }

  if comm_faces.is_empty() {
    return Ok(())
  }

  // 2. Apply direct commuting face equalities
  for cf in comm_faces {
    match (ensure_path(cf.left_path), ensure_path(cf.right_path)) {
      (Some(lk), Some(rk)) => {
        let _ = uf_union(lk, rk)
      }
      _ => ()
    }
  }

  // 3. Congruence fixpoint under left/right whiskering & subpath substitution
  let arrows_list : Array[CommArrow] = []
  arrow_map.each(fn(_, a) { arrows_list.push(a) })

  let mut changed = true
  let mut iter = 0
  while changed && iter < max_iters {
    changed = false
    iter = iter + 1

    // Check early if any NonCommuting witness is already contradicted
    for nc in noncomm_faces {
      let lk = framed_path_key(nc.left_path)
      let rk = framed_path_key(nc.right_path)
      if parent.contains(lk) && parent.contains(rk) && uf_find(lk) == uf_find(rk) {
        return Err(ContradictoryWitness(first_comm_id, nc.id))
      }
    }

    // (a) Whiskering: if P == Q, pre/post-compose with compatible single arrows
    let snapshot = all_keys.copy()
    let m = snapshot.length()
    for i = 0; i < m; i = i + 1 {
      let k1 = snapshot[i]
      let r1 = uf_find(k1)
      let p1 = key_to_path.get(k1).unwrap_or([])
      for j = i + 1; j < m; j = j + 1 {
        let k2 = snapshot[j]
        if uf_find(k2) != r1 {
          continue
        }
        let p2 = key_to_path.get(k2).unwrap_or([])
        if p1.is_empty() || p2.is_empty() {
          continue
        }
        let s1 = arrow_map.get(p1[0]).unwrap().source_id
        let t1 = arrow_map.get(p1[p1.length() - 1]).unwrap().target_id
        let s2 = arrow_map.get(p2[0]).unwrap().source_id
        let t2 = arrow_map.get(p2[p2.length() - 1]).unwrap().target_id
        if s1 != s2 || t1 != t2 {
          continue
        }
        for arr in arrows_list {
          if arr.target_id == s1 {
            if p1.length() < max_len && p2.length() < max_len {
              match
                (
                  ensure_path(concat_paths([arr.id], p1)),
                  ensure_path(concat_paths([arr.id], p2)),
                ) {
                (Some(c1), Some(c2)) =>
                  if uf_union(c1, c2) {
                    changed = true
                  }
                _ => ()
              }
            } else {
              truncated = true
            }
          }
          if arr.source_id == t1 {
            if p1.length() < max_len && p2.length() < max_len {
              match
                (
                  ensure_path(concat_paths(p1, [arr.id])),
                  ensure_path(concat_paths(p2, [arr.id])),
                ) {
                (Some(c1), Some(c2)) =>
                  if uf_union(c1, c2) {
                    changed = true
                  }
                _ => ()
              }
            } else {
              truncated = true
            }
          }
        }
      }
    }

    // (b) Subpath substitution inside all paths in universe: X ++ P ++ Y == X ++ Q ++ Y
    let snap2 = all_keys.copy()
    for k in snap2 {
      let p = key_to_path.get(k).unwrap_or([])
      let plen = p.length()
      for a = 0; a < plen; a = a + 1 {
        for b = a + 1; b <= plen; b = b + 1 {
          let sub = slice_path(p, a, b)
          let sk = framed_path_key(sub)
          if !parent.contains(sk) {
            continue
          }
          let sroot = uf_find(sk)
          for cand_k in snap2 {
            if cand_k != sk && uf_find(cand_k) == sroot {
              let repl = key_to_path.get(cand_k).unwrap_or([])
              let new_len = a + repl.length() + (plen - b)
              if new_len <= max_len {
                let prefix = slice_path(p, 0, a)
                let suffix = slice_path(p, b, plen)
                let rebuilt = concat_paths(concat_paths(prefix, repl), suffix)
                match ensure_path(rebuilt) {
                  Some(rk) =>
                    if uf_union(k, rk) {
                      changed = true
                    }
                  None => ()
                }
              } else {
                truncated = true
              }
            }
          }
        }
      }
    }
  }

  // 4. Final check on every NonCommuting witness
  for nc in noncomm_faces {
    let lk = framed_path_key(nc.left_path)
    let rk = framed_path_key(nc.right_path)
    if parent.contains(lk) && parent.contains(rk) && uf_find(lk) == uf_find(rk) {
      return Err(ContradictoryWitness(first_comm_id, nc.id))
    }
  }

  // 5. Fail closed (`R2-01` + `R2-F1`): NEVER certify consistency if closure truncated or
  // hit its iteration budget without proving all non-commuting witnesses consistent!
  if truncated || changed {
    return Err(
      InconclusiveCommutativity(
        noncomm_faces[0].id,
        "congruence closure truncated (cyclic graph or path/iteration budget exhausted) before certifying consistency",
      ),
    )
  }

  Ok(())
}

///|
fn sort_comm_objects(xs : Array[CommObject]) -> Array[CommObject] {
  let out = xs.map(fn(o) { { ..o.deep_clone(), ty: o.ty.canonicalize() } })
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
fn sort_comm_arrows(xs : Array[CommArrow]) -> Array[CommArrow] {
  let out = xs.map(fn(a) { { ..a.deep_clone(), evidence: sort_evidence_refs(a.evidence) } })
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
fn sort_comm_faces(xs : Array[CommFace]) -> Array[CommFace] {
  let out = xs.map(fn(f) { f.deep_clone() })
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
fn sort_universals(xs : Array[UniversalClaim]) -> Array[UniversalClaim] {
  let out = xs.map(fn(u) {
    { ..u.deep_clone(), involved_arrow_ids: @pv.sort_strings(u.involved_arrow_ids) }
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
fn compute_commutative_digest(d : CommutativeDiagram) -> @ct.Digest32 {
  let enc = @pv.CanonicalEncoder::new("silverfire-commutative-diagram-v2")
  enc.field("binding", d.binding.canonical_string())
  enc.field("cat", d.category.label())
  enc.list_field(
    "objs",
    d.objects.map(fn(o) {
      let oe = @pv.CanonicalEncoder::new("obj")
      oe.field("id", o.id)
      oe.field("ty", o.ty.canonical_string())
      oe.to_string()
    }),
  )
  enc.list_field(
    "arrows",
    d.arrows.map(fn(a) {
      let ae = @pv.CanonicalEncoder::new("arr")
      ae.field("id", a.id)
      ae.field("s", a.source_id)
      ae.field("t", a.target_id)
      ae.field("k", a.kind.label())
      ae.list_field("ev", a.evidence.map(fn(e) { e.canonical_string() }))
      ae.to_string()
    }),
  )
  enc.list_field(
    "faces",
    d.faces.map(fn(f) {
      let fe = @pv.CanonicalEncoder::new("face")
      fe.field("id", f.id)
      fe.field("l", framed_path_key(f.left_path))
      fe.field("r", framed_path_key(f.right_path))
      fe.field("st", f.status.canonical_string())
      fe.to_string()
    }),
  )
  enc.list_field(
    "univs",
    d.universals.map(fn(u) {
      let ue = @pv.CanonicalEncoder::new("univ")
      ue.field("id", u.id)
      ue.field("k", u.kind.label())
      ue.field("apex", u.apex_object_id)
      ue.list_field("arrs", @pv.sort_strings(u.involved_arrow_ids))
      ue.field("ev", u.evidence.canonical_string())
      ue.to_string()
    }),
  )
  enc.digest()
}

///|
/// Resolve a single `CommArrow` + its endpoint `CommObject` types into a framed canonical step string (`R3-B1`).
pub fn format_comm_arrow_step(
  arr : CommArrow,
  obj_map : Map[String, CommObject],
) -> String {
  let src_ty = match obj_map.get(arr.source_id) {
    Some(o) => o.ty.canonicalize().canonical_string()
    None => ""
  }
  let tgt_ty = match obj_map.get(arr.target_id) {
    Some(o) => o.ty.canonicalize().canonical_string()
    None => ""
  }
  canonical_arrow_step_identity(
    arr.id,
    arr.source_id,
    src_ty,
    arr.target_id,
    tgt_ty,
    arr.kind.label(),
    arr.label,
  )
}

///|
/// Compute the canonical statement digest for a `CommFace` within a `CommutativeDiagram`,
/// binding binding ID, category, face ID, face label, and every resolved arrow morphism
/// (endpoints, endpoint types, morphism kind, and label) on both paths (`R3-B1`).
pub fn compute_commutative_face_statement_digest(
  d : CommutativeDiagram,
  f : CommFace,
) -> @ct.Digest32 {
  let obj_map : Map[String, CommObject] = Map([])
  for o in d.objects {
    obj_map.set(o.id, { ..o, ty: o.ty.canonicalize() })
  }
  let arrow_map : Map[String, CommArrow] = Map([])
  for a in d.arrows {
    arrow_map.set(a.id, a)
  }
  let left_steps = f.left_path.map(fn(aid) {
    match arrow_map.get(aid) {
      Some(a) => format_comm_arrow_step(a, obj_map)
      None => aid
    }
  })
  let right_steps = f.right_path.map(fn(aid) {
    match arrow_map.get(aid) {
      Some(a) => format_comm_arrow_step(a, obj_map)
      None => aid
    }
  })
  canonical_commutative_face_statement_digest(
    d.binding.diagram_id,
    d.category.canonical_string(),
    f.id,
    f.label,
    left_steps,
    right_steps,
  )
}

///|
/// Validate a `CommutativeDiagram`, enforcing `SF-CAT-01`, `SF-CAT-06`, `SF-CAT-07`,
/// `SF-CAT-08`, `SF-CAT-09`, `SF-CAT-10`, `R2-01`, `R2-02`, and `R3-B1`.
pub fn validate_commutative_diagram(
  raw_d : CommutativeDiagram,
  registry? : TrustedArtifactRegistry = TrustedArtifactRegistry::repo_default(),
) -> Result[ValidatedCommutativeDiagram, CatError] {
  let d = raw_d.deep_clone()

  let obj_map : Map[String, CommObject] = Map([])
  for o in d.objects {
    if obj_map.contains(o.id) {
      return Err(DuplicateId(o.id))
    }
    obj_map.set(o.id, { ..o, ty: o.ty.canonicalize() })
  }

  let arrow_map : Map[String, CommArrow] = Map([])
  for a in d.arrows {
    if arrow_map.contains(a.id) {
      return Err(DuplicateId(a.id))
    }
    let src = match obj_map.get(a.source_id) {
      Some(o) => o
      None => return Err(UnknownReference(a.source_id))
    }
    let tgt = match obj_map.get(a.target_id) {
      Some(o) => o
      None => return Err(UnknownReference(a.target_id))
    }
    // SF-CAT-08: strict binary BilinearMap domain in Ab/Mod/Vect
    if a.kind == BilinearMap {
      if !d.category.permits_bilinear_map() || !src.ty.is_valid_bilinear_domain() {
        return Err(InvalidBilinearDomain(a.id, src.ty))
      }
    }
    // SF-CAT-09: raw SetMap forbidden in Ring and Field panels
    if a.kind == SetMap {
      match d.category {
        Ring | Field =>
          return Err(
            ForbiddenSetMapInAlgebraicCategory(a.id, d.category.label()),
          )
        _ => ()
      }
    }
    // Audit SF-CAT-09: apply CharacteristicMismatch to ALL structure-preserving arrow kinds!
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
    arrow_map.set(a.id, a)
  }

  let face_ids : Map[String, Bool] = Map([])
  for f in d.faces {
    if face_ids.contains(f.id) {
      return Err(DuplicateId(f.id))
    }
    face_ids.set(f.id, true)
    let (ls, lt) = match validate_arrow_path(f.id, f.left_path, arrow_map) {
      Err(e) => return Err(e)
      Ok(ep) => ep
    }
    let (rs, rt) = match validate_arrow_path(f.id, f.right_path, arrow_map) {
      Err(e) => return Err(e)
      Ok(ep) => ep
    }
    if ls != rs || lt != rt {
      return Err(PathEndpointMismatch(f.id, ls + "->" + lt, rs + "->" + rt))
    }
    // SF-CAT-10, R2-02, R3-B1: Commutes requires verified non-assumption receipt bound
    // to exact face claim, canonical face statement digest (paths + arrow identities), & revision
    match f.status {
      Commutes(ev) => {
        let left_steps = f.left_path.map(fn(aid) {
          format_comm_arrow_step(arrow_map.get(aid).unwrap(), obj_map)
        })
        let right_steps = f.right_path.map(fn(aid) {
          format_comm_arrow_step(arrow_map.get(aid).unwrap(), obj_map)
        })
        let face_stmt = canonical_commutative_face_statement_digest(
          d.binding.diagram_id,
          d.category.canonical_string(),
          f.id,
          f.label,
          left_steps,
          right_steps,
        )
        match
          verify_evidence_receipt_for(
            ev,
            f.id,
            f.id,
            d.binding.diagram_id,
            d.binding.revision_digest,
            face_stmt,
            registry~,
          ) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
      }
      NonCommuting(_) | Unknown(_) => ()
    }
  }

  // SF-CAT-06, SF-CAT-07, R2-01, R2-F1: congruence closure consistency over framed path keys
  match check_face_congruence_consistency(d.faces, d.objects, arrow_map) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let u_ids : Map[String, Bool] = Map([])
  for u in d.universals {
    if u_ids.contains(u.id) {
      return Err(DuplicateId(u.id))
    }
    u_ids.set(u.id, true)
    if !obj_map.contains(u.apex_object_id) {
      return Err(UnknownReference(u.apex_object_id))
    }
    for aid in u.involved_arrow_ids {
      if !arrow_map.contains(aid) {
        return Err(UnknownReference(aid))
      }
    }
  }

  let canonical : CommutativeDiagram = {
    binding: d.binding,
    category: d.category,
    objects: sort_comm_objects(d.objects),
    arrows: sort_comm_arrows(d.arrows),
    faces: sort_comm_faces(d.faces),
    universals: sort_universals(d.universals),
  }
  let digest = compute_commutative_digest(canonical)
  Ok({ diagram: canonical, semantic_digest: digest })
}
