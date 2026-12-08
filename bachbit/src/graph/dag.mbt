///|
/// Unique node index inside an `AudioGraphBuilder`.
#derive(Debug, Eq, Compare, Hash)
pub(all) struct NodeId(Int32)

///|
/// Stable logical key identifying stateful DSP nodes across live graph swaps.
#derive(Debug, Eq, Compare, Hash)
pub(all) struct NodeKey(UInt64)

///|
/// Directed edge semantics in the audio graph.
#derive(Debug, Eq)
pub(all) enum EdgeKind {
  Direct
  Feedback(delay_frames~ : Int32)
}

///|
/// Runtime signal activity state for silence/constant short-circuiting.
#derive(Debug, Eq)
pub(all) enum BufferState {
  Silent
  Constant(Double)
  Active
}

///|
/// Typed errors raised by graph validation, compilation, and RT ring/pool setup.
#derive(Debug, Eq)
pub(all) suberror GraphError {
  ZeroDelayCycle
  UnknownNode
  InvalidBuffer
}

///|
/// Specification of one processing node in an arbitrary audio graph.
#derive(Debug, Eq)
pub(all) struct NodeSpec {
  id : NodeId
  key : NodeKey
  name : String
  inputs : Int32
  outputs : Int32
  latency_frames : Int32
  supports_in_place : Bool
}

///|
/// Specification of one directed edge between node ports.
#derive(Debug, Eq)
pub(all) struct EdgeSpec {
  src_node : NodeId
  src_port : Int32
  dst_node : NodeId
  dst_port : Int32
  kind : EdgeKind
}

///|
/// Inserted fan-in summing instruction mixing multiple producer buffers into one input buffer.
#derive(Debug, Eq)
pub(all) struct SumOp {
  inputs : Array[Int32]
  output : Int32
}

///|
/// Explicit positive-delay feedback edge lowered to pre-read / post-write ring tap metadata.
#derive(Debug, Eq)
pub(all) struct FeedbackTap {
  edge_index : Int32
  src_node : NodeId
  src_port : Int32
  dst_node : NodeId
  dst_port : Int32
  src_buf : Int32
  dst_buf : Int32
  delay_frames : Int32
}

///|
/// Liveness interval and assigned physical planar buffer color for one virtual signal buffer.
#derive(Debug, Eq)
pub(all) struct LiveInterval {
  virtual_id : Int32
  color : Int32
  def_rank : Int32
  last_use_rank : Int32
  owner_node : NodeId
  is_output : Bool
}

///|
/// Single topologically scheduled DSP execution step with colored buffers and PDC metadata.
#derive(Debug, Eq)
pub(all) struct ScheduledNode {
  node_id : NodeId
  key : NodeKey
  name : String
  topo_rank : Int32
  in_buffers : Array[Int32]
  in_clear_mask : Array[Bool]
  out_buffers : Array[Int32]
  sum_ops : Array[SumOp]
  pdc_delay_frames : Int32
  in_place : Bool
}

///|
/// Immutable compiled audio graph schedule with preallocated planar scratch arena.
pub struct CompiledSchedule {
  priv steps : Array[ScheduledNode]
  priv feedback_taps : Array[FeedbackTap]
  priv num_buffers : Int32
  priv block_frames : Int32
  priv intervals : Array[LiveInterval]
  priv arena : FixedArray[Double]
  priv buf_states : FixedArray[BufferState]
  priv version : Int64
}

///|
pub fn CompiledSchedule::steps(self : CompiledSchedule) -> Array[ScheduledNode] {
  self.steps
}

///|
pub fn CompiledSchedule::feedback_taps(
  self : CompiledSchedule,
) -> Array[FeedbackTap] {
  self.feedback_taps
}

///|
pub fn CompiledSchedule::num_buffers(self : CompiledSchedule) -> Int32 {
  self.num_buffers
}

///|
pub fn CompiledSchedule::block_frames(self : CompiledSchedule) -> Int32 {
  self.block_frames
}

///|
pub fn CompiledSchedule::intervals(
  self : CompiledSchedule,
) -> Array[LiveInterval] {
  self.intervals
}

///|
pub fn CompiledSchedule::version(self : CompiledSchedule) -> Int64 {
  self.version
}

