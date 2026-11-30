///|
/// Canonical structural typed query keys, prefixes, tags, explicit UTF-16
/// lexicographical ordering, and collision-safe deterministic hashing (`SWB2-016`, `SWB2-019`).
///
/// NOTE: MoonBit 1.0 RC1 `String::compare` is shortlex (length-first). Every
/// canonical ordering in `hoskinson/jenevelle/query` uses `query_lexical_compare`.

///|
/// Explicit UTF-16 code-unit lexicographical string comparator.
/// Returns `-1` when `a < b`, `0` when `a == b`, and `1` when `a > b`.
pub fn query_lexical_compare(a : String, b : String) -> Int {
  let len_a = a.length()
  let len_b = b.length()
  let min_len = if len_a < len_b { len_a } else { len_b }
  let mut i = 0
  while i < min_len {
    let ca = a.code_unit_at(i).to_int()
    let cb = b.code_unit_at(i).to_int()
    if ca < cb {
      return -1
    }
    if ca > cb {
      return 1
    }
    i += 1
  }
  if len_a < len_b {
    -1
  } else if len_a > len_b {
    1
  } else {
    0
  }
}

///|
/// Deterministic stable merge sort using an explicit comparison function.
/// Guarantees identical element ordering across `native`, `js`, and `wasm-gc`.
fn[T] stable_sort_by(items : Array[T], cmp : (T, T) -> Int) -> Array[T] {
  let n = items.length()
  if n <= 1 {
    return items.copy()
  }
  let mid = n / 2
  let left : Array[T] = []
  let right : Array[T] = []
  let mut i = 0
  while i < mid {
    left.push(items[i])
    i += 1
  }
  while i < n {
    right.push(items[i])
    i += 1
  }
  let sl = stable_sort_by(left, cmp)
  let sr = stable_sort_by(right, cmp)
  let out : Array[T] = []
  let mut li = 0
  let mut ri = 0
  while li < sl.length() && ri < sr.length() {
    if cmp(sl[li], sr[ri]) <= 0 {
      out.push(sl[li])
      li += 1
    } else {
      out.push(sr[ri])
      ri += 1
    }
  }
  while li < sl.length() {
    out.push(sl[li])
    li += 1
  }
  while ri < sr.length() {
    out.push(sr[ri])
    ri += 1
  }
  out
}

///|
/// Typed structural segment of a canonical query key (`SWB2-016`).
#derive(Eq, Debug)
pub(all) enum KeySegment {
  NullSeg
  BoolSeg(Bool)
  IntSeg(Int)
  StrSeg(String)
  ListSeg(Array[KeySegment])
  MapSeg(Array[(String, KeySegment)])
}

///|
/// Canonicalizes a `KeySegment` recursively.
/// `MapSeg` entries are sorted stably by `query_lexical_compare`; duplicate keys
/// resolve deterministically to the last provided entry.
pub fn canonicalize_segment(seg : KeySegment) -> KeySegment {
  match seg {
    NullSeg => NullSeg
    BoolSeg(b) => BoolSeg(b)
    IntSeg(n) => IntSeg(n)
    StrSeg(s) => StrSeg(s)
    ListSeg(items) => {
      let out : Array[KeySegment] = []
      for item in items {
        out.push(canonicalize_segment(item))
      }
      ListSeg(out)
    }
    MapSeg(entries) => {
      let sorted = stable_sort_by(entries, fn(a, b) {
        query_lexical_compare(a.0, b.0)
      })
      let dedup : Array[(String, KeySegment)] = []
      for pair in sorted {
        let canon_val = canonicalize_segment(pair.1)
        let dlen = dedup.length()
        if dlen > 0 && dedup[dlen - 1].0 == pair.0 {
          dedup[dlen - 1] = (pair.0, canon_val)
        } else {
          dedup.push((pair.0, canon_val))
        }
      }
      MapSeg(dedup)
    }
  }
}

///|
/// Constructs a canonical `MapSeg` with keys sorted by `query_lexical_compare`.
pub fn KeySegment::map(entries : Array[(String, KeySegment)]) -> KeySegment {
  canonicalize_segment(MapSeg(entries))
}

