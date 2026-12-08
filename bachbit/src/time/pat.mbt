///|
/// Unified policy governing how outer/left and inner/right wholes combine
/// across applicative application and monadic joins.
#derive(Debug, Eq, Hash)
pub(all) enum WholePolicy {
  Intersect
  KeepLeft
  KeepRight
}

///|
/// Defunctionalized algebraic pattern IR with affine time fusion and
/// split-invariant rational-time querying.
pub(all) enum Pat[A] {
  Silence
  Pure(A)
  Fast(Rat, Pat[A])
  Slow(Rat, Pat[A])
  Early(Rat, Pat[A])
  Late(Rat, Pat[A])
  Seq(Array[Pat[A]])
  Stack(Array[Pat[A]])
  TimeCat(Array[(Rat, Pat[A])])
  Euclid(Int32, Int32, Int32, Pat[A])
  Rev(Pat[A])
  Degrade(Double, UInt64, Pat[A])
  Every(Int32, (Pat[A]) -> Pat[A], Pat[A])
  Map(Pat[A], (A) -> A)
  Filter(Pat[A], (A) -> Bool)
  SlowCat(Array[Pat[A]])
  Affine(Rat, Rat, Pat[A])
  Located(LocSpan, Pat[A])
  Custom((Span) -> Array[Hap[A]])
}

///|
fn splitmix64(x : UInt64) -> UInt64 {
  let mut z = x + 0x9e3779b97f4a7c15UL
  z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9UL
  z = (z ^ (z >> 27)) * 0x94d049bb133111ebUL
  z ^ (z >> 31)
}

///|
fn hash_bigint_stable(x : BigInt, seed : UInt64) -> UInt64 {
  let zero = BigInt::from_int(0)
  let sign_tag : UInt64 = if x < zero {
    2UL
  } else if x.is_zero() {
    0UL
  } else {
    1UL
  }
  let mut h = splitmix64(seed ^ sign_tag)
  let octets = x.abs().to_octets()
  for i in 0..<octets.length() {
    h = splitmix64(h ^ octets[i].to_uint64())
  }
  h
}

///|
/// Cross-target deterministic PRNG in `[0.0, 1.0)` keyed solely by rational onset and seed.
pub fn hash_time_unit(t : Rat, seed : UInt64) -> Double {
  let h1 = hash_bigint_stable(t.num_bigint(), seed)
  let h2 = hash_bigint_stable(t.den_bigint(), h1 ^ 0x517cc1b727220a95UL)
  let bits = splitmix64(h2) >> 11
  bits.to_double() / 9007199254740992.0
}

///|
fn inv_pos_rat(r : Rat) -> Rat {
  r.inv() catch {
    _ => Rat::one()
  }
}

///|
fn div_pos_rat(a : Rat, b : Rat) -> Rat {
  a.div(b) catch {
    _ => Rat::zero()
  }
}

///|
/// Composes outer affine `(s1, o1)` with inner affine `(s2, o2)`.
///
/// Query maps `t -> s2 * (s1 * t + o1) + o2 = (s1 * s2) * t + (s2 * o1 + o2)`.
fn[A] make_affine(scale : Rat, offset : Rat, child : Pat[A]) -> Pat[A] {
  if scale <= Rat::zero() {
    return Silence
  }
  match child {
    Silence => Silence
    Affine(s2, o2, inner) => {
      let s = scale * s2
      let o = s2 * offset + o2
      if s == Rat::one() && o.is_zero() {
        inner
      } else {
        Affine(s, o, inner)
      }
    }
    Fast(s2, inner) =>
      if s2 <= Rat::zero() {
        Silence
      } else {
        make_affine(scale * s2, s2 * offset, inner)
      }
    Slow(s2, inner) =>
      if s2 <= Rat::zero() {
        Silence
      } else {
        let inv_s2 = inv_pos_rat(s2)
        make_affine(scale * inv_s2, inv_s2 * offset, inner)
      }
    Early(o2, inner) => make_affine(scale, offset + o2, inner)
    Late(o2, inner) => make_affine(scale, offset - o2, inner)
    _ =>
      if scale == Rat::one() && offset.is_zero() {
        child
      } else {
        Affine(scale, offset, child)
      }
  }
}