///|
pub fn CompiledSchedule::arena_len(self : CompiledSchedule) -> Int32 {
  self.arena.length()
}

///|
pub fn CompiledSchedule::buffer_state(
  self : CompiledSchedule,
  buf_idx : Int32,
) -> BufferState raise GraphError {
  guard buf_idx >= 0 && buf_idx < self.num_buffers else {
    raise GraphError::InvalidBuffer
  }
  self.buf_states[buf_idx]
}

///|
pub fn CompiledSchedule::set_buffer_state(
  self : CompiledSchedule,
  buf_idx : Int32,
  state : BufferState,
) -> Unit raise GraphError {
  guard buf_idx >= 0 && buf_idx < self.num_buffers else {
    raise GraphError::InvalidBuffer
  }
  self.buf_states[buf_idx] = state
}

///|
/// Compute planar sample offset inside `arena` for buffer `buf_idx`.
pub fn CompiledSchedule::buffer_offset(
  self : CompiledSchedule,
  buf_idx : Int32,
) -> Int32 raise GraphError {
  guard buf_idx >= 0 && buf_idx < self.num_buffers else {
    raise GraphError::InvalidBuffer
  }
  buf_idx * self.block_frames
}

///|
/// Zero `frames` samples of planar buffer `buf_idx` and mark it `Silent`.
pub fn CompiledSchedule::clear_buffer(
  self : CompiledSchedule,
  buf_idx : Int32,
  frames : Int32,
) -> Unit raise GraphError {
  guard buf_idx >= 0 &&
    buf_idx < self.num_buffers &&
    frames >= 0 &&
    frames <= self.block_frames else {
    raise GraphError::InvalidBuffer
  }
  let base = buf_idx * self.block_frames
  for i in 0..<frames {
    self.arena[base + i] = 0.0
  }
  self.buf_states[buf_idx] = BufferState::Silent
}

///|
/// Write one sample into planar buffer `buf_idx` at `frame`.
pub fn CompiledSchedule::write_sample(
  self : CompiledSchedule,
  buf_idx : Int32,
  frame : Int32,
  value : Double,
) -> Unit raise GraphError {
  guard buf_idx >= 0 &&
    buf_idx < self.num_buffers &&
    frame >= 0 &&
    frame < self.block_frames else {
    raise GraphError::InvalidBuffer
  }
  self.arena[buf_idx * self.block_frames + frame] = value
  self.buf_states[buf_idx] = BufferState::Active
}

///|
/// Read one sample from planar buffer `buf_idx` at `frame`.
pub fn CompiledSchedule::read_sample(
  self : CompiledSchedule,
  buf_idx : Int32,
  frame : Int32,
) -> Double raise GraphError {
  guard buf_idx >= 0 &&
    buf_idx < self.num_buffers &&
    frame >= 0 &&
    frame < self.block_frames else {
    raise GraphError::InvalidBuffer
  }
  self.arena[buf_idx * self.block_frames + frame]
}

///|
/// Execute all fan-in `SumOp`s for `step` over `frames` planar samples (zero allocation).
pub fn CompiledSchedule::execute_sum_ops(
  self : CompiledSchedule,
  step : ScheduledNode,
  frames : Int32,
) -> Unit raise GraphError {
  guard frames >= 0 && frames <= self.block_frames else {
    raise GraphError::InvalidBuffer
  }
  for op in step.sum_ops {
    guard op.output >= 0 && op.output < self.num_buffers else {
      raise GraphError::InvalidBuffer
    }
    let out_base = op.output * self.block_frames
    for i in 0..<frames {
      self.arena[out_base + i] = 0.0
    }
    let mut all_silent = true
    for in_buf in op.inputs {
      guard in_buf >= 0 && in_buf < self.num_buffers else {
        raise GraphError::InvalidBuffer
      }
      if self.buf_states[in_buf] != BufferState::Silent {
        all_silent = false
        let in_base = in_buf * self.block_frames
        for i in 0..<frames {
          self.arena[out_base + i] = self.arena[out_base + i] +
            self.arena[in_base + i]
        }
      }
    }
    self.buf_states[op.output] = if all_silent {
      BufferState::Silent
    } else {
      BufferState::Active
    }
  }
}

