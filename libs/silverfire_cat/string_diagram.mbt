///|
/// Core substructural Freyd / Markov / Symmetric Monoidal Category (SMC) string diagrams:
/// - Deep-cloned immutable snapshots (`SF-CAT-01`),
/// - Strict confidentiality / declassification checking with explicit `public_output_deps` (`SF-CAT-02`),
/// - Strict `(WireDiscipline, Multiplicity)` compatibility on every port & wire (`SF-CAT-03`),
/// - Non-empty effect rails + strict causal linear ordering on shared rails (`SF-CAT-04`),
/// - Non-empty guarded `Feedback(guard, init_state)` with ID-independent semantic back-edge cut (`SF-CAT-05`),
/// - Doctrine-scoped `Dagger` forbidden on `Effectful` boxes and `One` wires.

///|
#derive(Eq, Debug)
pub(all) struct CatPort {
  name : String
  ty : TypeExpr
  discipline : WireDiscipline
  multiplicity : Multiplicity
  visibility : Visibility
}

///|
pub fn CatPort::make(
  name : String,
  ty : TypeExpr,
  discipline : WireDiscipline,
  visibility? : Visibility = Public,
) -> CatPort {
  {
    name,
    ty: ty.canonicalize(),
    discipline,
    multiplicity: discipline.default_multiplicity(),
    visibility,
  }
}

///|
pub fn CatPort::deep_clone(self : CatPort) -> CatPort {
  { ..self, ty: self.ty.deep_clone() }
}

///|
pub fn CatPort::canonicalize(self : CatPort) -> CatPort {
  { ..self, ty: self.ty.canonicalize() }
}

///|
pub fn CatPort::canonical_string(self : CatPort) -> String {
  let enc = @pv.CanonicalEncoder::new("cat-port")
  enc.field("name", self.name)
  enc.field("ty", self.ty.canonical_string())
  enc.field("disc", self.discipline.label())
  enc.field("mult", self.multiplicity.label())
  enc.field("vis", self.visibility.label())
  enc.to_string()
}

///|
fn check_port_discipline_multiplicity(
  owner : String,
  p : CatPort,
) -> Result[Unit, CatError] {
  if !p.discipline.is_compatible_with(p.multiplicity) {
    return Err(InvalidPortMultiplicity(owner, p.discipline, p.multiplicity))
  }
  Ok(())
}

///|
/// Structured typed guarded-feedback specification (`R2-03`):
/// declares the exact guard predicate, initial state expression, state-carrier
/// `TypeExpr`, designated delayed-return input port index, and state-carrier
/// feedback output port index.
#derive(Eq, Debug)
pub(all) struct FeedbackSpec {
  guard_predicate : String
  init_state_expr : String
  state_carrier : TypeExpr
  return_input_port : Int
  feedback_output_port : Int
}

///|
pub fn FeedbackSpec::deep_clone(self : FeedbackSpec) -> FeedbackSpec {
  {
    guard_predicate: self.guard_predicate,
    init_state_expr: self.init_state_expr,
    state_carrier: self.state_carrier.deep_clone(),
    return_input_port: self.return_input_port,
    feedback_output_port: self.feedback_output_port,
  }
}

///|
/// Validated string-diagram cell kinds (no generic Frobenius MergeSpider/UnitSpider).
#derive(Eq, Debug)
pub(all) enum CellKind {
  Morphism(String, Array[String])
  Identity
  Swap
  CopySpider
  DiscardSpider
  Dagger(String)
  SubDiagram(String)
  Feedback(FeedbackSpec)
}

///|
pub fn CellKind::deep_clone(self : CellKind) -> CellKind {
  match self {
    Morphism(op, effs) => Morphism(op, effs.copy())
    Identity => Identity
    Swap => Swap
    CopySpider => CopySpider
    DiscardSpider => DiscardSpider
    Dagger(op) => Dagger(op)
    SubDiagram(r) => SubDiagram(r)
    Feedback(spec) => Feedback(spec.deep_clone())
  }
}

///|
pub fn CellKind::label(self : CellKind) -> String {
  match self {
    Morphism(op, _) => "Morphism:" + op
    Identity => "Identity"
    Swap => "Swap"
    CopySpider => "CopySpider"
    DiscardSpider => "DiscardSpider"
    Dagger(op) => "Dagger:" + op
    SubDiagram(ref_id) => "SubDiagram:" + ref_id
    Feedback(spec) => "Feedback:" + spec.guard_predicate
  }
}

///|
pub fn CellKind::canonical_string(self : CellKind) -> String {
  let enc = @pv.CanonicalEncoder::new("cell-kind")
  match self {
    Morphism(op, effects) => {
      enc.field("k", "Morphism")
      enc.field("op", op)
      enc.list_field("eff", effects)
    }
    Identity => enc.field("k", "Identity")
    Swap => enc.field("k", "Swap")
    CopySpider => enc.field("k", "CopySpider")
    DiscardSpider => enc.field("k", "DiscardSpider")
    Dagger(op) => {
      enc.field("k", "Dagger")
      enc.field("op", op)
    }
    SubDiagram(ref_id) => {
      enc.field("k", "SubDiagram")
      enc.field("ref", ref_id)
    }
    Feedback(spec) => {
      enc.field("k", "Feedback")
      enc.field("guard", spec.guard_predicate)
      enc.field("init", spec.init_state_expr)
      enc.field("carrier", spec.state_carrier.canonical_string())
      enc.int_field("ret_in", spec.return_input_port)
      enc.int_field("fb_out", spec.feedback_output_port)
    }
  }
  enc.to_string()
}

///|
#derive(Eq, Debug)
pub(all) enum WireEnd {
  BoundaryIn(Int)
  CellOut(String, Int)
  BoundaryOut(Int)
  CellIn(String, Int)
}

///|
pub fn WireEnd::canonical_key(self : WireEnd) -> String {
  match self {
    BoundaryIn(i) => "bin:" + i.to_string()
    CellOut(cid, i) => "cout:" + cid + ":" + i.to_string()
    BoundaryOut(i) => "bout:" + i.to_string()
    CellIn(cid, i) => "cin:" + cid + ":" + i.to_string()
  }
}

///|
/// Cell in a substructural SMC string diagram.
/// When a cell has any `Secret` input AND any `Public` output (`SF-CAT-02`), every
/// `Public` output MUST either be authorized by `declassifies == true` OR have an
/// explicit checked public-only input dependency entry `(out_idx, pub_in_indices)` in
/// `public_output_deps` where every referenced input port has `Visibility::Public`.
#derive(Eq, Debug)
pub(all) struct StringCell {
  id : String
  label : String
  kind : CellKind
  box_class : BoxClass
  declassifies : Bool
  public_output_deps : Array[(Int, Array[Int])]
  inputs : Array[CatPort]
  outputs : Array[CatPort]
  evidence : Array[EvidenceRef]
}

///|
fn clone_public_deps(
  deps : Array[(Int, Array[Int])],
) -> Array[(Int, Array[Int])] {
  deps.map(fn(kv) { (kv.0, kv.1.copy()) })
}