///|
/// Constructs a `Pure` pattern.
pub fn[A] Pat::pure(value : A) -> Pat[A] {
  Pure(value)
}

///|
/// Constructs a `Silence` pattern.
pub fn[A] Pat::silence() -> Pat[A] {
  Silence
}

///|
/// Speeds up a pattern by `factor`, fusing adjacent affine transforms.
pub fn[A] Pat::fast(self : Pat[A], factor : Rat) -> Pat[A] {
  make_affine(factor, Rat::zero(), self)
}

///|
/// Slows down a pattern by `factor`, fusing adjacent affine transforms.
pub fn[A] Pat::slow(self : Pat[A], factor : Rat) -> Pat[A] {
  if factor <= Rat::zero() {
    Silence
  } else {
    make_affine(inv_pos_rat(factor), Rat::zero(), self)
  }
}

///|
/// Shifts a pattern earlier by `offset` cycles, fusing adjacent affine transforms.
pub fn[A] Pat::early(self : Pat[A], offset : Rat) -> Pat[A] {
  make_affine(Rat::one(), offset, self)
}

///|
/// Shifts a pattern later by `offset` cycles, fusing adjacent affine transforms.
pub fn[A] Pat::late(self : Pat[A], offset : Rat) -> Pat[A] {
  make_affine(Rat::one(), -offset, self)
}

///|
/// Reverses each cycle, cancelling `Rev(Rev(p)) => p`.
pub fn[A] Pat::rev(self : Pat[A]) -> Pat[A] {
  match self {
    Silence => Silence
    Rev(inner) => inner
    _ => Rev(self)
  }
}

///|
/// Builds a sequence pattern over one cycle.
pub fn[A] Pat::seq(pats : Array[Pat[A]]) -> Pat[A] {
  if pats.length() == 0 {
    Silence
  } else if pats.length() == 1 {
    pats[0]
  } else {
    Seq(pats)
  }
}

///|
/// Builds a parallel stacked pattern, flattening nested `Stack` and skipping `Silence`.
pub fn[A] Pat::stack(pats : Array[Pat[A]]) -> Pat[A] {
  let flat : Array[Pat[A]] = []
  for p in pats {
    match p {
      Silence => ()
      Stack(inner) =>
        for sub in inner {
          flat.push(sub)
        }
      _ => flat.push(p)
    }
  }
  if flat.length() == 0 {
    Silence
  } else if flat.length() == 1 {
    flat[0]
  } else {
    Stack(flat)
  }
}

///|
/// Builds a weighted sequence (`TimeCat`), filtering out non-positive weights.
pub fn[A] Pat::timecat(items : Array[(Rat, Pat[A])]) -> Pat[A] {
  let kept : Array[(Rat, Pat[A])] = []
  for pair in items {
    let (w, p) = pair
    if w > Rat::zero() {
      kept.push((w, p))
    }
  }
  if kept.length() == 0 {
    Silence
  } else if kept.length() == 1 {
    kept[0].1
  } else {
    TimeCat(kept)
  }
}

///|
/// Builds a cycle-alternating pattern (`<a b c>`).
pub fn[A] Pat::slowcat(pats : Array[Pat[A]]) -> Pat[A] {
  if pats.length() == 0 {
    Silence
  } else if pats.length() == 1 {
    pats[0]
  } else {
    SlowCat(pats)
  }
}

///|
/// Applies a Bjorklund Euclidean rhythm mask/structure to `self`.
pub fn[A] Pat::euclid(
  self : Pat[A],
  pulses : Int32,
  steps : Int32,
  rot? : Int32 = 0,
) -> Pat[A] {
  if steps <= 0 {
    Silence
  } else {
    Euclid(pulses, steps, rot, self)
  }
}