///|
/// Independent soundness audit verifying that no live producer buffer aliases a concurrent buffer.
pub fn CompiledSchedule::verify_non_aliasing(self : CompiledSchedule) -> Bool {
  // 1. All buffer indices must be in [0, num_buffers).
  for step in self.steps {
    for b in step.in_buffers {
      if b < 0 || b >= self.num_buffers {
        return false
      }
    }
    for b in step.out_buffers {
      if b < 0 || b >= self.num_buffers {
        return false
      }
    }
    // 2. Output ports of the same step must be pairwise distinct.
    let out_len = step.out_buffers.length()
    for i in 0..<out_len {
      for j in (i + 1)..<out_len {
        if step.out_buffers[i] == step.out_buffers[j] {
          return false
        }
      }
    }
    // 3. SumOp output cannot alias any of its own inputs.
    for op in step.sum_ops {
      if op.output < 0 || op.output >= self.num_buffers {
        return false
      }
      for in_b in op.inputs {
        if in_b < 0 || in_b >= self.num_buffers || in_b == op.output {
          return false
        }
      }
    }
    // 4. For non-in-place nodes, no output buffer may alias any input buffer.
    if !step.in_place {
      for ob in step.out_buffers {
        for ib in step.in_buffers {
          if ob == ib {
            return false
          }
        }
      }
    }
  }
  // 5. Interval non-interference check: no two distinct virtual buffers sharing a color
  //    may have strictly overlapping lifetimes, nor share a boundary unless coalesced in-place.
  let iv_len = self.intervals.length()
  for i in 0..<iv_len {
    let a = self.intervals[i]
    if a.color < 0 || a.color >= self.num_buffers {
      return false
    }
    for j in (i + 1)..<iv_len {
      let b = self.intervals[j]
      if a.color != b.color {
        continue
      }
      // Strictly disjoint lifetimes are always safe.
      if a.last_use_rank < b.def_rank || b.last_use_rank < a.def_rank {
        continue
      }
      // Touching at a single rank r is allowed ONLY if one ends at r, the other begins at r,
      // and step r is marked in-place.
      let touch_a_then_b = a.last_use_rank == b.def_rank &&
        a.def_rank < b.def_rank
      let touch_b_then_a = b.last_use_rank == a.def_rank &&
        b.def_rank < a.def_rank
      if touch_a_then_b {
        let r = b.def_rank
        if r < 0 || r >= self.steps.length() || !self.steps[r].in_place {
          return false
        }
      } else if touch_b_then_a {
        let r = a.def_rank
        if r < 0 || r >= self.steps.length() || !self.steps[r].in_place {
          return false
        }
      } else {
        return false
      }
    }
  }
  true
}

///|
/// Independent soundness audit verifying every Direct edge respects topological rank ordering.
pub fn CompiledSchedule::verify_topological_order(
  self : CompiledSchedule,
  edges : Array[EdgeSpec],
) -> Bool {
  let rank_by_node : Map[NodeId, Int32] = Map([])
  for idx in 0..<self.steps.length() {
    let step = self.steps[idx]
    if step.topo_rank != idx {
      return false
    }
    rank_by_node[step.node_id] = idx
  }
  for e in edges {
    match e.kind {
      EdgeKind::Direct =>
        match (rank_by_node.get(e.src_node), rank_by_node.get(e.dst_node)) {
          (Some(sr), Some(dr)) => if sr >= dr { return false }
          _ => return false
        }
      EdgeKind::Feedback(delay_frames~) => if delay_frames <= 0 { return false }
    }
  }
  true
}

///|
/// Builder for arbitrary DSP audio graphs supporting explicit feedback edges and compilation.
pub struct AudioGraphBuilder {
  priv nodes : Array[NodeSpec]
  priv edges : Array[EdgeSpec]
}

///|
pub fn AudioGraphBuilder::new() -> AudioGraphBuilder {
  { nodes: [], edges: [] }
}

///|
pub fn AudioGraphBuilder::node_count(self : AudioGraphBuilder) -> Int32 {
  self.nodes.length()
}

///|
pub fn AudioGraphBuilder::edge_count(self : AudioGraphBuilder) -> Int32 {
  self.edges.length()
}