///|
fn sort_public_deps(
  deps : Array[(Int, Array[Int])],
) -> Array[(Int, Array[Int])] {
  let out = deps.map(fn(kv) {
    let ins = kv.1.copy()
    let m = ins.length()
    for a = 0; a < m; a = a + 1 {
      let mut b = a
      for c = a + 1; c < m; c = c + 1 {
        if ins[c] < ins[b] {
          b = c
        }
      }
      if b != a {
        let t = ins[a]
        ins[a] = ins[b]
        ins[b] = t
      }
    }
    (kv.0, ins)
  })
  let n = out.length()
  for i = 0; i < n; i = i + 1 {
    let mut best = i
    for j = i + 1; j < n; j = j + 1 {
      if out[j].0 < out[best].0 {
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
pub fn StringCell::deep_clone(self : StringCell) -> StringCell {
  {
    id: self.id,
    label: self.label,
    kind: self.kind.deep_clone(),
    box_class: self.box_class.deep_clone(),
    declassifies: self.declassifies,
    public_output_deps: clone_public_deps(self.public_output_deps),
    inputs: self.inputs.map(fn(p) { p.deep_clone() }),
    outputs: self.outputs.map(fn(p) { p.deep_clone() }),
    evidence: self.evidence.copy(),
  }
}

///|
#derive(Eq, Debug)
pub(all) struct StringWire {
  id : String
  source : WireEnd
  sink : WireEnd
  ty : TypeExpr
  discipline : WireDiscipline
  visibility : Visibility
  label : String
}

///|
pub fn StringWire::deep_clone(self : StringWire) -> StringWire {
  { ..self, ty: self.ty.deep_clone() }
}

///|
#derive(Eq, Debug)
pub(all) struct StringDiagram {
  binding : DiagramBinding
  doctrine : DiagramDoctrine
  inputs : Array[CatPort]
  outputs : Array[CatPort]
  cells : Array[StringCell]
  wires : Array[StringWire]
}

///|
pub fn StringDiagram::deep_clone(self : StringDiagram) -> StringDiagram {
  {
    binding: self.binding,
    doctrine: self.doctrine.deep_clone(),
    inputs: self.inputs.map(fn(p) { p.deep_clone() }),
    outputs: self.outputs.map(fn(p) { p.deep_clone() }),
    cells: self.cells.map(fn(c) { c.deep_clone() }),
    wires: self.wires.map(fn(w) { w.deep_clone() }),
  }
}

///|
/// Ordered causal execution trace along one named linear effect state rail.
#derive(Eq, Debug)
pub(all) struct StateRailSchedule {
  rail_name : String
  ordered_cell_ids : Array[String]
}

///|
/// Private-constructor validated SMC string diagram (`SF-CAT-01`: all accessors
/// return deep clones so external mutation can NEVER corrupt cached invariants or digests).
pub struct ValidatedStringDiagram {
  priv diagram : StringDiagram
  priv semantic_digest : @ct.Digest32
  priv topological_layers : Array[Array[String]]
  priv state_rail_schedules : Array[StateRailSchedule]
}

///|
pub fn ValidatedStringDiagram::diagram(
  self : ValidatedStringDiagram,
) -> StringDiagram {
  self.diagram.deep_clone()
}

///|
pub fn ValidatedStringDiagram::semantic_digest(
  self : ValidatedStringDiagram,
) -> @ct.Digest32 {
  self.semantic_digest
}

///|
pub fn ValidatedStringDiagram::topological_layers(
  self : ValidatedStringDiagram,
) -> Array[Array[String]] {
  self.topological_layers.map(fn(layer) { layer.copy() })
}

///|
pub fn ValidatedStringDiagram::state_rail_schedules(
  self : ValidatedStringDiagram,
) -> Array[StateRailSchedule] {
  self.state_rail_schedules.map(fn(s) {
    { rail_name: s.rail_name, ordered_cell_ids: s.ordered_cell_ids.copy() }
  })
}

///|
pub fn ValidatedStringDiagram::binding(
  self : ValidatedStringDiagram,
) -> DiagramBinding {
  self.diagram.binding
}

///|
pub fn id_diagram(
  ports : Array[CatPort],
  doctrine? : DiagramDoctrine = DiagramDoctrine::substructural_smc(),
  binding? : DiagramBinding = DiagramBinding::standalone(
    "id",
    "Identity",
    "Identity wiring",
    "core",
  ),
) -> StringDiagram {
  let wires : Array[StringWire] = []
  for i = 0; i < ports.length(); i = i + 1 {
    let p = ports[i].canonicalize()
    wires.push({
      id: "id_w_" + i.to_string(),
      source: BoundaryIn(i),
      sink: BoundaryOut(i),
      ty: p.ty.deep_clone(),
      discipline: p.discipline,
      visibility: p.visibility,
      label: p.name,
    })
  }
  {
    binding,
    doctrine,
    inputs: ports.map(fn(p) { p.canonicalize() }),
    outputs: ports.map(fn(p) { p.canonicalize() }),
    cells: [],
    wires,
  }
}

///|
fn single_cell_diagram(
  cell : StringCell,
  doctrine : DiagramDoctrine,
  binding : DiagramBinding,
) -> StringDiagram {
  let ins = cell.inputs.map(fn(p) { p.canonicalize() })
  let outs = cell.outputs.map(fn(p) { p.canonicalize() })
  let wires : Array[StringWire] = []
  for i = 0; i < ins.length(); i = i + 1 {
    wires.push({
      id: cell.id + "_in_" + i.to_string(),
      source: BoundaryIn(i),
      sink: CellIn(cell.id, i),
      ty: ins[i].ty.deep_clone(),
      discipline: ins[i].discipline,
      visibility: ins[i].visibility,
      label: ins[i].name,
    })
  }
  for i = 0; i < outs.length(); i = i + 1 {
    wires.push({
      id: cell.id + "_out_" + i.to_string(),
      source: CellOut(cell.id, i),
      sink: BoundaryOut(i),
      ty: outs[i].ty.deep_clone(),
      discipline: outs[i].discipline,
      visibility: outs[i].visibility,
      label: outs[i].name,
    })
  }
  {
    binding,
    doctrine,
    inputs: ins.map(fn(p) { p.deep_clone() }),
    outputs: outs.map(fn(p) { p.deep_clone() }),
    cells: [{ ..cell.deep_clone(), inputs: ins, outputs: outs }],
    wires,
  }
}

///|
pub fn morphism_box(
  id : String,
  label : String,
  op_name : String,
  effects : Array[String],
  inputs : Array[CatPort],
  outputs : Array[CatPort],
  box_class? : BoxClass? = None,
  declassifies? : Bool = false,
  public_output_deps? : Array[(Int, Array[Int])] = [],
  evidence? : Array[EvidenceRef] = [],
  doctrine? : DiagramDoctrine = DiagramDoctrine::substructural_smc(),
  binding? : DiagramBinding = DiagramBinding::standalone(
    id,
    label,
    op_name,
    "core",
  ),
) -> StringDiagram {
  let cls = match box_class {
    Some(c) => c.deep_clone()
    None => if effects.is_empty() { Pure } else { Effectful(effects.copy()) }
  }
  single_cell_diagram(
    {
      id,
      label,
      kind: Morphism(op_name, effects.copy()),
      box_class: cls,
      declassifies,
      public_output_deps: clone_public_deps(public_output_deps),
      inputs: inputs.map(fn(p) { p.deep_clone() }),
      outputs: outputs.map(fn(p) { p.deep_clone() }),
      evidence: evidence.copy(),
    },
    doctrine,
    binding,
  )
}

///|
pub fn swap_box(
  left : CatPort,
  right : CatPort,
  id? : String = "swap",
  doctrine? : DiagramDoctrine = DiagramDoctrine::substructural_smc(),
  binding? : DiagramBinding = DiagramBinding::standalone(
    "swap",
    "Symmetry Swap",
    "Braiding",
    "core",
  ),
) -> StringDiagram {
  single_cell_diagram(
    {
      id,
      label: "swap",
      kind: Swap,
      box_class: Pure,
      declassifies: false,
      public_output_deps: [],
      inputs: [left.deep_clone(), right.deep_clone()],
      outputs: [right.deep_clone(), left.deep_clone()],
      evidence: [],
    },
    doctrine,
    binding,
  )
}

///|
pub fn copy_spider(
  port : CatPort,
  id? : String = "copy",
  doctrine? : DiagramDoctrine = DiagramDoctrine::substructural_smc(),
  binding? : DiagramBinding = DiagramBinding::standalone(
    "copy",
    "Copy Spider",
    "Diagonal comultiplication",
    "core",
  ),
) -> StringDiagram {
  single_cell_diagram(
    {
      id,
      label: "Delta",
      kind: CopySpider,
      box_class: Pure,
      declassifies: false,
      public_output_deps: [],
      inputs: [port.deep_clone()],
      outputs: [port.deep_clone(), port.deep_clone()],
      evidence: [],
    },
    doctrine,
    binding,
  )
}

///|
pub fn discard_spider(
  port : CatPort,
  id? : String = "discard",
  doctrine? : DiagramDoctrine = DiagramDoctrine::substructural_smc(),
  binding? : DiagramBinding = DiagramBinding::standalone(
    "discard",
    "Discard Spider",
    "Counit deletion",
    "core",
  ),
) -> StringDiagram {
  single_cell_diagram(
    {
      id,
      label: "!",
      kind: DiscardSpider,
      box_class: Pure,
      declassifies: false,
      public_output_deps: [],
      inputs: [port.deep_clone()],
      outputs: [],
      evidence: [],
    },
    doctrine,
    binding,
  )
}

///|
pub fn dagger_box(
  id : String,
  label : String,
  op_name : String,
  inputs : Array[CatPort],
  outputs : Array[CatPort],
  box_class? : BoxClass = Pure,
  evidence? : Array[EvidenceRef] = [],
  doctrine? : DiagramDoctrine = {
    label: "DaggerSMC",
    has_dagger: true,
    has_feedback: false,
    feedback_guards: [],
  },
  binding? : DiagramBinding = DiagramBinding::standalone(
    id,
    label,
    op_name,
    "core",
  ),
) -> StringDiagram {
  single_cell_diagram(
    {
      id,
      label,
      kind: Dagger(op_name),
      box_class: box_class.deep_clone(),
      declassifies: false,
      public_output_deps: [],
      inputs: inputs.map(fn(p) { p.deep_clone() }),
      outputs: outputs.map(fn(p) { p.deep_clone() }),
      evidence: evidence.copy(),
    },
    doctrine,
    binding,
  )
}

///|
pub fn sub_diagram_box(
  id : String,
  label : String,
  sub_ref_id : String,
  inputs : Array[CatPort],
  outputs : Array[CatPort],
  box_class? : BoxClass = Pure,
  declassifies? : Bool = false,
  public_output_deps? : Array[(Int, Array[Int])] = [],
  evidence? : Array[EvidenceRef] = [],
  doctrine? : DiagramDoctrine = DiagramDoctrine::substructural_smc(),
  binding? : DiagramBinding = DiagramBinding::standalone(
    id,
    label,
    sub_ref_id,
    "core",
  ),
) -> StringDiagram {
  single_cell_diagram(
    {
      id,
      label,
      kind: SubDiagram(sub_ref_id),
      box_class: box_class.deep_clone(),
      declassifies,
      public_output_deps: clone_public_deps(public_output_deps),
      inputs: inputs.map(fn(p) { p.deep_clone() }),
      outputs: outputs.map(fn(p) { p.deep_clone() }),
      evidence: evidence.copy(),
    },
    doctrine,
    binding,
  )
}

///|
pub fn feedback_box(
  id : String,
  label : String,
  guard_id : String,
  init_state : String,
  inputs : Array[CatPort],
  outputs : Array[CatPort],
  return_input_port? : Int = 0,
  feedback_output_port? : Int = 0,
  box_class? : BoxClass = Causal,
  evidence? : Array[EvidenceRef] = [],
  doctrine? : DiagramDoctrine? = None,
  binding? : DiagramBinding = DiagramBinding::standalone(
    id,
    label,
    guard_id,
    "core",
  ),
) -> StringDiagram {
  let carrier = if return_input_port >= 0 && return_input_port < inputs.length() {
    inputs[return_input_port].ty.deep_clone()
  } else {
    Atom("State")
  }
  let eff_doc : DiagramDoctrine = match doctrine {
    Some(d) => d.deep_clone()
    None =>
      if guard_id.trim() != "" && init_state.trim() != "" {
        DiagramDoctrine::with_feedback_guards([(guard_id, init_state, carrier.deep_clone())])
      } else {
        {
          label: "GuardedFeedbackSMC",
          has_dagger: false,
          has_feedback: true,
          feedback_guards: [],
        }
      }
  }
  single_cell_diagram(
    {
      id,
      label,
      kind: Feedback({
        guard_predicate: guard_id,
        init_state_expr: init_state,
        state_carrier: carrier,
        return_input_port,
        feedback_output_port,
      }),
      box_class: box_class.deep_clone(),
      declassifies: false,
      public_output_deps: [],
      inputs: inputs.map(fn(p) { p.deep_clone() }),
      outputs: outputs.map(fn(p) { p.deep_clone() }),
      evidence: evidence.copy(),
    },
    eff_doc,
    binding,
  )
}

///|
fn rename_wire_end(end : WireEnd, id_map : Map[String, String]) -> WireEnd {
  match end {
    BoundaryIn(i) => BoundaryIn(i)
    BoundaryOut(i) => BoundaryOut(i)
    CellOut(cid, i) =>
      match id_map.get(cid) {
        Some(n) => CellOut(n, i)
        None => CellOut(cid, i)
      }
    CellIn(cid, i) =>
      match id_map.get(cid) {
        Some(n) => CellIn(n, i)
        None => CellIn(cid, i)
      }
  }
}

///|
fn fresh_unique_id(base : String, used : Map[String, Bool]) -> String {
  if !used.contains(base) {
    used.set(base, true)
    return base
  }
  let mut idx = 2
  while true {
    let cand = base + "_" + idx.to_string()
    if !used.contains(cand) {
      used.set(cand, true)
      return cand
    }
    idx = idx + 1
  }
  base
}

///|
fn merge_doctrines(a : DiagramDoctrine, b : DiagramDoctrine) -> DiagramDoctrine {
  let guards : Array[(String, String, TypeExpr)] = []
  for g in a.feedback_guards {
    guards.push((g.0, g.1, g.2.deep_clone()))
  }
  for g in b.feedback_guards {
    let mut dup = false
    for ex in guards {
      if ex.0 == g.0 && ex.1 == g.1 && ex.2 == g.2 {
        dup = true
        break
      }
    }
    if !dup {
      guards.push((g.0, g.1, g.2.deep_clone()))
    }
  }
  {
    label: a.label,
    has_dagger: a.has_dagger || b.has_dagger,
    has_feedback: a.has_feedback || b.has_feedback,
    feedback_guards: guards,
  }
}

///|
pub fn seq(
  f : StringDiagram,
  g : StringDiagram,
  binding? : DiagramBinding? = None,
) -> Result[StringDiagram, CatError] {
  if f.outputs.length() != g.inputs.length() {
    return Err(ArityMismatch(f.outputs.length(), g.inputs.length()))
  }
  for i = 0; i < f.outputs.length(); i = i + 1 {
    let lo = f.outputs[i].canonicalize()
    let ri = g.inputs[i].canonicalize()
    let wname = "seq_boundary_" + i.to_string()
    match check_port_discipline_multiplicity(wname + ".left", lo) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    match check_port_discipline_multiplicity(wname + ".right", ri) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    match check_type_expr_compat(wname, lo.ty, ri.ty) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    if lo.discipline != ri.discipline {
      return Err(WireDisciplineMismatch(wname, lo.discipline, ri.discipline))
    }
    if lo.multiplicity != ri.multiplicity {
      return Err(InvalidPortMultiplicity(wname, lo.discipline, ri.multiplicity))
    }
    if lo.visibility != ri.visibility {
      return Err(VisibilityMismatch(wname, lo.visibility, ri.visibility))
    }
  }

  let used_cells : Map[String, Bool] = Map([])
  let used_wires : Map[String, Bool] = Map([])
  let cells : Array[StringCell] = []
  for c in f.cells {
    used_cells.set(c.id, true)
    cells.push(c.deep_clone())
  }
  let g_cell_map : Map[String, String] = Map([])
  for c in g.cells {
    let nid = fresh_unique_id(c.id, used_cells)
    g_cell_map.set(c.id, nid)
    cells.push({ ..c.deep_clone(), id: nid })
  }

  let f_out_src : Map[Int, (WireEnd, String)] = Map([])
  let f_non_out : Array[StringWire] = []
  for w in f.wires {
    match w.sink {
      BoundaryOut(i) => f_out_src.set(i, (w.source, w.label))
      _ => f_non_out.push(w.deep_clone())
    }
  }
  let g_in_sink : Map[Int, (WireEnd, String)] = Map([])
  let g_non_in : Array[StringWire] = []
  for w in g.wires {
    let remapped : StringWire = {
      ..w.deep_clone(),
      source: rename_wire_end(w.source, g_cell_map),
      sink: rename_wire_end(w.sink, g_cell_map),
    }
    match remapped.source {
      BoundaryIn(i) => g_in_sink.set(i, (remapped.sink, remapped.label))
      _ => g_non_in.push(remapped)
    }
  }

  let wires : Array[StringWire] = []
  for w in f_non_out {
    let wid = fresh_unique_id(w.id, used_wires)
    wires.push({ ..w, id: wid })
  }
  for w in g_non_in {
    let wid = fresh_unique_id(w.id, used_wires)
    wires.push({ ..w, id: wid })
  }
  for i = 0; i < f.outputs.length(); i = i + 1 {
    match (f_out_src.get(i), g_in_sink.get(i)) {
      (Some((src, l1)), Some((snk, l2))) => {
        let p = f.outputs[i].canonicalize()
        let lbl = if l1 != "" { l1 } else if l2 != "" { l2 } else { p.name }
        let wid = fresh_unique_id("seq_w_" + i.to_string(), used_wires)
        wires.push({
          id: wid,
          source: src,
          sink: snk,
          ty: p.ty.deep_clone(),
          discipline: p.discipline,
          visibility: p.visibility,
          label: lbl,
        })
      }
      (None, _) => return Err(DanglingPort("left.BoundaryOut(" + i.to_string() + ")"))
      (_, None) => return Err(DanglingPort("right.BoundaryIn(" + i.to_string() + ")"))
    }
  }

  let final_binding = match binding {
    Some(b) => b
    None => f.binding
  }
  Ok({
    binding: final_binding,
    doctrine: merge_doctrines(f.doctrine, g.doctrine),
    inputs: f.inputs.map(fn(p) { p.canonicalize() }),
    outputs: g.outputs.map(fn(p) { p.canonicalize() }),
    cells,
    wires,
  })
}

///|
pub fn tensor(
  f : StringDiagram,
  g : StringDiagram,
  binding? : DiagramBinding? = None,
) -> Result[StringDiagram, CatError] {
  let in_offset = f.inputs.length()
  let out_offset = f.outputs.length()
  let inputs : Array[CatPort] = []
  for p in f.inputs {
    inputs.push(p.canonicalize())
  }
  for p in g.inputs {
    inputs.push(p.canonicalize())
  }
  let outputs : Array[CatPort] = []
  for p in f.outputs {
    outputs.push(p.canonicalize())
  }
  for p in g.outputs {
    outputs.push(p.canonicalize())
  }

  let used_cells : Map[String, Bool] = Map([])
  let used_wires : Map[String, Bool] = Map([])
  let cells : Array[StringCell] = []
  for c in f.cells {
    used_cells.set(c.id, true)
    cells.push(c.deep_clone())
  }
  let g_cell_map : Map[String, String] = Map([])
  for c in g.cells {
    let nid = fresh_unique_id(c.id, used_cells)
    g_cell_map.set(c.id, nid)
    cells.push({ ..c.deep_clone(), id: nid })
  }

  let wires : Array[StringWire] = []
  for w in f.wires {
    let wid = fresh_unique_id(w.id, used_wires)
    wires.push({ ..w.deep_clone(), id: wid })
  }
  for w in g.wires {
    let wid = fresh_unique_id(w.id, used_wires)
    let src = match rename_wire_end(w.source, g_cell_map) {
      BoundaryIn(i) => BoundaryIn(i + in_offset)
      other => other
    }
    let snk = match rename_wire_end(w.sink, g_cell_map) {
      BoundaryOut(i) => BoundaryOut(i + out_offset)
      other => other
    }
    wires.push({ ..w.deep_clone(), id: wid, source: src, sink: snk })
  }

  let final_binding = match binding {
    Some(b) => b
    None => f.binding
  }
  Ok({
    binding: final_binding,
    doctrine: merge_doctrines(f.doctrine, g.doctrine),
    inputs,
    outputs,
    cells,
    wires,
  })
}

///|
fn sort_string_cells(cells : Array[StringCell]) -> Array[StringCell] {
  let out = cells.map(fn(c) {
    {
      ..c.deep_clone(),
      public_output_deps: sort_public_deps(c.public_output_deps),
      inputs: c.inputs.map(fn(p) { p.canonicalize() }),
      outputs: c.outputs.map(fn(p) { p.canonicalize() }),
      evidence: sort_evidence_refs(c.evidence),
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
fn wire_sort_key(w : StringWire) -> String {
  w.source.canonical_key() + "->" + w.sink.canonical_key()
}

///|
fn sort_string_wires(wires : Array[StringWire]) -> Array[StringWire] {
  let out = wires.map(fn(w) { { ..w.deep_clone(), ty: w.ty.canonicalize() } })
  let n = out.length()
  for i = 0; i < n; i = i + 1 {
    let mut best = i
    for j = i + 1; j < n; j = j + 1 {
      let kj = wire_sort_key(out[j])
      let kb = wire_sort_key(out[best])
      if kj < kb || (kj == kb && out[j].id < out[best].id) {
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
fn feedback_spec_of(c : StringCell) -> FeedbackSpec? {
  match c.kind {
    Feedback(spec) => Some(spec)
    _ => None
  }
}

///|
fn is_feedback_cell(c : StringCell) -> Bool {
  feedback_spec_of(c) is Some(_)
}

///|
fn can_reach(
  start : String,
  target : String,
  adj : Map[String, Array[String]],
) -> Bool {
  if start == target {
    return true
  }
  let visited : Map[String, Bool] = Map([])
  let queue : Array[String] = [start]
  visited.set(start, true)
  let mut head = 0
  while head < queue.length() {
    let cur = queue[head]
    head = head + 1
    for nbr in adj.get(cur).unwrap_or([]) {
      if nbr == target {
        return true
      }
      if !visited.contains(nbr) {
        visited.set(nbr, true)
        queue.push(nbr)
      }
    }
  }
  false
}

///|
/// Semantic cycle detection & ID-independent topological layering (`SF-CAT-05`):
/// - Without `doctrine.has_feedback`, ANY cycle fails with `UnlicensedCycle`.
/// - With `doctrine.has_feedback`, ONLY cycle-closing return edges `(u -> v)` whose
///   target `v` is a validated `Feedback(guard, init)` cell that can reach `u` are cut
///   as semantic delayed feedback edges (ZERO identifier comparison `u >= v`!).
/// - Remaining DAG MUST be strictly acyclic; layer placement equals longest path from
///   DAG roots so renaming cell IDs preserves exact semantic layer assignments!
fn detect_cycles_and_layer(
  cells : Array[StringCell],
  wires : Array[StringWire],
  doctrine : DiagramDoctrine,
) -> Result[(Array[Array[String]], Map[String, Array[String]]), CatError] {
  let cell_map : Map[String, StringCell] = Map([])
  let full_adj : Map[String, Array[String]] = Map([])
  for c in cells {
    cell_map.set(c.id, c)
    full_adj.set(c.id, [])
  }
  for w in wires {
    match (w.source, w.sink) {
      (CellOut(u, _), CellIn(v, _)) =>
        match full_adj.get(u) {
          Some(nbrs) => if !nbrs.contains(v) { nbrs.push(v) }
          None => ()
        }
      _ => ()
    }
  }

  // Audit SF-CAT-05: Check that NO Linear/One wire enters OR traverses the SCC of any Feedback cell!
  if doctrine.has_feedback {
    for c in cells {
      if is_feedback_cell(c) {
        let scc : Map[String, Bool] = Map([])
        for other in cells {
          if can_reach(c.id, other.id, full_adj) &&
            can_reach(other.id, c.id, full_adj) {
            scc.set(other.id, true)
          }
        }
        // Only enforce SCC cycle rule when `c` actually participates in a non-trivial cycle
        let mut has_cycle = false
        for w in wires {
          match (w.source, w.sink) {
            (CellOut(u, _), CellIn(v, _)) =>
              if scc.contains(u) && scc.contains(v) {
                has_cycle = true
              }
            _ => ()
          }
        }
        if has_cycle {
          for w in wires {
            let touches_scc = match (w.source, w.sink) {
              (CellOut(u, _), CellIn(v, _)) => scc.contains(u) || scc.contains(v)
              (BoundaryIn(_), CellIn(v, _)) => scc.contains(v)
              (CellOut(u, _), BoundaryOut(_)) => scc.contains(u)
              _ => false
            }
            let w_mult = w.discipline.default_multiplicity()
            if touches_scc && (w_mult == One || w_mult == AtMostOne) {
              return Err(FeedbackOnOneUseWire(c.id, w.id))
            }
          }
        }
      }
    }
  }

  // Build DAG adjacency by cutting ONLY explicitly designated delayed-return wires
  // `CellOut(u, _) -> CellIn(v, spec.return_input_port)` on validated Feedback cells (`R2-03`).
  // Any non-designated cycle (including a second loop into another port of the same Feedback cell!)
  // remains in `dag_adj` and fails `UnlicensedCycle`!
  let dag_adj : Map[String, Array[String]] = Map([])
  let dag_indeg : Map[String, Int] = Map([])
  for c in cells {
    dag_adj.set(c.id, [])
    dag_indeg.set(c.id, 0)
  }
  for w in wires {
    match (w.source, w.sink) {
      (CellOut(u, _), CellIn(v, sink_port)) => {
        let is_designated_return_wire = if doctrine.has_feedback {
          match cell_map.get(v) {
            Some(vc) =>
              match feedback_spec_of(vc) {
                Some(spec) =>
                  sink_port == spec.return_input_port &&
                  can_reach(v, u, full_adj)
                None => false
              }
            None => false
          }
        } else {
          false
        }
        if !is_designated_return_wire {
          match dag_adj.get(u) {
            Some(nbrs) =>
              if !nbrs.contains(v) {
                nbrs.push(v)
                dag_indeg.set(v, dag_indeg.get(v).unwrap_or(0) + 1)
              }
            None => ()
          }
        }
      }
      _ => ()
    }
  }

  // Verify remaining `dag_adj` is strictly acyclic
  let color : Map[String, Int] = Map([])
  let stack : Array[String] = []
  let mut found_cycle : Array[String]? = None

  fn dfs(u : String) -> Unit {
    if found_cycle is Some(_) {
      return
    }
    color.set(u, 1)
    stack.push(u)
    let nbrs = @pv.sort_strings(dag_adj.get(u).unwrap_or([]))
    for v in nbrs {
      let col = color.get(v).unwrap_or(0)
      if col == 1 {
        let cyc : Array[String] = []
        let mut cap = false
        for s in stack {
          if s == v {
            cap = true
          }
          if cap {
            cyc.push(s)
          }
        }
        cyc.push(v)
        found_cycle = Some(cyc)
        return
      } else if col == 0 {
        dfs(v)
        if found_cycle is Some(_) {
          return
        }
      }
    }
    let _ = stack.pop()
    color.set(u, 2)
  }

  for c in cells {
    if color.get(c.id).unwrap_or(0) == 0 {
      dfs(c.id)
      match found_cycle {
        Some(cyc) => return Err(UnlicensedCycle(cyc))
        None => ()
      }
    }
  }

  // Pure Kahn layering by exact DAG depth (100% independent of identifier ordering!)
  let layers : Array[Array[String]] = []
  let mut ready : Array[String] = []
  for c in cells {
    if dag_indeg.get(c.id).unwrap_or(0) == 0 {
      ready.push(c.id)
    }
  }
  ready = @pv.sort_strings(ready)

  let mut placed_count = 0
  while !ready.is_empty() {
    let cur = ready
    layers.push(cur)
    let next_ready : Array[String] = []
    for u in cur {
      placed_count = placed_count + 1
      for v in dag_adj.get(u).unwrap_or([]) {
        let rem = dag_indeg.get(v).unwrap_or(0) - 1
        dag_indeg.set(v, rem)
        if rem == 0 {
          next_ready.push(v)
        }
      }
    }
    ready = @pv.sort_strings(next_ready)
  }

  if placed_count != cells.length() {
    let leftovers : Array[String] = []
    for c in cells {
      if dag_indeg.get(c.id).unwrap_or(0) > 0 {
        leftovers.push(c.id)
      }
    }
    return Err(UnlicensedCycle(leftovers))
  }
  Ok((layers, dag_adj))
}

///|
/// Build strictly verified causal linear state-rail schedules (`SF-CAT-04`):
/// every pair of distinct cells sharing rail `r` MUST be causally ordered in `dag_adj`
/// (otherwise returns `CatError::UnorderedEffectRail` instead of synthesizing ID order!).
fn build_verified_state_rail_schedules(
  cells : Array[StringCell],
  dag_adj : Map[String, Array[String]],
) -> Result[Array[StateRailSchedule], CatError] {
  let rail_to_cells : Map[String, Array[String]] = Map([])
  let rail_names : Array[String] = []
  for c in cells {
    for r in c.box_class.rails() {
      if !rail_names.contains(r) {
        rail_names.push(r)
        rail_to_cells.set(r, [])
      }
      match rail_to_cells.get(r) {
        Some(xs) => xs.push(c.id)
        None => ()
      }
    }
  }
  let sorted_rails = @pv.sort_strings(rail_names)
  let schedules : Array[StateRailSchedule] = []
  for r in sorted_rails {
    let members = rail_to_cells.get(r).unwrap_or([])
    let n = members.length()
    // Verify total causal comparability across every pair (u, v) on rail r
    for i = 0; i < n; i = i + 1 {
      for j = i + 1; j < n; j = j + 1 {
        let u = members[i]
        let v = members[j]
        if !can_reach(u, v, dag_adj) && !can_reach(v, u, dag_adj) {
          return Err(UnorderedEffectRail(r, u, v))
        }
      }
    }
    // Sort strictly by unique causal reachability order (u before v iff u reaches v)
    let ordered = members.copy()
    for i = 0; i < n; i = i + 1 {
      let mut best = i
      for j = i + 1; j < n; j = j + 1 {
        if can_reach(ordered[j], ordered[best], dag_adj) {
          best = j
        }
      }
      if best != i {
        let tmp = ordered[i]
        ordered[i] = ordered[best]
        ordered[best] = tmp
      }
    }
    schedules.push({ rail_name: r, ordered_cell_ids: ordered })
  }
  Ok(schedules)
}

///|
fn compute_string_diagram_digest(
  d : StringDiagram,
  sorted_cells : Array[StringCell],
  sorted_wires : Array[StringWire],
  rail_schedules : Array[StateRailSchedule],
) -> @ct.Digest32 {
  let enc = @pv.CanonicalEncoder::new("silverfire-string-diagram-v2")
  enc.field("binding", d.binding.canonical_string())
  enc.field("doctrine", d.doctrine.canonical_string())
  enc.list_field("inputs", d.inputs.map(fn(p) { p.canonical_string() }))
  enc.list_field("outputs", d.outputs.map(fn(p) { p.canonical_string() }))
  let cell_strs : Array[String] = []
  for c in sorted_cells {
    let ce = @pv.CanonicalEncoder::new("cell")
    ce.field("id", c.id)
    ce.field("kind", c.kind.canonical_string())
    ce.field("class", c.box_class.canonical_string())
    ce.bool_field("declass", c.declassifies)
    ce.list_field(
      "pub_deps",
      c.public_output_deps.map(fn(kv) {
        let de = @pv.CanonicalEncoder::new("pdep")
        de.int_field("out", kv.0)
        de.list_field("ins", kv.1.map(fn(x) { x.to_string() }))
        de.to_string()
      }),
    )
    ce.list_field("in", c.inputs.map(fn(p) { p.canonical_string() }))
    ce.list_field("out", c.outputs.map(fn(p) { p.canonical_string() }))
    ce.list_field("ev", c.evidence.map(fn(e) { e.canonical_string() }))
    cell_strs.push(ce.to_string())
  }
  enc.list_field("cells", cell_strs)
  let wire_strs : Array[String] = []
  for w in sorted_wires {
    let we = @pv.CanonicalEncoder::new("wire")
    we.field("src", w.source.canonical_key())
    we.field("snk", w.sink.canonical_key())
    we.field("ty", w.ty.canonical_string())
    we.field("disc", w.discipline.label())
    we.field("vis", w.visibility.label())
    wire_strs.push(we.to_string())
  }
  enc.list_field("wires", wire_strs)
  let rail_strs : Array[String] = []
  for rs in rail_schedules {
    let re = @pv.CanonicalEncoder::new("rail")
    re.field("name", rs.rail_name)
    re.list_field("order", rs.ordered_cell_ids)
    rail_strs.push(re.to_string())
  }
  enc.list_field("state_rails", rail_strs)
  enc.digest()
}

///|
/// Validate a substructural Freyd/SMC `StringDiagram`, enforcing `SF-CAT-01`..`SF-CAT-05`,
/// and return an immutable deep-cloned `ValidatedStringDiagram`.
pub fn validate_string_diagram(
  raw_d : StringDiagram,
) -> Result[ValidatedStringDiagram, CatError] {
  // Deep-clone on ingestion (`SF-CAT-01`)
  let d = raw_d.deep_clone()

  // Check boundary port discipline/multiplicity compatibility (`SF-CAT-03`)
  for i = 0; i < d.inputs.length(); i = i + 1 {
    match
      check_port_discipline_multiplicity("BoundaryIn(" + i.to_string() + ")", d.inputs[i]) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  for i = 0; i < d.outputs.length(); i = i + 1 {
    match
      check_port_discipline_multiplicity("BoundaryOut(" + i.to_string() + ")", d.outputs[i]) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }

  let cell_map : Map[String, StringCell] = Map([])
  for c in d.cells {
    if cell_map.contains(c.id) {
      return Err(DuplicateId(c.id))
    }
    cell_map.set(c.id, c)
  }

  for c in d.cells {
    // Check cell port discipline/multiplicity compatibility (`SF-CAT-03`)
    for i = 0; i < c.inputs.length(); i = i + 1 {
      match
        check_port_discipline_multiplicity(c.id + ".in[" + i.to_string() + "]", c.inputs[i]) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    }
    for i = 0; i < c.outputs.length(); i = i + 1 {
      match
        check_port_discipline_multiplicity(c.id + ".out[" + i.to_string() + "]", c.outputs[i]) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    }

    // Effect rail declaration consistency (`SF-CAT-04`)
    match c.box_class {
      Effectful(rails) => {
        if rails.is_empty() {
          return Err(
            InvalidEffectRail(c.id, "Effectful box must declare at least one non-empty state rail"),
          )
        }
        let seen_r : Map[String, Bool] = Map([])
        for r in rails {
          if r.trim() == "" {
            return Err(InvalidEffectRail(c.id, "rail name must be non-empty"))
          }
          if seen_r.contains(r) {
            return Err(InvalidEffectRail(c.id, "duplicate rail '" + r + "' on same cell"))
          }
          seen_r.set(r, true)
        }
        // R2-11: Morphism declared effects MUST match Effectful rails consistently
        // (prevents hiding shared declared effects under disjoint rail names!).
        match c.kind {
          Morphism(_, effs) =>
            if !effs.is_empty() {
              let seen_e : Map[String, Bool] = Map([])
              for eff in effs {
                if eff.trim() == "" {
                  return Err(
                    InvalidEffectRail(c.id, "declared Morphism effect must be non-empty"),
                  )
                }
                if !seen_r.contains(eff) {
                  return Err(
                    InvalidEffectRail(
                      c.id,
                      "declared Morphism effect '" +
                      eff +
                      "' is missing from Effectful rails [" +
                      join_strs(rails, ",") +
                      "]",
                    ),
                  )
                }
                seen_e.set(eff, true)
              }
              for r in rails {
                if !seen_e.contains(r) {
                  return Err(
                    InvalidEffectRail(
                      c.id,
                      "Effectful rail '" +
                      r +
                      "' does not match declared Morphism effects [" +
                      join_strs(effs, ",") +
                      "]",
                    ),
                  )
                }
              }
            }
          _ => ()
        }
      }
      Pure | Causal =>
        match c.kind {
          Morphism(_, effs) =>
            if !effs.is_empty() {
              return Err(
                InvalidEffectRail(
                  c.id,
                  c.box_class.label() +
                  " morphism cannot declare non-empty effect rails [" +
                  join_strs(effs, ",") +
                  "]",
                ),
              )
            }
          _ => ()
        }
    }

    // Confidentiality / declassification check (`SF-CAT-02`):
    // Any non-structural box with ANY Secret input and ANY Public output MUST either
    // set `declassifies == true` OR declare a checked public-only dependency in
    // `public_output_deps` for EVERY Public output port!
    let is_structural_pass = match c.kind {
      Identity | Swap => true
      _ => false
    }
    if !is_structural_pass {
      let mut has_secret_in = false
      for p in c.inputs {
        if p.visibility == Secret {
          has_secret_in = true
        }
      }
      if has_secret_in && !c.declassifies {
        let dep_map : Map[Int, Array[Int]] = Map([])
        for kv in c.public_output_deps {
          dep_map.set(kv.0, kv.1)
        }
        for out_idx = 0; out_idx < c.outputs.length(); out_idx = out_idx + 1 {
          if c.outputs[out_idx].visibility == Public {
            match dep_map.get(out_idx) {
              None => return Err(UnmarkedDeclassification(c.id))
              Some(in_indices) => {
                if in_indices.is_empty() {
                  return Err(UnmarkedDeclassification(c.id))
                }
                for in_idx in in_indices {
                  if in_idx < 0 || in_idx >= c.inputs.length() {
                    return Err(UnmarkedDeclassification(c.id))
                  }
                  if c.inputs[in_idx].visibility != Public {
                    return Err(UnmarkedDeclassification(c.id))
                  }
                }
              }
            }
          }
        }
      }
    }

    match c.kind {
      CopySpider => {
        if c.inputs.length() != 1 || c.outputs.length() != 2 {
          return Err(ArityMismatch(c.inputs.length(), c.outputs.length()))
        }
        let disc = c.inputs[0].discipline
        let mult = c.inputs[0].multiplicity
        if (disc != Cartesian && disc != Relevant) ||
          (mult != Many && mult != AtLeastOne) {
          return Err(IllegalCopy(c.id, disc))
        }
        for k = 0; k < 2; k = k + 1 {
          match check_type_expr_compat(c.id, c.inputs[0].ty, c.outputs[k].ty) {
            Err(e) => return Err(e)
            Ok(_) => ()
          }
          if c.outputs[k].discipline != disc {
            return Err(
              WireDisciplineMismatch(c.id, disc, c.outputs[k].discipline),
            )
          }
          if c.outputs[k].visibility != c.inputs[0].visibility {
            return Err(
              VisibilityMismatch(
                c.id,
                c.inputs[0].visibility,
                c.outputs[k].visibility,
              ),
            )
          }
        }
      }
      DiscardSpider => {
        if c.inputs.length() != 1 || c.outputs.length() != 0 {
          return Err(ArityMismatch(c.inputs.length(), c.outputs.length()))
        }
        let disc = c.inputs[0].discipline
        let mult = c.inputs[0].multiplicity
        if (disc != Cartesian && disc != Affine) ||
          (mult != Many && mult != AtMostOne) {
          return Err(IllegalDiscard(c.id, disc))
        }
      }
      Swap => {
        if c.inputs.length() != 2 || c.outputs.length() != 2 {
          return Err(ArityMismatch(c.inputs.length(), c.outputs.length()))
        }
        match check_type_expr_compat(c.id, c.inputs[0].ty, c.outputs[1].ty) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        match check_type_expr_compat(c.id, c.inputs[1].ty, c.outputs[0].ty) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        if c.inputs[0].discipline != c.outputs[1].discipline {
          return Err(
            WireDisciplineMismatch(c.id, c.inputs[0].discipline, c.outputs[1].discipline),
          )
        }
        if c.inputs[1].discipline != c.outputs[0].discipline {
          return Err(
            WireDisciplineMismatch(c.id, c.inputs[1].discipline, c.outputs[0].discipline),
          )
        }
        if c.inputs[0].visibility != c.outputs[1].visibility {
          return Err(
            VisibilityMismatch(c.id, c.inputs[0].visibility, c.outputs[1].visibility),
          )
        }
        if c.inputs[1].visibility != c.outputs[0].visibility {
          return Err(
            VisibilityMismatch(c.id, c.inputs[1].visibility, c.outputs[0].visibility),
          )
        }
      }
      Identity => {
        if c.inputs.length() != c.outputs.length() {
          return Err(ArityMismatch(c.inputs.length(), c.outputs.length()))
        }
        for i = 0; i < c.inputs.length(); i = i + 1 {
          match check_type_expr_compat(c.id, c.inputs[i].ty, c.outputs[i].ty) {
            Err(e) => return Err(e)
            Ok(_) => ()
          }
          if c.inputs[i].discipline != c.outputs[i].discipline {
            return Err(
              WireDisciplineMismatch(
                c.id,
                c.inputs[i].discipline,
                c.outputs[i].discipline,
              ),
            )
          }
          if c.inputs[i].visibility != c.outputs[i].visibility {
            return Err(
              VisibilityMismatch(c.id, c.inputs[i].visibility, c.outputs[i].visibility),
            )
          }
        }
      }
      Dagger(_) => {
        if !d.doctrine.has_dagger {
          return Err(
            DaggerForbiddenOnEffect(
              c.id,
              "doctrine '" + d.doctrine.label + "' does not enable has_dagger",
            ),
          )
        }
        match c.box_class {
          Effectful(_) =>
            return Err(
              DaggerForbiddenOnEffect(
                c.id,
                "Dagger is forbidden on Effectful boxes",
              ),
            )
          _ => ()
        }
        for p in c.inputs {
          if p.multiplicity == One || p.discipline == Linear || p.discipline == Effect {
            return Err(
              DaggerForbiddenOnEffect(
                c.id,
                "Dagger is forbidden on One/Linear/Effect port '" + p.name + "'",
              ),
            )
          }
        }
        for p in c.outputs {
          if p.multiplicity == One || p.discipline == Linear || p.discipline == Effect {
            return Err(
              DaggerForbiddenOnEffect(
                c.id,
                "Dagger is forbidden on One/Linear/Effect port '" + p.name + "'",
              ),
            )
          }
        }
      }
      Feedback(spec) => {
        if !d.doctrine.has_feedback {
          return Err(UnlicensedCycle([c.id]))
        }
        if spec.guard_predicate.trim() == "" || spec.init_state_expr.trim() == "" {
          return Err(
            InvalidFeedbackSpec(
              c.id,
              "Feedback requires non-empty guard_predicate and init_state_expr",
            ),
          )
        }
        if !d.doctrine.resolves_feedback_guard(
            spec.guard_predicate,
            spec.init_state_expr,
            spec.state_carrier,
          ) {
          return Err(
            InvalidFeedbackSpec(
              c.id,
              "unresolved feedback guard '" +
              spec.guard_predicate +
              "' / init '" +
              spec.init_state_expr +
              "' for state carrier " +
              spec.state_carrier.display_label(),
            ),
          )
        }
        if spec.return_input_port < 0 || spec.return_input_port >= c.inputs.length() {
          return Err(
            InvalidFeedbackSpec(
              c.id,
              "return_input_port " +
              spec.return_input_port.to_string() +
              " out of range",
            ),
          )
        }
        if spec.feedback_output_port < 0 ||
          spec.feedback_output_port >= c.outputs.length() {
          return Err(
            InvalidFeedbackSpec(
              c.id,
              "feedback_output_port " +
              spec.feedback_output_port.to_string() +
              " out of range",
            ),
          )
        }
        match
          check_type_expr_compat(
            c.id + ".return_in",
            spec.state_carrier,
            c.inputs[spec.return_input_port].ty,
          ) {
          Err(e) => return Err(InvalidFeedbackSpec(c.id, e.message()))
          Ok(_) => ()
        }
        match
          check_type_expr_compat(
            c.id + ".fb_out",
            spec.state_carrier,
            c.outputs[spec.feedback_output_port].ty,
          ) {
          Err(e) => return Err(InvalidFeedbackSpec(c.id, e.message()))
          Ok(_) => ()
        }
        for p in c.inputs {
          if p.multiplicity == One ||
            p.multiplicity == AtMostOne ||
            p.discipline == Linear ||
            p.discipline == Affine ||
            p.discipline == Effect {
            return Err(FeedbackOnOneUseWire(c.id, p.name))
          }
        }
        for p in c.outputs {
          if p.multiplicity == One ||
            p.multiplicity == AtMostOne ||
            p.discipline == Linear ||
            p.discipline == Affine ||
            p.discipline == Effect {
            return Err(FeedbackOnOneUseWire(c.id, p.name))
          }
        }
      }
      Morphism(_, _) | SubDiagram(_) => ()
    }
  }

  let seen_wires : Map[String, Bool] = Map([])
  let src_counts : Map[String, Int] = Map([])
  let snk_counts : Map[String, Int] = Map([])

  for w in d.wires {
    if seen_wires.contains(w.id) {
      return Err(DuplicateId(w.id))
    }
    seen_wires.set(w.id, true)

    let src_port : CatPort = match w.source {
      BoundaryIn(i) =>
        if i < 0 || i >= d.inputs.length() {
          return Err(PortOutOfRange("BoundaryIn", i))
        } else {
          d.inputs[i]
        }
      CellOut(cid, i) =>
        match cell_map.get(cid) {
          None => return Err(UnknownReference(cid))
          Some(c) =>
            if i < 0 || i >= c.outputs.length() {
              return Err(PortOutOfRange("CellOut:" + cid, i))
            } else {
              c.outputs[i]
            }
        }
      BoundaryOut(i) =>
        return Err(PortOutOfRange("InvalidSource:BoundaryOut", i))
      CellIn(cid, i) =>
        return Err(PortOutOfRange("InvalidSource:CellIn:" + cid, i))
    }

    let snk_port : CatPort = match w.sink {
      BoundaryOut(i) =>
        if i < 0 || i >= d.outputs.length() {
          return Err(PortOutOfRange("BoundaryOut", i))
        } else {
          d.outputs[i]
        }
      CellIn(cid, i) =>
        match cell_map.get(cid) {
          None => return Err(UnknownReference(cid))
          Some(c) =>
            if i < 0 || i >= c.inputs.length() {
              return Err(PortOutOfRange("CellIn:" + cid, i))
            } else {
              c.inputs[i]
            }
        }
      BoundaryIn(i) =>
        return Err(PortOutOfRange("InvalidSink:BoundaryIn", i))
      CellOut(cid, i) =>
        return Err(PortOutOfRange("InvalidSink:CellOut:" + cid, i))
    }

    match check_type_expr_compat(w.id, src_port.ty, w.ty) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    match check_type_expr_compat(w.id, w.ty, snk_port.ty) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    if src_port.discipline != w.discipline {
      return Err(
        WireDisciplineMismatch(w.id, src_port.discipline, w.discipline),
      )
    }
    if w.discipline != snk_port.discipline {
      return Err(
        WireDisciplineMismatch(w.id, w.discipline, snk_port.discipline),
      )
    }
    if src_port.multiplicity != snk_port.multiplicity {
      return Err(
        InvalidPortMultiplicity(w.id, src_port.discipline, snk_port.multiplicity),
      )
    }
    if src_port.visibility != w.visibility {
      return Err(VisibilityMismatch(w.id, src_port.visibility, w.visibility))
    }
    if w.visibility != snk_port.visibility {
      return Err(VisibilityMismatch(w.id, w.visibility, snk_port.visibility))
    }

    let sk = w.source.canonical_key()
    let sc = src_counts.get(sk).unwrap_or(0) + 1
    if sc > 1 {
      return Err(MultiplyBoundPort(sk))
    }
    src_counts.set(sk, sc)

    let tk = w.sink.canonical_key()
    let tc = snk_counts.get(tk).unwrap_or(0) + 1
    if tc > 1 {
      return Err(MultiplyBoundPort(tk))
    }
    snk_counts.set(tk, tc)
  }

  for i = 0; i < d.inputs.length(); i = i + 1 {
    let k = WireEnd::BoundaryIn(i).canonical_key()
    if src_counts.get(k).unwrap_or(0) == 0 {
      if d.inputs[i].discipline == Linear || d.inputs[i].multiplicity == One {
        return Err(LinearPortViolation(k, 0))
      }
      return Err(DanglingPort(k))
    }
  }
  for i = 0; i < d.outputs.length(); i = i + 1 {
    let k = WireEnd::BoundaryOut(i).canonical_key()
    if snk_counts.get(k).unwrap_or(0) == 0 {
      return Err(DanglingPort(k))
    }
  }
  for c in d.cells {
    for i = 0; i < c.inputs.length(); i = i + 1 {
      let k = WireEnd::CellIn(c.id, i).canonical_key()
      if snk_counts.get(k).unwrap_or(0) == 0 {
        return Err(DanglingPort(k))
      }
    }
    for i = 0; i < c.outputs.length(); i = i + 1 {
      let k = WireEnd::CellOut(c.id, i).canonical_key()
      if src_counts.get(k).unwrap_or(0) == 0 {
        if c.outputs[i].discipline == Linear || c.outputs[i].multiplicity == One {
          return Err(LinearPortViolation(k, 0))
        }
        return Err(DanglingPort(k))
      }
    }
  }

  let sorted_cells = sort_string_cells(d.cells)
  let sorted_wires = sort_string_wires(d.wires)
  let (layers, dag_adj) = match
    detect_cycles_and_layer(sorted_cells, sorted_wires, d.doctrine) {
    Err(e) => return Err(e)
    Ok(res) => res
  }
  let rail_schedules = match
    build_verified_state_rail_schedules(sorted_cells, dag_adj) {
    Err(e) => return Err(e)
    Ok(rs) => rs
  }

  let canonical_diagram : StringDiagram = {
    binding: d.binding,
    doctrine: d.doctrine,
    inputs: d.inputs.map(fn(p) { p.canonicalize() }),
    outputs: d.outputs.map(fn(p) { p.canonicalize() }),
    cells: sorted_cells,
    wires: sorted_wires,
  }
  let digest = compute_string_diagram_digest(
    canonical_diagram,
    canonical_diagram.cells,
    canonical_diagram.wires,
    rail_schedules,
  )
  Ok({
    diagram: canonical_diagram,
    semantic_digest: digest,
    topological_layers: layers,
    state_rail_schedules: rail_schedules,
  })
}