///|
/// Deterministically drops events with probability `prob` keyed on onset time and `seed`.
pub fn[A] Pat::degrade(
  self : Pat[A],
  prob : Double,
  seed? : UInt64 = 0UL,
) -> Pat[A] {
  if prob <= 0.0 {
    self
  } else if prob >= 1.0 {
    Silence
  } else {
    Degrade(prob, seed, self)
  }
}

///|
/// Applies `transform` on cycles where `cycle mod n == 0`.
pub fn[A] Pat::every(
  self : Pat[A],
  n : Int32,
  transform : (Pat[A]) -> Pat[A],
) -> Pat[A] {
  if n <= 0 {
    self
  } else {
    Every(n, transform, self)
  }
}

///|
/// Maps payload values endomorphically (`A -> A`) inside the IR.
pub fn[A] Pat::map(self : Pat[A], f : (A) -> A) -> Pat[A] {
  match self {
    Silence => Silence
    Pure(v) => Pure(f(v))
    _ => Map(self, f)
  }
}

///|
/// Polymorphic functor map (`A -> B`), preserving defunctionalized IR where possible.
pub fn[A, B] Pat::fmap(self : Pat[A], f : (A) -> B) -> Pat[B] {
  match self {
    Silence => Silence
    Pure(v) => Pure(f(v))
    Fast(r, p) => Fast(r, p.fmap(f))
    Slow(r, p) => Slow(r, p.fmap(f))
    Early(o, p) => Early(o, p.fmap(f))
    Late(o, p) => Late(o, p.fmap(f))
    Affine(s, o, p) => Affine(s, o, p.fmap(f))
    Rev(p) => Rev(p.fmap(f))
    Euclid(k, n, r, p) => Euclid(k, n, r, p.fmap(f))
    Degrade(prob, seed, p) => Degrade(prob, seed, p.fmap(f))
    Located(loc, p) => Located(loc, p.fmap(f))
    Seq(ps) => Seq(ps.map(p => p.fmap(f)))
    Stack(ps) => Stack(ps.map(p => p.fmap(f)))
    SlowCat(ps) => SlowCat(ps.map(p => p.fmap(f)))
    TimeCat(items) => TimeCat(items.map(pair => (pair.0, pair.1.fmap(f))))
    _ => Custom(span => self.query(span).map(hap => hap.with_value(f)))
  }
}

///|
/// Filters emitted haps by payload predicate.
pub fn[A] Pat::filter(self : Pat[A], pred : (A) -> Bool) -> Pat[A] {
  match self {
    Silence => Silence
    Pure(v) => if pred(v) { self } else { Silence }
    _ => Filter(self, pred)
  }
}

///|
/// Attaches a source `LocSpan` to every hap produced by `self`.
pub fn[A] Pat::with_loc(self : Pat[A], loc : LocSpan) -> Pat[A] {
  match self {
    Silence => Silence
    _ => Located(loc, self)
  }
}

///|
/// Recursively optimizes the `Pat[A]` IR by fusing affine time chains,
/// cancelling double reversals (`Rev(Rev(p)) => p`), flattening stacks,
/// and eliminating dead `Silence` branches.
pub fn[A] Pat::optimize(self : Pat[A]) -> Pat[A] {
  match self {
    Silence | Pure(_) | Custom(_) => self
    Fast(r, p) => make_affine(r, Rat::zero(), p.optimize())
    Slow(r, p) =>
      if r <= Rat::zero() {
        Silence
      } else {
        make_affine(inv_pos_rat(r), Rat::zero(), p.optimize())
      }
    Early(o, p) => make_affine(Rat::one(), o, p.optimize())
    Late(o, p) => make_affine(Rat::one(), -o, p.optimize())
    Affine(s, o, p) => make_affine(s, o, p.optimize())
    Rev(p) => p.optimize().rev()
    Seq(ps) => Pat::seq(ps.map(x => x.optimize()))
    Stack(ps) => Pat::stack(ps.map(x => x.optimize()))
    SlowCat(ps) => Pat::slowcat(ps.map(x => x.optimize()))
    TimeCat(items) => Pat::timecat(items.map(pair => (pair.0, pair.1.optimize())))
    Euclid(k, n, r, p) =>
      if n <= 0 {
        Silence
      } else {
        match p.optimize() {
          Silence => Silence
          opt => Euclid(k, n, r, opt)
        }
      }
    Degrade(prob, seed, p) => p.optimize().degrade(prob, seed~)
    Every(n, f, p) => p.optimize().every(n, f)
    Map(p, f) => p.optimize().map(f)
    Filter(p, pred) => p.optimize().filter(pred)
    Located(loc, p) => p.optimize().with_loc(loc)
  }
}