///|
pub fn AudioGraphBuilder::edges(self : AudioGraphBuilder) -> Array[EdgeSpec] {
  self.edges.copy()
}

///|
pub fn AudioGraphBuilder::add_node(
  self : AudioGraphBuilder,
  key~ : NodeKey,
  name~ : String,
  inputs~ : Int32,
  outputs~ : Int32,
  latency_frames? : Int32 = 0,
  supports_in_place? : Bool = false,
) -> NodeId raise GraphError {
  guard inputs >= 0 && outputs >= 0 && latency_frames >= 0 else {
    raise GraphError::InvalidBuffer
  }
  let id = NodeId(self.nodes.length())
  let effective_in_place = supports_in_place && inputs > 0 && outputs > 0
  self.nodes.push({
    id,
    key,
    name,
    inputs,
    outputs,
    latency_frames,
    supports_in_place: effective_in_place,
  })
  id
}

///|
pub fn AudioGraphBuilder::connect(
  self : AudioGraphBuilder,
  src_node~ : NodeId,
  src_port~ : Int32,
  dst_node~ : NodeId,
  dst_port~ : Int32,
  kind? : EdgeKind = EdgeKind::Direct,
) -> Unit raise GraphError {
  let n = self.nodes.length()
  guard src_node.0 >= 0 && src_node.0 < n && dst_node.0 >= 0 && dst_node.0 < n else {
    raise GraphError::UnknownNode
  }
  let s_spec = self.nodes[src_node.0]
  let d_spec = self.nodes[dst_node.0]
  guard src_port >= 0 &&
    src_port < s_spec.outputs &&
    dst_port >= 0 &&
    dst_port < d_spec.inputs else {
    raise GraphError::InvalidBuffer
  }
  match kind {
    EdgeKind::Feedback(delay_frames~) =>
      if delay_frames <= 0 {
        raise GraphError::ZeroDelayCycle
      }
    EdgeKind::Direct => ()
  }
  self.edges.push({ src_node, src_port, dst_node, dst_port, kind })
}

///|
priv struct VirtualBuf {
  id : Int32
  def_rank : Int32
  mut last_use_rank : Int32
  owner_node : NodeId
  is_output : Bool
  mut coalesce_from : Int32
}

