///|
/// UTF-8 byte offset span `[start, end)` in mini-notation source text.
#derive(Debug, Eq, Compare, Hash)
pub(all) struct LocSpan {
  start : Int32
  end : Int32
}

///|
/// Half-open rational time interval `[begin, end)` (or point query `begin == end`).
#derive(Debug, Eq, Compare, Hash)
pub(all) struct Span {
  begin : Rat
  end : Rat
}

///|
/// Constructs a `Span`.
pub fn Span::new(begin : Rat, end : Rat) -> Span {
  { begin, end }
}

///|
/// Returns true iff `begin <= end`.
pub fn Span::is_valid(self : Span) -> Bool {
  self.begin <= self.end
}

///|
/// Returns true iff `begin == end`.
pub fn Span::is_point(self : Span) -> Bool {
  self.begin == self.end
}

///|
/// Duration `end - begin`.
pub fn Span::duration(self : Span) -> Rat {
  self.end - self.begin
}

///|
/// True iff `begin <= t < end`.
pub fn Span::contains(self : Span, t : Rat) -> Bool {
  self.begin <= t && t < self.end
}

///|
/// True iff `sub` is contained within `self` (`self.begin <= sub.begin && sub.end <= self.end`).
pub fn Span::contains_span(self : Span, sub : Span) -> Bool {
  self.is_valid() &&
  sub.is_valid() &&
  self.begin <= sub.begin &&
  sub.end <= self.end
}

///|
/// Half-open interval intersection matching Tidal/Walzer semantics.
///
/// Touching non-empty intervals `[a, b)` and `[b, c)` do not intersect,
/// whereas a point span `[a, a)` intersects `[a, b)` at `[a, a)`.
pub fn Span::intersect(self : Span, other : Span) -> Span? {
  if !self.is_valid() || !other.is_valid() {
    return None
  }
  let b = self.begin.max(other.begin)
  let e = self.end.min(other.end)
  let cmp = b.compare(e)
  if cmp > 0 {
    return None
  }
  if cmp == 0 {
    if (b == self.end && self.begin < self.end) ||
      (b == other.end && other.begin < other.end) {
      return None
    }
  }
  Some({ begin: b, end: e })
}

///|
/// Splits a valid span at integer cycle boundaries.
///
/// A point span returns `[self]`; an invalid span (`begin > end`) returns `[]`.
pub fn Span::split_cycles(self : Span) -> Array[Span] {
  if self.begin > self.end {
    return []
  }
  if self.begin == self.end {
    return [self]
  }
  let out : Array[Span] = []
  let mut cur = self.begin
  while cur < self.end {
    let next = cur.next_sam()
    if next >= self.end {
      out.push({ begin: cur, end: self.end })
      break
    }
    out.push({ begin: cur, end: next })
    cur = next
  }
  out
}

///|
/// Applies a monotone time transform to both endpoints.
pub fn Span::with_time(self : Span, f : (Rat) -> Rat) -> Span {
  { begin: f(self.begin), end: f(self.end) }
}

///|
/// Applies a cycle-local transform measured from `begin.sam()`.
pub fn Span::with_cycle(self : Span, f : (Rat) -> Rat) -> Span {
  let sam = self.begin.sam()
  { begin: sam + f(self.begin - sam), end: sam + f(self.end - sam) }
}

///|
/// Canonical `"begin->end"` representation.
pub fn Span::to_string(self : Span) -> String {
  "\{self.begin}->\{self.end}"
}

///|
pub impl Show for Span with output(self, logger) {
  logger.write_string(self.to_string())
}

///|
/// Single temporal event returned by pattern queries.
///
/// Discrete events carry `whole = Some(w)` with invariant `part ⊆ w`.
/// Continuous signals carry `whole = None`.
#derive(Debug, Eq)
pub(all) struct Hap[A] {
  whole : Span?
  part : Span
  value : A
  locs : Array[LocSpan]
}

///|
/// Constructs a `Hap`.
pub fn[A] Hap::new(
  whole : Span?,
  part : Span,
  value : A,
  locs? : Array[LocSpan] = [],
) -> Hap[A] {
  { whole, part, value, locs }
}

///|
/// Returns `whole` if discrete, otherwise `part`.
pub fn[A] Hap::whole_or_part(self : Hap[A]) -> Span {
  match self.whole {
    Some(w) => w
    None => self.part
  }
}

///|
/// Returns true iff this discrete hap fragment contains the onset of its whole event.
pub fn[A] Hap::has_onset(self : Hap[A]) -> Bool {
  match self.whole {
    Some(w) => w.begin == self.part.begin
    None => false
  }
}

///|
/// Returns true iff this hap is discrete (`whole is Some(_)`).
pub fn[A] Hap::is_discrete(self : Hap[A]) -> Bool {
  self.whole is Some(_)
}

///|
/// Transforms both `whole` (if present) and `part` spans.
pub fn[A] Hap::with_span(self : Hap[A], f : (Span) -> Span) -> Hap[A] {
  let whole = match self.whole {
    Some(w) => Some(f(w))
    None => None
  }
  { whole, part: f(self.part), value: self.value, locs: self.locs }
}

///|
/// Maps the payload value while preserving timing and locations.
pub fn[A, B] Hap::with_value(self : Hap[A], f : (A) -> B) -> Hap[B] {
  { whole: self.whole, part: self.part, value: f(self.value), locs: self.locs }
}

///|
/// Merges two location arrays without duplicate `LocSpan` entries.
pub fn merge_locs(a : Array[LocSpan], b : Array[LocSpan]) -> Array[LocSpan] {
  if b.length() == 0 {
    return a
  }
  if a.length() == 0 {
    return b
  }
  let out : Array[LocSpan] = []
  for loc in a {
    if !out.contains(loc) {
      out.push(loc)
    }
  }
  for loc in b {
    if !out.contains(loc) {
      out.push(loc)
    }
  }
  out
}
