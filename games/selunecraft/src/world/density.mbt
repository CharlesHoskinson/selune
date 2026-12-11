///|
/// Composable data-driven density function graphs (`SC3-A-004`).
/// Rejects cycles and unknown node kinds/references before activation, and samples
/// deterministically across `native`, `js`, and `wasm-gc`.

///|
#derive(Eq, Debug)
pub(all) enum PackError {
  InvalidJson(String)
  MissingField(String)
  InvalidField(String)
  UnknownNode(String)
  CycleDetected(String)
  EmptyBiomeTable
  EmptyStructureBiomes(String)
  UnknownItem(String)
  UnsupportedSchemaVersion(Int32)
}

///|
#derive(Eq, Debug)
pub(all) enum DensityNode {
  Constant(Double)
  Noise(Int32)
  Spline(Int32)
  Add(Int32, Int32)
  Mul(Int32, Int32)
  Clamp(Int32, Double, Double)
  YGradient(Int32, Int32)
  Cache(Int32)
}

///|
#derive(Eq, Debug)
pub(all) struct NoiseConfig {
  salt : UInt64
  cell_shift : Int32
  octaves : Int32
  is_3d : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct SplinePoint {
  location : Double
  value : Double
}

///|
#derive(Eq, Debug)
pub(all) struct SplineConfig {
  input_node : Int32
  points : Array[SplinePoint]
}

///|
pub struct DensityGraph {
  nodes : Array[DensityNode]
  node_names : Array[String]
  root : Int32
  seed : UInt64
  noises : Array[NoiseConfig]
  splines : Array[SplineConfig]
}

///|
pub fn DensityGraph::node_count(self : DensityGraph) -> Int32 {
  self.nodes.length()
}

///|
pub fn DensityGraph::with_seed(self : DensityGraph, seed : UInt64) -> DensityGraph {
  {
    nodes: self.nodes,
    node_names: self.node_names,
    root: self.root,
    seed,
    noises: self.noises,
    splines: self.splines,
  }
}

///|
/// Built-in default overworld density graph combining YGradient, Noise, Spline, Add, Mul, Clamp, and Cache.
pub fn DensityGraph::default_overworld(seed : UInt64) -> DensityGraph {
  let noises : Array[NoiseConfig] = [
    { salt: 0xD3A5170000000001UL, cell_shift: 5, octaves: 3, is_3d: false },
    { salt: 0xD3A5170000000002UL, cell_shift: 4, octaves: 2, is_3d: true },
  ]
  // Node 0: base YGradient(12, 34) -> +1 at y<=12, 0 at y=23, -1 at y>=34
  // Node 1: 2D terrain noise
  // Node 2: spline shaping terrain noise
  // Node 3: cached shaped 2D height offset
  // Node 4: 3D overhang noise
  // Node 5: constant 0.25 scale for 3D detail
  // Node 6: Mul(4, 5)
  // Node 7: Add(0, 3)
  // Node 8: Add(7, 6)
  // Node 9: Clamp(8, -2.0, 2.0)
  let splines : Array[SplineConfig] = [
    {
      input_node: 1,
      points: [
        { location: -1.0, value: -0.5 },
        { location: 0.0, value: 0.0 },
        { location: 1.0, value: 0.625 },
      ],
    },
  ]
  let nodes : Array[DensityNode] = [
    YGradient(12, 34),
    Noise(0),
    Spline(0),
    Cache(2),
    Noise(1),
    Constant(0.25),
    Mul(4, 5),
    Add(0, 3),
    Add(7, 6),
    Clamp(8, -2.0, 2.0),
  ]
  let node_names : Array[String] = [
    "base_y", "height_noise", "height_spline", "height_cache", "detail_noise",
    "detail_scale", "detail_term", "base_plus_height", "combined", "root",
  ]
  { nodes, node_names, root: 9, seed, noises, splines }
}

///|
/// Construct a flat-plane density graph solid for `y <= plane_y` and empty for `y > plane_y`.
pub fn DensityGraph::flat_plane(plane_y : Int32) -> DensityGraph {
  {
    nodes: [YGradient(plane_y, plane_y + 1)],
    node_names: ["flat_plane"],
    root: 0,
    seed: 0UL,
    noises: [],
    splines: [],
  }
}

///|
fn json_get_string(obj : Map[String, Json], key : String) -> Result[String, PackError] {
  match obj.get(key) {
    Some(String(s)) => Ok(s)
    Some(_) => Err(InvalidField(key))
    None => Err(MissingField(key))
  }
}

///|
fn json_get_number(obj : Map[String, Json], key : String) -> Result[Double, PackError] {
  match obj.get(key) {
    Some(Number(n, ..)) => Ok(n)
    Some(_) => Err(InvalidField(key))
    None => Err(MissingField(key))
  }
}

///|
fn json_get_int(obj : Map[String, Json], key : String) -> Result[Int32, PackError] {
  match json_get_number(obj, key) {
    Ok(n) => {
      let i = n.to_int()
      if i.to_double() != n {
        Err(InvalidField(key))
      } else {
        Ok(i)
      }
    }
    Err(e) => Err(e)
  }
}

///|
fn resolve_node_ref(
  ref_val : Json,
  name_to_idx : Map[String, Int32],
  total_nodes : Int32,
) -> Result[Int32, PackError] {
  match ref_val {
    String(name) =>
      match name_to_idx.get(name) {
        Some(idx) => Ok(idx)
        None => Err(UnknownNode(name))
      }
    Number(n, ..) => {
      let idx = n.to_int()
      if idx.to_double() != n || idx < 0 || idx >= total_nodes {
        Err(UnknownNode(n.to_string()))
      } else {
        Ok(idx)
      }
    }
    _ => Err(UnknownNode("invalid_node_ref"))
  }
}

///|
fn json_resolve_ref_field(
  obj : Map[String, Json],
  key : String,
  name_to_idx : Map[String, Int32],
  total_nodes : Int32,
) -> Result[Int32, PackError] {
  match obj.get(key) {
    Some(v) => resolve_node_ref(v, name_to_idx, total_nodes)
    None => Err(MissingField(key))
  }
}

///|
fn check_density_acyclic(
  nodes : Array[DensityNode],
  node_names : Array[String],
  splines : Array[SplineConfig],
) -> Result[Unit, PackError] {
  let n = nodes.length()
  // 0 = unvisited, 1 = visiting (on stack), 2 = done
  let state = FixedArray::make(n, 0)
  fn dfs(u : Int32) -> Result[Unit, PackError] {
    if state[u] == 1 {
      return Err(CycleDetected(node_names[u]))
    }
    if state[u] == 2 {
      return Ok(())
    }
    state[u] = 1
    match nodes[u] {
      Constant(_) | Noise(_) | YGradient(_, _) => ()
      Cache(c) | Clamp(c, _, _) =>
        match dfs(c) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      Add(a, b) | Mul(a, b) => {
        match dfs(a) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
        match dfs(b) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
      Spline(si) => {
        let inp = splines[si].input_node
        match dfs(inp) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
    }
    state[u] = 2
    Ok(())
  }
  for i in 0..<n {
    if state[i] == 0 {
      match dfs(i) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
  }
  Ok(())
}

///|
/// Parse and validate a density graph from JSON.
/// Rejects unknown node kinds, unknown node references, and cycles before activation.
pub fn DensityGraph::from_json(j : Json) -> Result[DensityGraph, PackError] {
  let root_obj = match j {
    Object(o) => o
    _ => return Err(InvalidJson("density graph must be a JSON object"))
  }
  let seed : UInt64 = match root_obj.get("seed") {
    Some(Number(n, ..)) => n.to_int64().reinterpret_as_uint64()
    Some(_) => return Err(InvalidField("seed"))
    None => 0UL
  }
  let raw_nodes : Array[(String, Map[String, Json])] = []
  let name_to_idx : Map[String, Int32] = Map([])
  match root_obj.get("nodes") {
    Some(Object(nmap)) =>
      for k, v in nmap {
        match v {
          Object(nobj) => {
            name_to_idx[k] = raw_nodes.length()
            raw_nodes.push((k, nobj))
          }
          _ => return Err(InvalidField("nodes." + k))
        }
      }
    Some(Array(narr)) =>
      for i in 0..<narr.length() {
        match narr[i] {
          Object(nobj) => {
            let name = match nobj.get("name") {
              Some(String(s)) => s
              None => "node_" + i.to_string()
              Some(_) => return Err(InvalidField("nodes[" + i.to_string() + "].name"))
            }
            if name_to_idx.contains(name) {
              return Err(InvalidField("duplicate node name: " + name))
            }
            name_to_idx[name] = raw_nodes.length()
            raw_nodes.push((name, nobj))
          }
          _ => return Err(InvalidField("nodes[" + i.to_string() + "]"))
        }
      }
    Some(_) => return Err(InvalidField("nodes"))
    None => return Err(MissingField("nodes"))
  }
  if raw_nodes.is_empty() {
    return Err(InvalidField("nodes must not be empty"))
  }
  let total = raw_nodes.length()
  let root_idx = match json_resolve_ref_field(root_obj, "root", name_to_idx, total) {
    Ok(idx) => idx
    Err(e) => return Err(e)
  }
  let nodes : Array[DensityNode] = []
  let node_names : Array[String] = []
  let noises : Array[NoiseConfig] = []
  let splines : Array[SplineConfig] = []
  for i in 0..<total {
    let (name, nobj) = raw_nodes[i]
    node_names.push(name)
    let kind = match json_get_string(nobj, "kind") {
      Ok(k) => k
      Err(e) => return Err(e)
    }
    let node : DensityNode = match kind {
      "constant" => {
        let v = match json_get_number(nobj, "value") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        Constant(v)
      }
      "noise" => {
        let salt_i = match nobj.get("salt") {
          Some(Number(n, ..)) => n.to_int64().reinterpret_as_uint64()
          None => (i + 1).to_uint64() * 0x9E3779B97F4A7C15UL
          Some(_) => return Err(InvalidField(name + ".salt"))
        }
        let cell_shift = match nobj.get("cell_shift") {
          Some(Number(n, ..)) => clamp_i32(n.to_int(), 1, 10)
          None => 5
          Some(_) => return Err(InvalidField(name + ".cell_shift"))
        }
        let octaves = match nobj.get("octaves") {
          Some(Number(n, ..)) => clamp_i32(n.to_int(), 1, 6)
          None => 2
          Some(_) => return Err(InvalidField(name + ".octaves"))
        }
        let is_3d = match nobj.get("is_3d") {
          Some(True) => true
          Some(False) => false
          None => true
          Some(_) => return Err(InvalidField(name + ".is_3d"))
        }
        let cfg_idx = noises.length()
        noises.push({ salt: salt_i, cell_shift, octaves, is_3d })
        Noise(cfg_idx)
      }
      "spline" => {
        let inp = match json_resolve_ref_field(nobj, "input", name_to_idx, total) {
          Ok(idx) => idx
          Err(e) => return Err(e)
        }
        let pts : Array[SplinePoint] = []
        match nobj.get("points") {
          Some(Array(parr)) => {
            if parr.length() < 2 {
              return Err(InvalidField(name + ".points"))
            }
            for p in parr {
              match p {
                Object(pobj) => {
                  let loc = match json_get_number(pobj, "location") {
                    Ok(v) => v
                    Err(e) => return Err(e)
                  }
                  let val = match json_get_number(pobj, "value") {
                    Ok(v) => v
                    Err(e) => return Err(e)
                  }
                  pts.push({ location: loc, value: val })
                }
                _ => return Err(InvalidField(name + ".points"))
              }
            }
          }
          Some(_) => return Err(InvalidField(name + ".points"))
          None => return Err(MissingField(name + ".points"))
        }
        let sp_idx = splines.length()
        splines.push({ input_node: inp, points: pts })
        Spline(sp_idx)
      }
      "add" => {
        let a = match json_resolve_ref_field(nobj, "a", name_to_idx, total) {
          Ok(idx) => idx
          Err(e) => return Err(e)
        }
        let b = match json_resolve_ref_field(nobj, "b", name_to_idx, total) {
          Ok(idx) => idx
          Err(e) => return Err(e)
        }
        Add(a, b)
      }
      "mul" => {
        let a = match json_resolve_ref_field(nobj, "a", name_to_idx, total) {
          Ok(idx) => idx
          Err(e) => return Err(e)
        }
        let b = match json_resolve_ref_field(nobj, "b", name_to_idx, total) {
          Ok(idx) => idx
          Err(e) => return Err(e)
        }
        Mul(a, b)
      }
      "clamp" => {
        let inp = match json_resolve_ref_field(nobj, "input", name_to_idx, total) {
          Ok(idx) => idx
          Err(e) => return Err(e)
        }
        let lo = match json_get_number(nobj, "min") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let hi = match json_get_number(nobj, "max") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if lo > hi {
          return Err(InvalidField(name + ".min>max"))
        }
        Clamp(inp, lo, hi)
      }
      "y_gradient" => {
        let from_y = match json_get_int(nobj, "from_y") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let to_y = match json_get_int(nobj, "to_y") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        YGradient(from_y, to_y)
      }
      "cache" => {
        let inp = match json_resolve_ref_field(nobj, "input", name_to_idx, total) {
          Ok(idx) => idx
          Err(e) => return Err(e)
        }
        Cache(inp)
      }
      _ => return Err(UnknownNode(name + ":" + kind))
    }
    nodes.push(node)
  }
  match check_density_acyclic(nodes, node_names, splines) {
    Ok(_) => Ok({ nodes, node_names, root: root_idx, seed, noises, splines })
    Err(e) => Err(e)
  }
}

///|
fn eval_spline(pts : Array[SplinePoint], x : Double) -> Double {
  let n = pts.length()
  if n == 0 {
    return 0.0
  }
  if x <= pts[0].location {
    return pts[0].value
  }
  if x >= pts[n - 1].location {
    return pts[n - 1].value
  }
  for i in 0..<(n - 1) {
    let p0 = pts[i]
    let p1 = pts[i + 1]
    if x >= p0.location && x <= p1.location {
      let span = p1.location - p0.location
      if span == 0.0 {
        return p0.value
      }
      let t = (x - p0.location) / span
      return p0.value + (p1.value - p0.value) * t
    }
  }
  pts[n - 1].value
}

///|
fn eval_density_node(
  graph : DensityGraph,
  idx : Int32,
  x : Int64,
  y : Int32,
  z : Int64,
  cache_vals : FixedArray[Double],
  cache_valid : FixedArray[Bool],
) -> Double {
  if cache_valid[idx] {
    return cache_vals[idx]
  }
  let res = match graph.nodes[idx] {
    Constant(v) => v
    Noise(ci) => {
      let cfg = graph.noises[ci]
      let n_int = if cfg.is_3d {
        fixed_fbm_3d(
          graph.seed ^ cfg.salt,
          x,
          y.to_int64(),
          z,
          cfg.cell_shift,
          cfg.octaves,
        )
      } else {
        fixed_fbm_2d(
          graph.seed ^ cfg.salt,
          x,
          z,
          cfg.cell_shift,
          cfg.octaves,
        )
      }
      // Quantize by power-of-2 denominator (16384.0) so every noise value is an exact
      // binary IEEE-754 float across native, js, and wasm-gc.
      let q = (n_int * 16384) / 10000
      q.to_double() / 16384.0
    }
    Spline(si) => {
      let sp = graph.splines[si]
      let inp = eval_density_node(
        graph,
        sp.input_node,
        x,
        y,
        z,
        cache_vals,
        cache_valid,
      )
      eval_spline(sp.points, inp)
    }
    Add(a, b) => {
      let va = eval_density_node(graph, a, x, y, z, cache_vals, cache_valid)
      let vb = eval_density_node(graph, b, x, y, z, cache_vals, cache_valid)
      va + vb
    }
    Mul(a, b) => {
      let va = eval_density_node(graph, a, x, y, z, cache_vals, cache_valid)
      let vb = eval_density_node(graph, b, x, y, z, cache_vals, cache_valid)
      va * vb
    }
    Clamp(c, lo, hi) => {
      let vc = eval_density_node(graph, c, x, y, z, cache_vals, cache_valid)
      if vc < lo {
        lo
      } else if vc > hi {
        hi
      } else {
        vc
      }
    }
    YGradient(from_y, to_y) =>
      if from_y == to_y {
        if y <= from_y {
          1.0
        } else {
          -1.0
        }
      } else if from_y < to_y {
        if y <= from_y {
          1.0
        } else if y >= to_y {
          -1.0
        } else {
          1.0 - 2.0 * (y - from_y).to_double() / (to_y - from_y).to_double()
        }
      } else if y >= from_y {
        1.0
      } else if y <= to_y {
        -1.0
      } else {
        1.0 - 2.0 * (from_y - y).to_double() / (from_y - to_y).to_double()
      }
    Cache(c) =>
      eval_density_node(graph, c, x, y, z, cache_vals, cache_valid)
  }
  cache_vals[idx] = res
  cache_valid[idx] = true
  res
}

///|
/// Evaluate the density graph at 3D world coordinates `(x, y, z)`.
/// Positive density (`> 0.0`) indicates solid terrain; `<= 0.0` indicates empty air.
pub fn DensityGraph::sample(
  self : DensityGraph,
  x : Int64,
  y : Int32,
  z : Int64,
) -> Double {
  let n = self.nodes.length()
  let cache_vals = FixedArray::make(n, 0.0)
  let cache_valid = FixedArray::make(n, false)
  eval_density_node(self, self.root, x, y, z, cache_vals, cache_valid)
}

///|
fn DensityGraph::sample_with_scratch(
  self : DensityGraph,
  x : Int64,
  y : Int32,
  z : Int64,
  cache_vals : FixedArray[Double],
  cache_valid : FixedArray[Bool],
) -> Double {
  let n = self.nodes.length()
  for i in 0..<n {
    cache_valid[i] = false
  }
  eval_density_node(self, self.root, x, y, z, cache_vals, cache_valid)
}