///|
/// Combines two patterns using a unified `WholePolicy`.
pub fn[A, B, C] combine_with(
  policy : WholePolicy,
  left : Pat[A],
  right : Pat[B],
  f : (A, B) -> C,
) -> Pat[C] {
  Custom(span => {
    let out : Array[Hap[C]] = []
    match policy {
      Intersect => {
        let ls = left.query(span)
        let rs = right.query(span)
        for l in ls {
          for r in rs {
            match l.part.intersect(r.part) {
              None => ()
              Some(part) => {
                let whole : Span? = match (l.whole, r.whole) {
                  (Some(lw), Some(rw)) =>
                    match lw.intersect(rw) {
                      Some(w) => Some(w)
                      None => continue
                    }
                  _ => None
                }
                out.push({
                  whole,
                  part,
                  value: f(l.value, r.value),
                  locs: merge_locs(l.locs, r.locs),
                })
              }
            }
          }
        }
      }
      KeepLeft =>
        for l in left.query(span) {
          for r in right.query(l.whole_or_part()) {
            match l.part.intersect(r.part) {
              None => ()
              Some(part) =>
                out.push({
                  whole: l.whole,
                  part,
                  value: f(l.value, r.value),
                  locs: merge_locs(l.locs, r.locs),
                })
            }
          }
        }
      KeepRight =>
        for r in right.query(span) {
          for l in left.query(r.whole_or_part()) {
            match l.part.intersect(r.part) {
              None => ()
              Some(part) =>
                out.push({
                  whole: r.whole,
                  part,
                  value: f(l.value, r.value),
                  locs: merge_locs(l.locs, r.locs),
                })
            }
          }
        }
    }
    out
  })
}

///|
fn[A] query_affine(
  scale : Rat,
  offset : Rat,
  child : Pat[A],
  span : Span,
) -> Array[Hap[A]] {
  if scale <= Rat::zero() {
    return []
  }
  let inv_s = inv_pos_rat(scale)
  let q_in = span.with_time(t => t * scale + offset)
  let haps = child.query(q_in)
  let out : Array[Hap[A]] = []
  for h in haps {
    let mapped = h.with_span(s => s.with_time(u => (u - offset) * inv_s))
    match mapped.part.intersect(span) {
      Some(part) =>
        out.push({
          whole: mapped.whole,
          part,
          value: mapped.value,
          locs: mapped.locs,
        })
      None => ()
    }
  }
  out
}

///|
fn[A] query_slowcat(pats : Array[Pat[A]], span : Span) -> Array[Hap[A]] {
  let n = pats.length()
  if n == 0 {
    return []
  }
  if n == 1 {
    return pats[0].query(span)
  }
  let nb = BigInt::from_int(n)
  let zero = BigInt::from_int(0)
  let one = BigInt::from_int(1)
  let out : Array[Hap[A]] = []
  for sub in span.split_cycles() {
    let c = sub.begin.floor_bigint()
    let mut q_c = c / nb
    let mut rem = c % nb
    if rem < zero {
      rem = rem + nb
      q_c = q_c - one
    }
    let idx = rem.to_int()
    let offset = Rat::from_bigint(c - q_c)
    let inner_q = sub.with_time(t => t - offset)
    for h in pats[idx].query(inner_q) {
      out.push(h.with_span(s => s.with_time(t => t + offset)))
    }
  }
  out
}