///|
/// Compile the arbitrary graph into a topologically sorted, liveness-colored `CompiledSchedule`.
pub fn AudioGraphBuilder::compile(
  self : AudioGraphBuilder,
  block_frames? : Int32 = 64,
  version? : Int64 = 1L,
) -> CompiledSchedule raise GraphError {
  guard block_frames > 0 && block_frames <= 4096 else {
    raise GraphError::InvalidBuffer
  }
  let n = self.nodes.length()
  // Validate every edge and build Direct adjacency lists + in-degrees.
  let out_direct : Array[Array[Int32]] = Array::makei(n, _ => [])
  let in_degree : FixedArray[Int32] = FixedArray::make(n, 0)
  for e in self.edges {
    guard e.src_node.0 >= 0 &&
      e.src_node.0 < n &&
      e.dst_node.0 >= 0 &&
      e.dst_node.0 < n else {
      raise GraphError::UnknownNode
    }
    match e.kind {
      EdgeKind::Direct => {
        out_direct[e.src_node.0].push(e.dst_node.0)
        in_degree[e.dst_node.0] = in_degree[e.dst_node.0] + 1
      }
      EdgeKind::Feedback(delay_frames~) =>
        if delay_frames <= 0 {
          raise GraphError::ZeroDelayCycle
        }
    }
  }
  // Kahn's BFS topological sort over Direct edges.
  let queue : FixedArray[Int32] = FixedArray::make(n, 0)
  let mut q_head = 0
  let mut q_tail = 0
  for u in 0..<n {
    if in_degree[u] == 0 {
      queue[q_tail] = u
      q_tail = q_tail + 1
    }
  }
  let order : Array[Int32] = []
  let rank_of : FixedArray[Int32] = FixedArray::make(n, -1)
  while q_head < q_tail {
    let u = queue[q_head]
    q_head = q_head + 1
    rank_of[u] = order.length()
    order.push(u)
    for v in out_direct[u] {
      in_degree[v] = in_degree[v] - 1
      if in_degree[v] == 0 {
        queue[q_tail] = v
        q_tail = q_tail + 1
      }
    }
  }
  if order.length() != n {
    raise GraphError::ZeroDelayCycle
  }
  // Longest-path latency propagation for Automatic Delay Compensation (PDC).
  let arrival_latency : FixedArray[Int32] = FixedArray::make(n, 0)
  let pdc_delay : FixedArray[Int32] = FixedArray::make(n, 0)
  for u in order {
    let u_finish = arrival_latency[u] + self.nodes[u].latency_frames
    for v in out_direct[u] {
      if u_finish > arrival_latency[v] {
        arrival_latency[v] = u_finish
      }
    }
  }
  let mut max_graph_latency = 0
  for u in 0..<n {
    let fin = arrival_latency[u] + self.nodes[u].latency_frames
    if fin > max_graph_latency {
      max_graph_latency = fin
    }
  }
  for u in 0..<n {
    if out_direct[u].is_empty() {
      pdc_delay[u] = max_graph_latency -
        (arrival_latency[u] + self.nodes[u].latency_frames)
    } else {
      let mut min_child_arrival = max_graph_latency
      for v in out_direct[u] {
        if arrival_latency[v] < min_child_arrival {
          min_child_arrival = arrival_latency[v]
        }
      }
      let slack = min_child_arrival -
        (arrival_latency[u] + self.nodes[u].latency_frames)
      pdc_delay[u] = if slack > 0 { slack } else { 0 }
    }
  }
  // Phase 1: Assign virtual buffers and compute exact liveness intervals [def_rank, last_use_rank].
  let vbufs : Array[VirtualBuf] = []
  let out_vbuf : Array[Array[Int32]] = Array::makei(n, u => {
    Array::make(self.nodes[u].outputs, -1)
  })
  // Create output virtual buffers in topological order.
  for rank in 0..<n {
    let u = order[rank]
    let spec = self.nodes[u]
    for p in 0..<spec.outputs {
      let vb_id = vbufs.length()
      vbufs.push({
        id: vb_id,
        def_rank: rank,
        last_use_rank: rank,
        owner_node: spec.id,
        is_output: true,
        coalesce_from: -1,
      })
      out_vbuf[u][p] = vb_id
    }
  }
  // Count direct consumers per virtual buffer so we know single-reader in-place candidates.
  let reader_count : FixedArray[Int32] = FixedArray::make(vbufs.length(), 0)
  for e in self.edges {
    match e.kind {
      EdgeKind::Direct => {
        let vb = out_vbuf[e.src_node.0][e.src_port]
        let dst_rank = rank_of[e.dst_node.0]
        if dst_rank > vbufs[vb].last_use_rank {
          vbufs[vb].last_use_rank = dst_rank
        }
        reader_count[vb] = reader_count[vb] + 1
      }
      EdgeKind::Feedback(_) => {
        // Feedback tap copies out of src's buffer right after src executes (at def_rank).
        let vb = out_vbuf[e.src_node.0][e.src_port]
        reader_count[vb] = reader_count[vb] + 1
      }
    }
  }
  // Per-step virtual input buffers, clear masks, sum ops, and feedback taps.
  let step_in_vbufs : Array[Array[Int32]] = Array::makei(n, _ => [])
  let step_clear_masks : Array[Array[Bool]] = Array::makei(n, _ => [])
  let step_sum_vops : Array[Array[(Array[Int32], Int32)]] = Array::makei(n, _ => {
    []
  })
  let step_in_place_active : FixedArray[Bool] = FixedArray::make(n, false)
  let raw_feedback_taps : Array[(Int32, EdgeSpec, Int32, Int32)] = []
  for rank in 0..<n {
    let u = order[rank]
    let spec = self.nodes[u]
    let in_vbs : Array[Int32] = []
    let clears : Array[Bool] = []
    let sum_vops : Array[(Array[Int32], Int32)] = []
    let mut all_ports_can_in_place = spec.supports_in_place &&
      spec.inputs == spec.outputs
    for port in 0..<spec.inputs {
      let incoming_direct : Array[Int32] = []
      let incoming_fb_edges : Array[(Int32, EdgeSpec)] = []
      for ei in 0..<self.edges.length() {
        let e = self.edges[ei]
        if e.dst_node.0 == u && e.dst_port == port {
          match e.kind {
            EdgeKind::Direct =>
              incoming_direct.push(out_vbuf[e.src_node.0][e.src_port])
            EdgeKind::Feedback(_) => incoming_fb_edges.push((ei, e))
          }
        }
      }
      let total_in = incoming_direct.length() + incoming_fb_edges.length()
      if total_in == 0 {
        let vb_id = vbufs.length()
        vbufs.push({
          id: vb_id,
          def_rank: rank,
          last_use_rank: rank,
          owner_node: spec.id,
          is_output: false,
          coalesce_from: -1,
        })
        in_vbs.push(vb_id)
        clears.push(true)
        all_ports_can_in_place = false
      } else if total_in == 1 && incoming_direct.length() == 1 {
        let src_vb = incoming_direct[0]
        in_vbs.push(src_vb)
        clears.push(false)
        if !(reader_count[src_vb] == 1 && vbufs[src_vb].last_use_rank == rank) {
          all_ports_can_in_place = false
        }
      } else if total_in == 1 && incoming_fb_edges.length() == 1 {
        let (ei, e) = incoming_fb_edges[0]
        let fb_in_vb = vbufs.length()
        vbufs.push({
          id: fb_in_vb,
          def_rank: rank,
          last_use_rank: rank,
          owner_node: spec.id,
          is_output: false,
          coalesce_from: -1,
        })
        raw_feedback_taps.push(
          (ei, e, out_vbuf[e.src_node.0][e.src_port], fb_in_vb),
        )
        in_vbs.push(fb_in_vb)
        clears.push(false)
        all_ports_can_in_place = false
      } else {
        // Fan-in > 1: build explicit SumOp over all direct + feedback inputs.
        let sum_inputs : Array[Int32] = []
        for vb in incoming_direct {
          sum_inputs.push(vb)
        }
        for pair in incoming_fb_edges {
          let (ei, e) = pair
          let fb_in_vb = vbufs.length()
          vbufs.push({
            id: fb_in_vb,
            def_rank: rank,
            last_use_rank: rank,
            owner_node: spec.id,
            is_output: false,
            coalesce_from: -1,
          })
          raw_feedback_taps.push(
            (ei, e, out_vbuf[e.src_node.0][e.src_port], fb_in_vb),
          )
          sum_inputs.push(fb_in_vb)
        }
        let sum_out_vb = vbufs.length()
        vbufs.push({
          id: sum_out_vb,
          def_rank: rank,
          last_use_rank: rank,
          owner_node: spec.id,
          is_output: false,
          coalesce_from: -1,
        })
        sum_vops.push((sum_inputs, sum_out_vb))
        in_vbs.push(sum_out_vb)
        clears.push(false)
        all_ports_can_in_place = false
      }
    }
    // Check that all in-place input virtual buffers are pairwise distinct before enabling in-place.
    if all_ports_can_in_place {
      for i in 0..<in_vbs.length() {
        for j in (i + 1)..<in_vbs.length() {
          if in_vbs[i] == in_vbs[j] {
            all_ports_can_in_place = false
          }
        }
      }
    }
    if all_ports_can_in_place {
      step_in_place_active[rank] = true
      for port in 0..<spec.outputs {
        let out_vb = out_vbuf[u][port]
        vbufs[out_vb].coalesce_from = in_vbs[port]
      }
    }
    step_in_vbufs[rank] = in_vbs
    step_clear_masks[rank] = clears
    step_sum_vops[rank] = sum_vops
  }
  // Phase 2: Build explicit interference graph over virtual buffers and run greedy graph coloring.
  let num_vb = vbufs.length()
  let adj : Array[Array[Int32]] = Array::makei(num_vb, _ => [])
  for i in 0..<num_vb {
    let a = vbufs[i]
    for j in (i + 1)..<num_vb {
      let b = vbufs[j]
      if a.last_use_rank < b.def_rank || b.last_use_rank < a.def_rank {
        continue
      }
      // Coalesced in-place pair shares the exact same physical buffer by design.
      if b.coalesce_from == a.id || a.coalesce_from == b.id {
        continue
      }
      adj[i].push(j)
      adj[j].push(i)
    }
  }
  // Sort virtual buffers by (def_rank, is_output ? 1 : 0, id) for optimal greedy interval coloring.
  let vb_order : Array[Int32] = Array::makei(num_vb, i => i)
  vb_order.sort_by((i, j) => {
    let a = vbufs[i]
    let b = vbufs[j]
    if a.def_rank != b.def_rank {
      a.def_rank.compare(b.def_rank)
    } else if a.is_output != b.is_output {
      if a.is_output {
        1
      } else {
        -1
      }
    } else {
      a.id.compare(b.id)
    }
  })
  let colors : FixedArray[Int32] = FixedArray::make(num_vb, -1)
  let mut num_colors = 0
  let used_mark : FixedArray[Int32] = FixedArray::make(num_vb + 1, -1)
  for idx in 0..<num_vb {
    let v = vb_order[idx]
    let vb = vbufs[v]
    if vb.coalesce_from >= 0 && colors[vb.coalesce_from] >= 0 {
      let preferred = colors[vb.coalesce_from]
      let mut conflict = false
      for nb in adj[v] {
        if colors[nb] == preferred {
          conflict = true
          break
        }
      }
      if !conflict {
        colors[v] = preferred
        continue
      }
    }
    for nb in adj[v] {
      let c = colors[nb]
      if c >= 0 {
        used_mark[c] = v
      }
    }
    let mut chosen = 0
    while used_mark[chosen] == v {
      chosen = chosen + 1
    }
    colors[v] = chosen
    if chosen + 1 > num_colors {
      num_colors = chosen + 1
    }
  }
  // Phase 3: Materialize ScheduledNode steps, FeedbackTaps, LiveIntervals, and flat planar arena.
  let steps : Array[ScheduledNode] = []
  for rank in 0..<n {
    let u = order[rank]
    let spec = self.nodes[u]
    let in_buffers : Array[Int32] = []
    for vb in step_in_vbufs[rank] {
      in_buffers.push(colors[vb])
    }
    let out_buffers : Array[Int32] = []
    for p in 0..<spec.outputs {
      out_buffers.push(colors[out_vbuf[u][p]])
    }
    let sum_ops : Array[SumOp] = []
    for pair in step_sum_vops[rank] {
      let (in_vbs, out_vb) = pair
      let c_ins : Array[Int32] = []
      for vb in in_vbs {
        c_ins.push(colors[vb])
      }
      sum_ops.push({ inputs: c_ins, output: colors[out_vb] })
    }
    steps.push({
      node_id: spec.id,
      key: spec.key,
      name: spec.name,
      topo_rank: rank,
      in_buffers,
      in_clear_mask: step_clear_masks[rank],
      out_buffers,
      sum_ops,
      pdc_delay_frames: pdc_delay[u],
      in_place: step_in_place_active[rank],
    })
  }
  let feedback_taps : Array[FeedbackTap] = []
  for item in raw_feedback_taps {
    let (ei, e, src_vb, dst_vb) = item
    let delay = match e.kind {
      EdgeKind::Feedback(delay_frames~) => delay_frames
      EdgeKind::Direct => 1
    }
    feedback_taps.push({
      edge_index: ei,
      src_node: e.src_node,
      src_port: e.src_port,
      dst_node: e.dst_node,
      dst_port: e.dst_port,
      src_buf: colors[src_vb],
      dst_buf: colors[dst_vb],
      delay_frames: delay,
    })
  }
  let intervals : Array[LiveInterval] = []
  for i in 0..<num_vb {
    let vb = vbufs[i]
    intervals.push({
      virtual_id: vb.id,
      color: colors[i],
      def_rank: vb.def_rank,
      last_use_rank: vb.last_use_rank,
      owner_node: vb.owner_node,
      is_output: vb.is_output,
    })
  }
  let arena = FixedArray::make(num_colors * block_frames, 0.0)
  let buf_states = FixedArray::make(num_colors, BufferState::Silent)
  {
    steps,
    feedback_taps,
    num_buffers: num_colors,
    block_frames,
    intervals,
    arena,
    buf_states,
    version,
  }
}