///|
/// Strictly validates and canonicalizes a `KeySegment`, rejecting duplicate map keys
/// and nesting beyond `max_depth`.
pub fn validate_segment(
  seg : KeySegment,
  max_depth~ : Int = 16,
) -> Result[KeySegment, String] {
  if max_depth < 0 {
    return Err("key segment nesting depth exceeded")
  }
  match seg {
    NullSeg => Ok(NullSeg)
    BoolSeg(b) => Ok(BoolSeg(b))
    IntSeg(n) => Ok(IntSeg(n))
    StrSeg(s) => Ok(StrSeg(s))
    ListSeg(items) => {
      let out : Array[KeySegment] = []
      for item in items {
        match validate_segment(item, max_depth=max_depth - 1) {
          Ok(c) => out.push(c)
          Err(e) => return Err(e)
        }
      }
      Ok(ListSeg(out))
    }
    MapSeg(entries) => {
      let sorted = stable_sort_by(entries, fn(a, b) {
        query_lexical_compare(a.0, b.0)
      })
      let out : Array[(String, KeySegment)] = []
      for pair in sorted {
        let olen = out.length()
        if olen > 0 && out[olen - 1].0 == pair.0 {
          return Err("duplicate map key in MapSeg: " + pair.0)
        }
        match validate_segment(pair.1, max_depth=max_depth - 1) {
          Ok(c) => out.push((pair.0, c))
          Err(e) => return Err(e)
        }
      }
      Ok(MapSeg(out))
    }
  }
}

///|
/// Canonical structural query key scoped by application partition, query schema,
/// decoder version, and typed segments (`SWB2-016`).
#derive(Eq, Debug)
pub(all) struct QueryKey {
  partition : String
  schema : String
  decoder_version : Int
  segments : Array[KeySegment]
}

///|
/// Constructs a canonicalized `QueryKey`.
pub fn QueryKey::new(
  partition~ : String,
  schema~ : String,
  decoder_version~ : Int = 1,
  segments : Array[KeySegment],
) -> QueryKey {
  let canon_segs : Array[KeySegment] = []
  for seg in segments {
    canon_segs.push(canonicalize_segment(seg))
  }
  { partition, schema, decoder_version, segments: canon_segs }
}

///|
/// Canonicalizes an existing `QueryKey` (including struct literals).
pub fn QueryKey::canonicalize(self : QueryKey) -> QueryKey {
  QueryKey::new(
    partition=self.partition,
    schema=self.schema,
    decoder_version=self.decoder_version,
    self.segments,
  )
}

///|
/// Strictly validates a `QueryKey`, rejecting empty schema, negative decoder version,
/// duplicate map keys, or excessive segment nesting.
pub fn QueryKey::try_new(
  partition~ : String,
  schema~ : String,
  decoder_version~ : Int = 1,
  segments : Array[KeySegment],
  max_depth~ : Int = 16,
) -> Result[QueryKey, String] {
  if schema.is_empty() {
    return Err("query schema must be non-empty")
  }
  if decoder_version < 0 {
    return Err("decoder_version must be non-negative")
  }
  let canon_segs : Array[KeySegment] = []
  for seg in segments {
    match validate_segment(seg, max_depth~) {
      Ok(c) => canon_segs.push(c)
      Err(e) => return Err(e)
    }
  }
  Ok({ partition, schema, decoder_version, segments: canon_segs })
}

///|
/// Appends a length-prefixed string to a `StringBuilder` for injective encoding.
fn encode_len_prefixed_str(buf : StringBuilder, s : String) -> Unit {
  buf.write_string(s.length().to_string())
  buf.write_char(':')
  buf.write_string(s)
  buf.write_char(';')
}

///|
/// Appends the canonical injective encoding of a canonical `KeySegment`.
fn encode_segment_into(buf : StringBuilder, seg : KeySegment) -> Unit {
  match seg {
    NullSeg => buf.write_string("N;")
    BoolSeg(true) => buf.write_string("B1;")
    BoolSeg(false) => buf.write_string("B0;")
    IntSeg(n) => {
      buf.write_char('I')
      buf.write_string(n.to_string())
      buf.write_char(';')
    }
    StrSeg(s) => {
      buf.write_char('S')
      encode_len_prefixed_str(buf, s)
    }
    ListSeg(items) => {
      buf.write_char('L')
      buf.write_string(items.length().to_string())
      buf.write_char('[')
      for item in items {
        encode_segment_into(buf, item)
      }
      buf.write_char(']')
    }
    MapSeg(entries) => {
      buf.write_char('M')
      buf.write_string(entries.length().to_string())
      buf.write_char('{')
      for pair in entries {
        buf.write_char('K')
        encode_len_prefixed_str(buf, pair.0)
        buf.write_char('=')
        encode_segment_into(buf, pair.1)
      }
      buf.write_char('}')
    }
  }
}

