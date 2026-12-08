///|
#derive(Debug, Eq, Compare, Hash)
pub(all) struct Triad {
  root : Int32
  is_minor : Bool
}

///|
#derive(Debug, Eq)
pub(all) enum NroOp {
  P
  L
  R
  N
  S
  H
}

///|
pub fn Triad::new(root : Int32, is_minor : Bool) -> Triad {
  { root: mod_pos(root, 12), is_minor, }
}

///|
pub fn Triad::pitch_classes(self : Triad) -> FixedArray[Int32] {
  let r = mod_pos(self.root, 12)
  let third = if self.is_minor {
    mod_pos(r + 3, 12)
  } else {
    mod_pos(r + 4, 12)
  }
  let fifth = mod_pos(r + 7, 12)
  [r, third, fifth]
}

///|
pub fn Triad::same_pitch_class_set(self : Triad, other : Triad) -> Bool {
  let a = self.pitch_classes()
  let b = other.pitch_classes()
  let mask_a = (1 << a[0]) | (1 << a[1]) | (1 << a[2])
  let mask_b = (1 << b[0]) | (1 << b[1]) | (1 << b[2])
  mask_a == mask_b && self.is_minor == other.is_minor
}

///|
pub fn all_24_triads() -> Array[Triad] {
  let out : Array[Triad] = []
  for r = 0; r < 12; r = r + 1 {
    out.push(Triad::new(r, false))
    out.push(Triad::new(r, true))
  }
  out
}

///|
/// Parallel (P): flips mode while keeping root and fifth fixed.
pub fn apply_p(t : Triad) -> Triad {
  { root: mod_pos(t.root, 12), is_minor: !t.is_minor, }
}

///|
/// Leittonwechsel (L): major (r) -> minor (r+4); minor (r) -> major (r+8).
pub fn apply_l(t : Triad) -> Triad {
  let r = mod_pos(t.root, 12)
  if t.is_minor {
    { root: mod_pos(r + 8, 12), is_minor: false, }
  } else {
    { root: mod_pos(r + 4, 12), is_minor: true, }
  }
}

///|
/// Relative (R): major (r) -> minor (r+9); minor (r) -> major (r+3).
pub fn apply_r(t : Triad) -> Triad {
  let r = mod_pos(t.root, 12)
  if t.is_minor {
    { root: mod_pos(r + 3, 12), is_minor: false, }
  } else {
    { root: mod_pos(r + 9, 12), is_minor: true, }
  }
}

///|
/// Nebenverwandt (N = R then L then P): C major <-> F minor.
pub fn apply_n(t : Triad) -> Triad {
  apply_p(apply_l(apply_r(t)))
}

///|
/// Slide (S = L then P then R): shares third, C major <-> C# minor.
pub fn apply_s(t : Triad) -> Triad {
  apply_r(apply_p(apply_l(t)))
}

///|
/// Hexatonic pole (H = L then P then L): C major <-> Ab minor.
pub fn apply_h(t : Triad) -> Triad {
  apply_l(apply_p(apply_l(t)))
}

///|
pub fn apply_nro(t : Triad, op : NroOp) -> Triad {
  match op {
    P => apply_p(t)
    L => apply_l(t)
    R => apply_r(t)
    N => apply_n(t)
    S => apply_s(t)
    H => apply_h(t)
  }
}

///|
pub fn apply_nro_seq(t : Triad, ops : Array[NroOp]) -> Triad {
  let mut cur = Triad::new(t.root, t.is_minor)
  for op in ops {
    cur = apply_nro(cur, op)
  }
  cur
}

///|
/// Chiral Negative Harmony reflection around the tonic-fifth axis (2*tonic + 7 - pc mod 12).
/// Maps C major -> C minor, G major -> F minor in key of C; exact involution.
pub fn negative_harmony(t : Triad, tonic_pc : Int32) -> Triad {
  let tonic = mod_pos(tonic_pc, 12)
  let r = mod_pos(t.root, 12)
  // Reflecting {r, r+4, r+7} -> {2T+7-r, 2T+3-r, 2T-r} = minor triad rooted at (2T - r) mod 12
  // Reflecting {r, r+3, r+7} -> {2T+7-r, 2T+4-r, 2T-r} = major triad rooted at (2T - r) mod 12
  { root: mod_pos(2 * tonic - r, 12), is_minor: !t.is_minor, }
}

///|
pub fn negative_harmony_pc(pc : Int32, tonic_pc : Int32) -> Int32 {
  mod_pos(2 * mod_pos(tonic_pc, 12) + 7 - mod_pos(pc, 12), 12)
}

///|
/// Generalized CRT chiral mirror in composite N-EDO (Nurowski 2026).
pub fn crt_edo_mirror(pc : Int32, edo : Int32, axis_sum : Int32) -> Int32 {
  if edo <= 0 {
    0
  } else {
    mod_pos(axis_sum - mod_pos(pc, edo), edo)
  }
}

///|
fn triad_index(t : Triad) -> Int32 {
  mod_pos(t.root, 12) * 2 + (if t.is_minor { 1 } else { 0 })
}

///|
/// Shortest PLR path between any two triads in the 24-vertex Tonnetz torus via BFS.
pub fn tonnetz_shortest_path(src : Triad, dst : Triad) -> Array[NroOp] {
  let s = Triad::new(src.root, src.is_minor)
  let d = Triad::new(dst.root, dst.is_minor)
  if s == d {
    return []
  }
  let visited = FixedArray::make(24, false)
  let parent_idx = FixedArray::make(24, -1)
  let parent_op : FixedArray[NroOp] = FixedArray::make(24, P)
  let queue : Array[Triad] = [s]
  visited[triad_index(s)] = true
  let ops : FixedArray[NroOp] = [P, L, R]
  let mut head = 0
  let dst_idx = triad_index(d)
  while head < queue.length() {
    let cur = queue[head]
    head = head + 1
    let cur_idx = triad_index(cur)
    if cur_idx == dst_idx {
      break
    }
    for i = 0; i < 3; i = i + 1 {
      let op = ops[i]
      let nxt = apply_nro(cur, op)
      let nxt_idx = triad_index(nxt)
      if !visited[nxt_idx] {
        visited[nxt_idx] = true
        parent_idx[nxt_idx] = cur_idx
        parent_op[nxt_idx] = op
        queue.push(nxt)
      }
    }
  }
  let rev_path : Array[NroOp] = []
  let mut cur = dst_idx
  while cur != triad_index(s) && cur >= 0 {
    rev_path.push(parent_op[cur])
    cur = parent_idx[cur]
  }
  let path : Array[NroOp] = []
  for i = rev_path.length() - 1; i >= 0; i = i - 1 {
    path.push(rev_path[i])
  }
  path
}