///|
fn[A] query_timecat(
  items : Array[(Rat, Pat[A])],
  span : Span,
) -> Array[Hap[A]] {
  let kept_w : Array[Rat] = []
  let kept_p : Array[Pat[A]] = []
  for pair in items {
    if pair.0 > Rat::zero() {
      kept_w.push(pair.0)
      kept_p.push(pair.1)
    }
  }
  let k = kept_p.length()
  if k == 0 {
    return []
  }
  if k == 1 {
    return kept_p[0].query(span)
  }
  let prefix : Array[Rat] = [Rat::zero()]
  let mut acc = Rat::zero()
  for w in kept_w {
    acc = acc + w
    prefix.push(acc)
  }
  let total = acc
  let out : Array[Hap[A]] = []
  for sub in span.split_cycles() {
    let sam = sub.begin.sam()
    let lb = (sub.begin - sam) * total
    let le = (sub.end - sam) * total
    // Binary search for first segment i with prefix[i + 1] > lb.
    let mut lo = 0
    let mut hi = k
    while lo < hi {
      let mid = lo + (hi - lo) / 2
      if prefix[mid + 1] <= lb {
        lo = mid + 1
      } else {
        hi = mid
      }
    }
    let mut i = lo
    while i < k {
      if sub.is_point() {
        if prefix[i] > lb {
          break
        }
      } else if prefix[i] >= le {
        break
      }
      let seg_b = div_pos_rat(prefix[i], total)
      let seg_e = div_pos_rat(prefix[i + 1], total)
      let dur = seg_e - seg_b
      let win = Span::new(sam + seg_b, sam + seg_e)
      match sub.intersect(win) {
        None => ()
        Some(clipped) => {
          let inv_dur = inv_pos_rat(dur)
          let q_in = clipped.with_time(t => sam + (t - (sam + seg_b)) * inv_dur)
          for h in kept_p[i].query(q_in) {
            let mapped = h.with_span(s => {
              s.with_time(u => sam + seg_b + (u - sam) * dur)
            })
            match mapped.part.intersect(clipped) {
              Some(part) =>
                out.push({
                  whole: mapped.whole,
                  part,
                  value: mapped.value,
                  locs: mapped.locs,
                })
              None => ()
            }
          }
        }
      }
      i = i + 1
    }
  }
  out
}

///|
fn[A] query_euclid(
  pulses : Int32,
  steps : Int32,
  rot : Int32,
  child : Pat[A],
  span : Span,
) -> Array[Hap[A]] {
  if steps <= 0 {
    return []
  }
  let s_rat = Rat::from_int(steps)
  let out : Array[Hap[A]] = []
  for sub in span.split_cycles() {
    let sam = sub.begin.sam()
    let raw_start = ((sub.begin - sam) * s_rat).floor_bigint().to_int()
    let raw_end = if sub.is_point() {
      raw_start + 1
    } else {
      ((sub.end - sam) * s_rat).ceil_bigint().to_int()
    }
    let i_start = if raw_start < 0 {
      0
    } else if raw_start > steps {
      steps
    } else {
      raw_start
    }
    let i_end = if raw_end < 0 {
      0
    } else if raw_end > steps {
      steps
    } else {
      raw_end
    }
    for i in i_start..<i_end {
      if euclid_bit(pulses, steps, i, rot) {
        let step_b = sam + div_pos_rat(Rat::from_int(i), s_rat)
        let step_e = sam + div_pos_rat(Rat::from_int(i + 1), s_rat)
        let step_whole = Span::new(step_b, step_e)
        match sub.intersect(step_whole) {
          None => ()
          Some(step_part) =>
            for ch in child.query(step_whole) {
              match step_part.intersect(ch.part) {
                Some(part) =>
                  out.push({
                    whole: Some(step_whole),
                    part,
                    value: ch.value,
                    locs: ch.locs,
                  })
                None => ()
              }
            }
        }
      }
    }
  }
  out
}