///|
/// Derives the unambiguous, injective canonical structural encoding of a `QueryKey`.
/// Two keys produce identical canonical encodings if and only if they have the same
/// partition, schema, decoder version, and canonically equal segments.
pub fn QueryKey::canonical_encoding(self : QueryKey) -> String {
  let canon = self.canonicalize()
  let buf = StringBuilder()
  buf.write_char('Q')
  encode_len_prefixed_str(buf, canon.partition)
  encode_len_prefixed_str(buf, canon.schema)
  buf.write_char('V')
  buf.write_string(canon.decoder_version.to_string())
  buf.write_string(";A")
  buf.write_string(canon.segments.length().to_string())
  buf.write_char('[')
  for seg in canon.segments {
    encode_segment_into(buf, seg)
  }
  buf.write_char(']')
  buf.to_string()
}

///|
/// Full canonical structural equality between two `QueryKey` values.
pub fn keys_canonically_equal(a : QueryKey, b : QueryKey) -> Bool {
  a.canonicalize() == b.canonicalize()
}

///|
fn segment_type_rank(seg : KeySegment) -> Int {
  match seg {
    NullSeg => 0
    BoolSeg(_) => 1
    IntSeg(_) => 2
    StrSeg(_) => 3
    ListSeg(_) => 4
    MapSeg(_) => 5
  }
}

///|
/// Structural lexicographical comparator for canonical `KeySegment` values.
/// Uses `query_lexical_compare` for all strings and map keys.
pub fn query_segment_compare(a : KeySegment, b : KeySegment) -> Int {
  let ca = canonicalize_segment(a)
  let cb = canonicalize_segment(b)
  let ra = segment_type_rank(ca)
  let rb = segment_type_rank(cb)
  if ra < rb {
    return -1
  }
  if ra > rb {
    return 1
  }
  match (ca, cb) {
    (NullSeg, NullSeg) => 0
    (BoolSeg(x), BoolSeg(y)) =>
      if x == y {
        0
      } else if !x && y {
        -1
      } else {
        1
      }
    (IntSeg(x), IntSeg(y)) =>
      if x < y {
        -1
      } else if x > y {
        1
      } else {
        0
      }
    (StrSeg(x), StrSeg(y)) => query_lexical_compare(x, y)
    (ListSeg(xs), ListSeg(ys)) => compare_segment_arrays(xs, ys)
    (MapSeg(xs), MapSeg(ys)) => {
      let lx = xs.length()
      let ly = ys.length()
      let m = if lx < ly { lx } else { ly }
      let mut i = 0
      while i < m {
        let kc = query_lexical_compare(xs[i].0, ys[i].0)
        if kc != 0 {
          return kc
        }
        let vc = query_segment_compare(xs[i].1, ys[i].1)
        if vc != 0 {
          return vc
        }
        i += 1
      }
      if lx < ly {
        -1
      } else if lx > ly {
        1
      } else {
        0
      }
    }
    _ => 0
  }
}

///|
fn compare_segment_arrays(
  xs : Array[KeySegment],
  ys : Array[KeySegment],
) -> Int {
  let lx = xs.length()
  let ly = ys.length()
  let m = if lx < ly { lx } else { ly }
  let mut i = 0
  while i < m {
    let c = query_segment_compare(xs[i], ys[i])
    if c != 0 {
      return c
    }
    i += 1
  }
  if lx < ly {
    -1
  } else if lx > ly {
    1
  } else {
    0
  }
}

///|
/// Deterministic structural lexicographical comparison of two `QueryKey` values.
/// Compares `(partition, schema, decoder_version, segments)` using UTF-16 lexical order.
pub fn query_key_compare(a : QueryKey, b : QueryKey) -> Int {
  let ca = a.canonicalize()
  let cb = b.canonicalize()
  let pc = query_lexical_compare(ca.partition, cb.partition)
  if pc != 0 {
    return pc
  }
  let sc = query_lexical_compare(ca.schema, cb.schema)
  if sc != 0 {
    return sc
  }
  if ca.decoder_version < cb.decoder_version {
    return -1
  }
  if ca.decoder_version > cb.decoder_version {
    return 1
  }
  compare_segment_arrays(ca.segments, cb.segments)
}

///|
/// Deterministic cross-target FNV-1a 32-bit hash over UTF-16 code units of the
/// canonical encoding. Used as the default bucket hash; collisions are always
/// resolved by full canonical structural equality (`SWB2-016`).
pub fn default_key_hash(key : QueryKey) -> Int {
  let enc = key.canonical_encoding()
  let mut h : UInt = 2166136261U
  let prime : UInt = 16777619U
  let n = enc.length()
  let mut i = 0
  while i < n {
    let cu = enc.code_unit_at(i).to_int().reinterpret_as_uint()
    h = (h ^ cu) * prime
    i += 1
  }
  h.reinterpret_as_int()
}

///|
/// Structural key prefix matching `(partition, schema, decoder_version, prefix_segments)`
/// on whole segment boundaries (`SWB2-016`, `SWB2-019`).
#derive(Eq, Debug)
pub(all) struct QueryKeyPrefix {
  partition : String
  schema : String
  decoder_version : Int
  segments : Array[KeySegment]
}

///|
/// Constructs a canonicalized `QueryKeyPrefix`.
pub fn QueryKeyPrefix::new(
  partition~ : String,
  schema~ : String,
  decoder_version~ : Int = 1,
  segments : Array[KeySegment],
) -> QueryKeyPrefix {
  let canon_segs : Array[KeySegment] = []
  for seg in segments {
    canon_segs.push(canonicalize_segment(seg))
  }
  { partition, schema, decoder_version, segments: canon_segs }
}

///|
/// Canonicalizes an existing `QueryKeyPrefix`.
pub fn QueryKeyPrefix::canonicalize(self : QueryKeyPrefix) -> QueryKeyPrefix {
  QueryKeyPrefix::new(
    partition=self.partition,
    schema=self.schema,
    decoder_version=self.decoder_version,
    self.segments,
  )
}

///|
/// Structural whole-segment prefix match. Never performs substring matching across
/// partition boundaries, schema boundaries, decoder versions, or segment boundaries.
pub fn QueryKeyPrefix::matches(self : QueryKeyPrefix, key : QueryKey) -> Bool {
  let p = self.canonicalize()
  let k = key.canonicalize()
  if p.partition != k.partition {
    return false
  }
  if p.schema != k.schema {
    return false
  }
  if p.decoder_version != k.decoder_version {
    return false
  }
  let plen = p.segments.length()
  if plen > k.segments.length() {
    return false
  }
  let mut i = 0
  while i < plen {
    if p.segments[i] != k.segments[i] {
      return false
    }
    i += 1
  }
  true
}

///|
/// Partition-scoped typed invalidation tag (`SWB2-016`, `SWB2-019`).
#derive(Eq, Debug)
pub(all) struct QueryTag {
  partition : String
  name : String
  args : Array[KeySegment]
}

///|
/// Constructs a canonicalized `QueryTag`.
pub fn QueryTag::new(
  partition~ : String,
  name~ : String,
  args~ : Array[KeySegment] = [],
) -> QueryTag {
  let canon_args : Array[KeySegment] = []
  for arg in args {
    canon_args.push(canonicalize_segment(arg))
  }
  { partition, name, args: canon_args }
}

///|
/// Canonicalizes an existing `QueryTag`.
pub fn QueryTag::canonicalize(self : QueryTag) -> QueryTag {
  QueryTag::new(partition=self.partition, name=self.name, args=self.args)
}

///|
/// Canonical injective encoding of a `QueryTag`.
pub fn QueryTag::canonical_encoding(self : QueryTag) -> String {
  let canon = self.canonicalize()
  let buf = StringBuilder()
  buf.write_char('T')
  encode_len_prefixed_str(buf, canon.partition)
  encode_len_prefixed_str(buf, canon.name)
  buf.write_char('A')
  buf.write_string(canon.args.length().to_string())
  buf.write_char('[')
  for arg in canon.args {
    encode_segment_into(buf, arg)
  }
  buf.write_char(']')
  buf.to_string()
}

///|
/// Deterministic structural lexicographical comparator for `QueryTag`.
pub fn query_tag_compare(a : QueryTag, b : QueryTag) -> Int {
  let ca = a.canonicalize()
  let cb = b.canonicalize()
  let pc = query_lexical_compare(ca.partition, cb.partition)
  if pc != 0 {
    return pc
  }
  let nc = query_lexical_compare(ca.name, cb.name)
  if nc != 0 {
    return nc
  }
  compare_segment_arrays(ca.args, cb.args)
}

///|
/// Canonicalizes, sorts (by `query_tag_compare`), and deduplicates a tag array.
pub fn canonicalize_tags(tags : Array[QueryTag]) -> Array[QueryTag] {
  let canon : Array[QueryTag] = []
  for t in tags {
    canon.push(t.canonicalize())
  }
  let sorted = stable_sort_by(canon, query_tag_compare)
  let out : Array[QueryTag] = []
  for t in sorted {
    let olen = out.length()
    if olen == 0 || out[olen - 1] != t {
      out.push(t)
    }
  }
  out
}