///|
/// Evaluates the pattern over `span`, preserving `part ⊆ span`,
/// `part ⊆ whole` for discrete events, and split-span onset invariance.
pub fn[A] Pat::query(self : Pat[A], span : Span) -> Array[Hap[A]] {
  if !span.is_valid() {
    return []
  }
  match self {
    Silence => []
    Pure(v) => {
      let out : Array[Hap[A]] = []
      for part in span.split_cycles() {
        let sam = part.begin.sam()
        let whole = Span::new(sam, sam + Rat::one())
        out.push({ whole: Some(whole), part, value: v, locs: [] })
      }
      out
    }
    Fast(r, p) => query_affine(r, Rat::zero(), p, span)
    Slow(r, p) =>
      if r <= Rat::zero() {
        []
      } else {
        query_affine(inv_pos_rat(r), Rat::zero(), p, span)
      }
    Early(o, p) => query_affine(Rat::one(), o, p, span)
    Late(o, p) => query_affine(Rat::one(), -o, p, span)
    Affine(s, o, p) => query_affine(s, o, p, span)
    SlowCat(ps) => query_slowcat(ps, span)
    Seq(ps) => {
      let n = ps.length()
      if n == 0 {
        []
      } else if n == 1 {
        ps[0].query(span)
      } else {
        query_affine(Rat::from_int(n), Rat::zero(), SlowCat(ps), span)
      }
    }
    Stack(ps) => {
      let out : Array[Hap[A]] = []
      for p in ps {
        for h in p.query(span) {
          out.push(h)
        }
      }
      out
    }
    TimeCat(items) => query_timecat(items, span)
    Euclid(k, n, r, p) => query_euclid(k, n, r, p, span)
    Rev(p) => {
      let out : Array[Hap[A]] = []
      for sub in span.split_cycles() {
        let sam = sub.begin.sam()
        let next = sub.begin.next_sam()
        let reflect = (s : Span) => Span::new(
          sam + (next - s.end),
          sam + (next - s.begin),
        )
        for h in p.query(reflect(sub)) {
          out.push(h.with_span(reflect))
        }
      }
      out
    }
    Degrade(prob, seed, p) => {
      if prob <= 0.0 {
        return p.query(span)
      }
      if prob >= 1.0 {
        return []
      }
      let out : Array[Hap[A]] = []
      for h in p.query(span) {
        if hash_time_unit(h.whole_or_part().begin, seed) >= prob {
          out.push(h)
        }
      }
      out
    }
    Every(n, transform, p) => {
      if n <= 0 {
        return p.query(span)
      }
      let transformed = transform(p)
      let nb = BigInt::from_int(n)
      let zero = BigInt::from_int(0)
      let out : Array[Hap[A]] = []
      for sub in span.split_cycles() {
        let c = sub.begin.floor_bigint()
        let mut rem = c % nb
        if rem < zero {
          rem = rem + nb
        }
        let active = if rem.is_zero() { transformed } else { p }
        for h in active.query(sub) {
          out.push(h)
        }
      }
      out
    }
    Map(p, f) => p.query(span).map(h => h.with_value(f))
    Filter(p, pred) => {
      let out : Array[Hap[A]] = []
      for h in p.query(span) {
        if pred(h.value) {
          out.push(h)
        }
      }
      out
    }
    Located(loc, p) => {
      let loc_arr = [loc]
      let out : Array[Hap[A]] = []
      for h in p.query(span) {
        out.push({
          whole: h.whole,
          part: h.part,
          value: h.value,
          locs: merge_locs(h.locs, loc_arr),
        })
      }
      out
    }
    Custom(f) => f(span)
  }
}

///|
/// Convenience query over integer cycle bounds `[begin, end)`.
pub fn[A] Pat::query_arc(
  self : Pat[A],
  begin : Rat,
  end : Rat,
) -> Array[Hap[A]] {
  self.query(Span::new(begin, end))
}

///|
/// Queries only onset haps (`has_onset() == true`) within `span`.
pub fn[A] Pat::query_onsets(self : Pat[A], span : Span) -> Array[Hap[A]] {
  let out : Array[Hap[A]] = []
  for h in self.query(span) {
    if h.has_onset() {
      out.push(h)
    }
  }
  out
}
