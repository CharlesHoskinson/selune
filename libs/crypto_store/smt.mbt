///|
/// SHA-256 Sparse Merkle Tree with logical depth 256 (`SCR-018`).
///
/// Canonical specification:
/// - Logical depth: 256 bits, MSB-first (`depth = 0` is root bit `byte[0] >> 7`,
///   `depth = 255` is leaf bit `byte[31] & 1`; `0` = Left, `1` = Right).
/// - Domain prefix: `"selune.v030.smt.sha256.d256"` (27 ASCII bytes).
/// - Key path:      `SHA256(DOMAIN || 0x00 || u32_be(key.len) || key)`
/// - Empty leaf:    `SHA256(DOMAIN || 0x01)` (`height = 0`)
/// - Leaf node:     `SHA256(DOMAIN || 0x02 || path[32] || value_hash[32])`
/// - Internal node: `SHA256(DOMAIN || 0x03 || u16_be(height) || left[32] || right[32])`
///   where `height = 256 - depth` (`1..=256`, root is `height = 256`).
/// - Value hash:    `SHA256(DOMAIN || 0x04 || u32_be(val.len) || val)`
///
/// Empty subtree hashes are precomputed canonically for heights `0..=256`.
/// Proofs use a 32-byte non-empty sibling bitmap (MSB-first by depth `0..255`)
/// paired with only non-empty sibling hashes in ascending depth order.

///|
pub const SMT_LOGICAL_DEPTH : Int = 256

///|
pub const SMT_PROOF_VERSION : Int = 1

///|
let smt_domain_bytes : Bytes = b"selune.v030.smt.sha256.d256"

///|
fn write_u16_be(buf : FixedArray[Byte], off : Int, v : Int) -> Unit {
  buf[off] = ((v >> 8) & 0xFF).to_byte()
  buf[off + 1] = (v & 0xFF).to_byte()
}

///|
fn write_u32_be(buf : FixedArray[Byte], off : Int, v : Int) -> Unit {
  buf[off] = ((v >> 24) & 0xFF).to_byte()
  buf[off + 1] = ((v >> 16) & 0xFF).to_byte()
  buf[off + 2] = ((v >> 8) & 0xFF).to_byte()
  buf[off + 3] = (v & 0xFF).to_byte()
}

///|
fn read_u32_be(data : Bytes, off : Int) -> Int {
  ((data[off].to_int() & 0xFF) << 24) |
  ((data[off + 1].to_int() & 0xFF) << 16) |
  ((data[off + 2].to_int() & 0xFF) << 8) |
  (data[off + 3].to_int() & 0xFF)
}

///|
fn copy_bytes_into(
  dst : FixedArray[Byte],
  off : Int,
  src : Bytes,
) -> Unit {
  for i = 0; i < src.length(); i = i + 1 {
    dst[off + i] = src[i]
  }
}

///|
/// Compute the canonical 256-bit SMT key path for `raw_key`.
pub fn smt_key_path(raw_key : Bytes) -> @ct.Digest32 {
  let dlen = smt_domain_bytes.length()
  let klen = raw_key.length()
  let total = dlen + 1 + 4 + klen
  let buf = FixedArray::make(total, b'\x00')
  copy_bytes_into(buf, 0, smt_domain_bytes)
  buf[dlen] = b'\x00'
  write_u32_be(buf, dlen + 1, klen)
  copy_bytes_into(buf, dlen + 5, raw_key)
  sha256_fixed(buf, total)
}

///|
/// Compute the canonical domain-framed empty leaf hash (height 0).
pub fn smt_empty_leaf_hash() -> @ct.Digest32 {
  let dlen = smt_domain_bytes.length()
  let buf = FixedArray::make(dlen + 1, b'\x00')
  copy_bytes_into(buf, 0, smt_domain_bytes)
  buf[dlen] = b'\x01'
  sha256_fixed(buf, dlen + 1)
}

///|
/// Compute the canonical domain-framed value hash.
pub fn smt_hash_value(val : Bytes) -> @ct.Digest32 {
  let dlen = smt_domain_bytes.length()
  let vlen = val.length()
  let total = dlen + 1 + 4 + vlen
  let buf = FixedArray::make(total, b'\x00')
  copy_bytes_into(buf, 0, smt_domain_bytes)
  buf[dlen] = b'\x04'
  write_u32_be(buf, dlen + 1, vlen)
  copy_bytes_into(buf, dlen + 5, val)
  sha256_fixed(buf, total)
}

///|
/// Compute the canonical domain-framed leaf hash binding `path` and `value_hash`.
pub fn smt_hash_leaf(
  path : @ct.Digest32,
  value_hash : @ct.Digest32,
) -> @ct.Digest32 {
  let dlen = smt_domain_bytes.length()
  let total = dlen + 1 + 32 + 32
  let buf = FixedArray::make(total, b'\x00')
  copy_bytes_into(buf, 0, smt_domain_bytes)
  buf[dlen] = b'\x02'
  copy_bytes_into(buf, dlen + 1, path.to_bytes())
  copy_bytes_into(buf, dlen + 33, value_hash.to_bytes())
  sha256_fixed(buf, total)
}

///|
/// Compute the canonical domain-framed internal node hash at `height` (`1..=256`).
pub fn smt_hash_internal(
  height : Int,
  left : @ct.Digest32,
  right : @ct.Digest32,
) -> @ct.Digest32 {
  let dlen = smt_domain_bytes.length()
  let total = dlen + 1 + 2 + 32 + 32
  let buf = FixedArray::make(total, b'\x00')
  copy_bytes_into(buf, 0, smt_domain_bytes)
  buf[dlen] = b'\x03'
  write_u16_be(buf, dlen + 1, height)
  copy_bytes_into(buf, dlen + 3, left.to_bytes())
  copy_bytes_into(buf, dlen + 35, right.to_bytes())
  sha256_fixed(buf, total)
}

///|
fn build_empty_subtree_table() -> FixedArray[@ct.Digest32] {
  let tbl = FixedArray::make(SMT_LOGICAL_DEPTH + 1, @ct.Digest32::zero())
  tbl[0] = smt_empty_leaf_hash()
  for h = 1; h <= SMT_LOGICAL_DEPTH; h = h + 1 {
    tbl[h] = smt_hash_internal(h, tbl[h - 1], tbl[h - 1])
  }
  tbl
}

///|
let smt_empty_table : FixedArray[@ct.Digest32] = build_empty_subtree_table()

///|
/// Return the canonical empty subtree hash at `height` (`0` = empty leaf, `256` = empty root).
pub fn smt_empty_hash_at_height(height : Int) -> @ct.Digest32 {
  if height <= 0 {
    smt_empty_table[0]
  } else if height >= SMT_LOGICAL_DEPTH {
    smt_empty_table[SMT_LOGICAL_DEPTH]
  } else {
    smt_empty_table[height]
  }
}

///|
/// Return the canonical empty SMT root (height 256).
pub fn smt_empty_root() -> @ct.Digest32 {
  smt_empty_table[SMT_LOGICAL_DEPTH]
}

///|
/// Extract MSB-first bit at `depth` (`0..=255`) from a 256-bit key path.
/// Returns `false` for Left (0) and `true` for Right (1).
pub fn smt_path_bit(path : @ct.Digest32, depth : Int) -> Bool {
  let raw = path.to_bytes()
  let byte_idx = depth / 8
  let bit_pos = 7 - depth % 8
  ((raw[byte_idx].to_int() >> bit_pos) & 1) == 1
}

///|
fn fold_single_leaf_hash(
  path : @ct.Digest32,
  leaf_hash : @ct.Digest32,
  top_depth : Int,
) -> @ct.Digest32 {
  let mut cur = leaf_hash
  let mut d = SMT_LOGICAL_DEPTH - 1
  while d >= top_depth {
    let height = SMT_LOGICAL_DEPTH - d
    let empty_sib = smt_empty_table[height - 1]
    if smt_path_bit(path, d) {
      cur = smt_hash_internal(height, empty_sib, cur)
    } else {
      cur = smt_hash_internal(height, cur, empty_sib)
    }
    d = d - 1
  }
  cur
}

///|
fn find_diverge_depth(
  a : @ct.Digest32,
  b : @ct.Digest32,
  start_depth : Int,
) -> Int {
  for d = start_depth; d < SMT_LOGICAL_DEPTH; d = d + 1 {
    if smt_path_bit(a, d) != smt_path_bit(b, d) {
      return d
    }
  }
  SMT_LOGICAL_DEPTH
}

///|
priv struct SmtLeafNode {
  path : @ct.Digest32
  raw_key : Bytes
  value : Bytes
  value_hash : @ct.Digest32
  leaf_hash : @ct.Digest32
  subtree_hash : @ct.Digest32
}

///|
priv struct SmtInternalNode {
  left : SmtNode
  right : SmtNode
  hash : @ct.Digest32
}

///|
priv enum SmtNode {
  Empty
  Leaf(SmtLeafNode)
  Internal(SmtInternalNode)
}

///|
fn SmtLeafNode::make(
  path : @ct.Digest32,
  raw_key : Bytes,
  value : Bytes,
  depth : Int,
) -> SmtLeafNode {
  let value_hash = smt_hash_value(value)
  let leaf_hash = smt_hash_leaf(path, value_hash)
  let subtree_hash = fold_single_leaf_hash(path, leaf_hash, depth)
  { path, raw_key, value, value_hash, leaf_hash, subtree_hash }
}

///|
fn SmtLeafNode::relocate(self : SmtLeafNode, new_depth : Int) -> SmtLeafNode {
  {
    ..self,
    subtree_hash: fold_single_leaf_hash(self.path, self.leaf_hash, new_depth),
  }
}

///|
fn node_hash(node : SmtNode, depth : Int) -> @ct.Digest32 {
  match node {
    Empty => smt_empty_table[SMT_LOGICAL_DEPTH - depth]
    Leaf(l) => l.subtree_hash
    Internal(i) => i.hash
  }
}

///|
fn make_internal(left : SmtNode, right : SmtNode, depth : Int) -> SmtNode {
  match (left, right) {
    (Empty, Empty) => Empty
    (Leaf(l), Empty) => Leaf(l.relocate(depth))
    (Empty, Leaf(r)) => Leaf(r.relocate(depth))
    _ => {
      let height = SMT_LOGICAL_DEPTH - depth
      let lh = node_hash(left, depth + 1)
      let rh = node_hash(right, depth + 1)
      Internal({ left, right, hash: smt_hash_internal(height, lh, rh) })
    }
  }
}

///|
fn insert_node(
  node : SmtNode,
  depth : Int,
  path : @ct.Digest32,
  raw_key : Bytes,
  value : Bytes,
) -> (SmtNode, Bool) {
  match node {
    Empty => (Leaf(SmtLeafNode::make(path, raw_key, value, depth)), true)
    Leaf(existing) =>
      if existing.path == path {
        (Leaf(SmtLeafNode::make(path, raw_key, value, depth)), false)
      } else if depth >= SMT_LOGICAL_DEPTH {
        // Impossible under collision-resistant SHA-256; defensive replacement
        (Leaf(SmtLeafNode::make(path, raw_key, value, depth)), false)
      } else {
        let existing_bit = smt_path_bit(existing.path, depth)
        let new_bit = smt_path_bit(path, depth)
        if existing_bit != new_bit {
          let moved_existing = Leaf(existing.relocate(depth + 1))
          let placed_new = Leaf(
            SmtLeafNode::make(path, raw_key, value, depth + 1),
          )
          let (left, right) = if new_bit {
            (moved_existing, placed_new)
          } else {
            (placed_new, moved_existing)
          }
          (make_internal(left, right, depth), true)
        } else {
          let sub_existing = Leaf(existing.relocate(depth + 1))
          let (sub_next, inserted) = insert_node(
            sub_existing,
            depth + 1,
            path,
            raw_key,
            value,
          )
          let (left, right) = if new_bit {
            (Empty, sub_next)
          } else {
            (sub_next, Empty)
          }
          (make_internal(left, right, depth), inserted)
        }
      }
    Internal(inter) =>
      if smt_path_bit(path, depth) {
        let (new_right, inserted) = insert_node(
          inter.right,
          depth + 1,
          path,
          raw_key,
          value,
        )
        (make_internal(inter.left, new_right, depth), inserted)
      } else {
        let (new_left, inserted) = insert_node(
          inter.left,
          depth + 1,
          path,
          raw_key,
          value,
        )
        (make_internal(new_left, inter.right, depth), inserted)
      }
  }
}

///|
fn delete_node(
  node : SmtNode,
  depth : Int,
  path : @ct.Digest32,
) -> (SmtNode, Bool) {
  match node {
    Empty => (Empty, false)
    Leaf(existing) =>
      if existing.path == path {
        (Empty, true)
      } else {
        (Leaf(existing), false)
      }
    Internal(inter) =>
      if smt_path_bit(path, depth) {
        let (new_right, deleted) = delete_node(inter.right, depth + 1, path)
        if !deleted {
          (Internal(inter), false)
        } else {
          (make_internal(inter.left, new_right, depth), true)
        }
      } else {
        let (new_left, deleted) = delete_node(inter.left, depth + 1, path)
        if !deleted {
          (Internal(inter), false)
        } else {
          (make_internal(new_left, inter.right, depth), true)
        }
      }
  }
}

///|
fn lookup_node(
  node : SmtNode,
  depth : Int,
  path : @ct.Digest32,
  raw_key : Bytes,
) -> Bytes? {
  match node {
    Empty => None
    Leaf(l) =>
      if l.path == path && bytes_eq_ct(l.raw_key, raw_key) {
        Some(l.value)
      } else {
        None
      }
    Internal(inter) =>
      if smt_path_bit(path, depth) {
        lookup_node(inter.right, depth + 1, path, raw_key)
      } else {
        lookup_node(inter.left, depth + 1, path, raw_key)
      }
  }
}

///|
fn collect_entries_node(node : SmtNode, out : Array[(Bytes, Bytes)]) -> Unit {
  match node {
    Empty => ()
    Leaf(l) => out.push((l.raw_key, l.value))
    Internal(inter) => {
      collect_entries_node(inter.left, out)
      collect_entries_node(inter.right, out)
    }
  }
}

///|
fn verify_node_integrity(
  node : SmtNode,
  depth : Int,
) -> Result[@ct.Digest32, @ct.ProtocolErrorCode] {
  match node {
    Empty => Ok(smt_empty_table[SMT_LOGICAL_DEPTH - depth])
    Leaf(l) => {
      let expected_path = smt_key_path(l.raw_key)
      if expected_path != l.path {
        return Err(InvalidProof)
      }
      let expected_vh = smt_hash_value(l.value)
      if expected_vh != l.value_hash {
        return Err(InvalidProof)
      }
      let expected_lh = smt_hash_leaf(expected_path, expected_vh)
      if expected_lh != l.leaf_hash {
        return Err(InvalidProof)
      }
      let expected_sub = fold_single_leaf_hash(expected_path, expected_lh, depth)
      if expected_sub != l.subtree_hash {
        return Err(InvalidProof)
      }
      Ok(expected_sub)
    }
    Internal(inter) => {
      let left_h = match verify_node_integrity(inter.left, depth + 1) {
        Ok(h) => h
        Err(e) => return Err(e)
      }
      let right_h = match verify_node_integrity(inter.right, depth + 1) {
        Ok(h) => h
        Err(e) => return Err(e)
      }
      let height = SMT_LOGICAL_DEPTH - depth
      let expected = smt_hash_internal(height, left_h, right_h)
      if expected != inter.hash {
        return Err(InvalidProof)
      }
      Ok(expected)
    }
  }
}

///|
fn clone_node(node : SmtNode) -> SmtNode {
  match node {
    Empty => Empty
    Leaf(l) => Leaf(l)
    Internal(inter) =>
      Internal({
        left: clone_node(inter.left),
        right: clone_node(inter.right),
        hash: inter.hash,
      })
  }
}

///|
/// Non-inclusion witness explaining why a key is absent at depth 256.
#derive(Eq, Debug)
pub(all) enum SmtNonInclusionWitness {
  /// The lookup path reached an empty subtree directly.
  EmptyBranch
  /// The lookup path shared a prefix of length `diverge_depth` with another
  /// single leaf whose path differs at bit `diverge_depth`.
  DifferentLeaf(@ct.Digest32, @ct.Digest32, Int)
}

///|
/// Kind of verified SMT proof.
#derive(Eq, Debug)
pub(all) enum SmtProofKind {
  Inclusion(Bytes)
  NonInclusion(SmtNonInclusionWitness)
}

///|
/// Bitmap-compressed logical-depth-256 Sparse Merkle Tree proof (`SCR-018`).
#derive(Eq, Debug)
pub(all) struct SmtProof {
  version : Int
  key : Bytes
  key_path : @ct.Digest32
  kind : SmtProofKind
  /// 32-byte MSB-first bitmap (`bit d == 1` iff sibling at depth `d` is non-empty).
  non_empty_bitmap : Bytes
  /// Only the non-empty sibling hashes, in strictly ascending depth order `0..255`.
  non_empty_siblings : Array[@ct.Digest32]
}

///|
/// Mutable authenticated SHA-256 Sparse Merkle Tree (logical depth 256).
pub struct SparseMerkleTree {
  priv mut root_node : SmtNode
  priv mut entry_count : Int
  priv mut declared_root_override : @ct.Digest32?
}

///|
/// Create an empty depth-256 Sparse Merkle Tree.
pub fn SparseMerkleTree::empty() -> SparseMerkleTree {
  { root_node: Empty, entry_count: 0, declared_root_override: None }
}

///|
/// Deep-clone the tree for snapshot isolation or staging transactions.
pub fn SparseMerkleTree::clone(self : SparseMerkleTree) -> SparseMerkleTree {
  {
    root_node: clone_node(self.root_node),
    entry_count: self.entry_count,
    declared_root_override: self.declared_root_override,
  }
}

///|
/// Current declared root digest of the tree.
pub fn SparseMerkleTree::root(self : SparseMerkleTree) -> @ct.Digest32 {
  match self.declared_root_override {
    Some(r) => r
    None => node_hash(self.root_node, 0)
  }
}

///|
/// Number of live key-value entries in the tree.
pub fn SparseMerkleTree::len(self : SparseMerkleTree) -> Int {
  self.entry_count
}

///|
/// Insert or update `(key, value)` and return the new root digest.
pub fn SparseMerkleTree::put(
  self : SparseMerkleTree,
  key : Bytes,
  value : Bytes,
) -> @ct.Digest32 {
  let path = smt_key_path(key)
  let (next_root, inserted) = insert_node(self.root_node, 0, path, key, value)
  self.root_node = next_root
  self.declared_root_override = None
  if inserted {
    self.entry_count = self.entry_count + 1
  }
  self.root()
}

///|
/// Delete `key` if present; returns `(was_present, new_root)`.
pub fn SparseMerkleTree::delete(
  self : SparseMerkleTree,
  key : Bytes,
) -> (Bool, @ct.Digest32) {
  let path = smt_key_path(key)
  let (next_root, deleted) = delete_node(self.root_node, 0, path)
  self.root_node = next_root
  self.declared_root_override = None
  if deleted {
    self.entry_count = self.entry_count - 1
  }
  (deleted, self.root())
}

///|
/// Unverified direct lookup (callers requiring `SCR-018` authentication should use `get_verified`).
pub fn SparseMerkleTree::get(self : SparseMerkleTree, key : Bytes) -> Bytes? {
  let path = smt_key_path(key)
  lookup_node(self.root_node, 0, path, key)
}

///|
/// Return all live `(key, value)` pairs sorted canonically by raw key bytes.
pub fn SparseMerkleTree::entries_sorted(
  self : SparseMerkleTree,
) -> Array[(Bytes, Bytes)] {
  let out : Array[(Bytes, Bytes)] = []
  collect_entries_node(self.root_node, out)
  out.sort_by((a, b) => compare_bytes_lex(a.0, b.0))
  out
}

///|
/// Reconstruct a fresh canonical SMT from a list of `(key, value)` entries.
pub fn SparseMerkleTree::from_entries(
  entries : Array[(Bytes, Bytes)],
) -> SparseMerkleTree {
  let tree = SparseMerkleTree::empty()
  for entry in entries {
    let _ = tree.put(entry.0, entry.1)
  }
  tree
}

///|
/// Verify every stored node bottom-up and confirm the recomputed root matches `expected_root` (`SCR-018`).
pub fn SparseMerkleTree::verify_integrity(
  self : SparseMerkleTree,
  expected_root : @ct.Digest32,
) -> Result[Unit, @ct.ProtocolErrorCode] {
  match verify_node_integrity(self.root_node, 0) {
    Ok(computed) =>
      if computed == expected_root && self.root() == expected_root {
        Ok(())
      } else {
        Err(InvalidProof)
      }
    Err(e) => Err(e)
  }
}

///|
/// Generate a canonical logical-depth-256 inclusion or non-inclusion proof for `key`.
pub fn SparseMerkleTree::prove(
  self : SparseMerkleTree,
  key : Bytes,
) -> SmtProof {
  let target_path = smt_key_path(key)
  let siblings = FixedArray::make(SMT_LOGICAL_DEPTH, @ct.Digest32::zero())
  for d = 0; d < SMT_LOGICAL_DEPTH; d = d + 1 {
    siblings[d] = smt_empty_table[SMT_LOGICAL_DEPTH - 1 - d]
  }
  let mut cur = self.root_node
  let mut depth = 0
  let mut kind : SmtProofKind = NonInclusion(EmptyBranch)
  for ;; {
    match cur {
      Empty => {
        kind = NonInclusion(EmptyBranch)
        break
      }
      Leaf(leaf) => {
        if leaf.path == target_path && bytes_eq_ct(leaf.raw_key, key) {
          kind = Inclusion(leaf.value)
        } else {
          let diverge = find_diverge_depth(target_path, leaf.path, depth)
          if diverge < SMT_LOGICAL_DEPTH {
            siblings[diverge] = fold_single_leaf_hash(
              leaf.path,
              leaf.leaf_hash,
              diverge + 1,
            )
            kind = NonInclusion(
              DifferentLeaf(leaf.path, leaf.value_hash, diverge),
            )
          } else {
            kind = NonInclusion(EmptyBranch)
          }
        }
        break
      }
      Internal(inter) => {
        if smt_path_bit(target_path, depth) {
          siblings[depth] = node_hash(inter.left, depth + 1)
          cur = inter.right
        } else {
          siblings[depth] = node_hash(inter.right, depth + 1)
          cur = inter.left
        }
        depth = depth + 1
      }
    }
  }
  let bitmap = FixedArray::make(32, b'\x00')
  let non_empty_siblings : Array[@ct.Digest32] = []
  for d = 0; d < SMT_LOGICAL_DEPTH; d = d + 1 {
    let empty_sib = smt_empty_table[SMT_LOGICAL_DEPTH - 1 - d]
    if siblings[d] != empty_sib {
      let byte_idx = d / 8
      let bit_pos = 7 - d % 8
      bitmap[byte_idx] = (bitmap[byte_idx].to_int() | (1 << bit_pos)).to_byte()
      non_empty_siblings.push(siblings[d])
    }
  }
  {
    version: SMT_PROOF_VERSION,
    key,
    key_path: target_path,
    kind,
    non_empty_bitmap: Bytes::from_array(bitmap),
    non_empty_siblings,
  }
}

///|
/// Verify an SMT inclusion or non-inclusion proof strictly against `trusted_root` (`SCR-018`).
/// Returns `Ok(Some(value))` for valid inclusion, `Ok(None)` for valid non-inclusion,
/// or `Err(InvalidProof)` on any tampering, non-canonical encoding, or root mismatch.
pub fn verify_smt_proof(
  trusted_root : @ct.Digest32,
  proof : SmtProof,
) -> Result[Bytes?, @ct.ProtocolErrorCode] {
  if proof.version != SMT_PROOF_VERSION {
    return Err(InvalidProof)
  }
  if proof.non_empty_bitmap.length() != 32 {
    return Err(InvalidProof)
  }
  let expected_path = smt_key_path(proof.key)
  if expected_path != proof.key_path {
    return Err(InvalidProof)
  }
  let siblings = FixedArray::make(SMT_LOGICAL_DEPTH, @ct.Digest32::zero())
  let mut sib_idx = 0
  for d = 0; d < SMT_LOGICAL_DEPTH; d = d + 1 {
    let empty_sib = smt_empty_table[SMT_LOGICAL_DEPTH - 1 - d]
    let byte_idx = d / 8
    let bit_pos = 7 - d % 8
    let is_set = ((proof.non_empty_bitmap[byte_idx].to_int() >> bit_pos) & 1) ==
      1
    if is_set {
      if sib_idx >= proof.non_empty_siblings.length() {
        return Err(InvalidProof)
      }
      let s = proof.non_empty_siblings[sib_idx]
      // Reject non-canonical proof that explicitly carries an empty hash
      if s == empty_sib {
        return Err(InvalidProof)
      }
      siblings[d] = s
      sib_idx = sib_idx + 1
    } else {
      siblings[d] = empty_sib
    }
  }
  if sib_idx != proof.non_empty_siblings.length() {
    return Err(InvalidProof)
  }
  let (start_hash, result_val) : (@ct.Digest32, Bytes?) = match proof.kind {
    Inclusion(val) => {
      let vh = smt_hash_value(val)
      (smt_hash_leaf(proof.key_path, vh), Some(val))
    }
    NonInclusion(EmptyBranch) => (smt_empty_table[0], None)
    NonInclusion(DifferentLeaf(other_path, other_val_hash, diverge_depth)) => {
      if other_path == proof.key_path {
        return Err(InvalidProof)
      }
      if diverge_depth < 0 || diverge_depth >= SMT_LOGICAL_DEPTH {
        return Err(InvalidProof)
      }
      for d = 0; d < diverge_depth; d = d + 1 {
        if smt_path_bit(proof.key_path, d) != smt_path_bit(other_path, d) {
          return Err(InvalidProof)
        }
      }
      if smt_path_bit(proof.key_path, diverge_depth) ==
        smt_path_bit(other_path, diverge_depth) {
        return Err(InvalidProof)
      }
      let other_leaf_hash = smt_hash_leaf(other_path, other_val_hash)
      let expected_diverge_sib = fold_single_leaf_hash(
        other_path,
        other_leaf_hash,
        diverge_depth + 1,
      )
      if siblings[diverge_depth] != expected_diverge_sib {
        return Err(InvalidProof)
      }
      for d = diverge_depth + 1; d < SMT_LOGICAL_DEPTH; d = d + 1 {
        if siblings[d] != smt_empty_table[SMT_LOGICAL_DEPTH - 1 - d] {
          return Err(InvalidProof)
        }
      }
      (smt_empty_table[0], None)
    }
  }
  let mut cur = start_hash
  let mut d = SMT_LOGICAL_DEPTH - 1
  while d >= 0 {
    let height = SMT_LOGICAL_DEPTH - d
    if smt_path_bit(proof.key_path, d) {
      cur = smt_hash_internal(height, siblings[d], cur)
    } else {
      cur = smt_hash_internal(height, cur, siblings[d])
    }
    d = d - 1
  }
  if cur == trusted_root {
    Ok(result_val)
  } else {
    Err(InvalidProof)
  }
}

///|
/// Verified read against a trusted version root: generates proof and verifies
/// every consulted node up to `trusted_root` (`SCR-018`).
pub fn SparseMerkleTree::get_verified(
  self : SparseMerkleTree,
  key : Bytes,
  trusted_root : @ct.Digest32,
) -> Result[(Bytes?, SmtProof), @ct.ProtocolErrorCode] {
  let proof = self.prove(key)
  match verify_smt_proof(trusted_root, proof) {
    Ok(val_opt) => Ok((val_opt, proof))
    Err(e) => Err(e)
  }
}

///|
/// Canonical binary encoding of an `SmtProof` (`SCR-017`, `SCR-018`).
pub fn encode_smt_proof(proof : SmtProof) -> Bytes {
  let out : Array[Byte] = []
  let push_u32 = (v : Int) => {
    out.push(((v >> 24) & 0xFF).to_byte())
    out.push(((v >> 16) & 0xFF).to_byte())
    out.push(((v >> 8) & 0xFF).to_byte())
    out.push((v & 0xFF).to_byte())
  }
  let push_bytes = (bs : Bytes) => {
    for i = 0; i < bs.length(); i = i + 1 {
      out.push(bs[i])
    }
  }
  push_u32(proof.version)
  push_u32(proof.key.length())
  push_bytes(proof.key)
  push_bytes(proof.key_path.to_bytes())
  match proof.kind {
    Inclusion(val) => {
      out.push(b'\x01')
      push_u32(val.length())
      push_bytes(val)
    }
    NonInclusion(EmptyBranch) => out.push(b'\x02')
    NonInclusion(DifferentLeaf(other_path, other_vh, diverge)) => {
      out.push(b'\x03')
      push_bytes(other_path.to_bytes())
      push_bytes(other_vh.to_bytes())
      push_u32(diverge)
    }
  }
  push_bytes(proof.non_empty_bitmap)
  push_u32(proof.non_empty_siblings.length())
  for sib in proof.non_empty_siblings {
    push_bytes(sib.to_bytes())
  }
  Bytes::from_array(out)
}

///|
fn slice_bytes(src : Bytes, off : Int, len : Int) -> Bytes {
  let arr = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    arr[i] = src[off + i]
  }
  Bytes::from_array(arr)
}

///|
/// Strict canonical decoder for `SmtProof` (rejects trailing bytes, invalid tags,
/// or out-of-bounds lengths per `SCR-017` and `SCR-018`).
pub fn decode_smt_proof(
  raw : Bytes,
  max_bytes? : Int = 1048576,
) -> Result[SmtProof, @ct.ProtocolErrorCode] {
  let n = raw.length()
  if n > max_bytes {
    return Err(SizeLimitExceeded)
  }
  if n < 8 {
    return Err(InvalidEncoding)
  }
  let version = read_u32_be(raw, 0)
  let key_len = read_u32_be(raw, 4)
  if key_len < 0 || key_len > n - 8 {
    return Err(InvalidEncoding)
  }
  let mut off = 8
  let key = slice_bytes(raw, off, key_len)
  off = off + key_len
  if off + 32 + 1 > n {
    return Err(InvalidEncoding)
  }
  let key_path = match @ct.Digest32::from_bytes(slice_bytes(raw, off, 32)) {
    Some(d) => d
    None => return Err(InvalidEncoding)
  }
  off = off + 32
  let kind_tag = raw[off].to_int()
  off = off + 1
  let kind : SmtProofKind = if kind_tag == 1 {
    if off + 4 > n {
      return Err(InvalidEncoding)
    }
    let vlen = read_u32_be(raw, off)
    off = off + 4
    if vlen < 0 || vlen > n - off {
      return Err(InvalidEncoding)
    }
    let val = slice_bytes(raw, off, vlen)
    off = off + vlen
    Inclusion(val)
  } else if kind_tag == 2 {
    NonInclusion(EmptyBranch)
  } else if kind_tag == 3 {
    if off + 32 + 32 + 4 > n {
      return Err(InvalidEncoding)
    }
    let other_path = match @ct.Digest32::from_bytes(slice_bytes(raw, off, 32)) {
      Some(d) => d
      None => return Err(InvalidEncoding)
    }
    off = off + 32
    let other_vh = match @ct.Digest32::from_bytes(slice_bytes(raw, off, 32)) {
      Some(d) => d
      None => return Err(InvalidEncoding)
    }
    off = off + 32
    let diverge = read_u32_be(raw, off)
    off = off + 4
    NonInclusion(DifferentLeaf(other_path, other_vh, diverge))
  } else {
    return Err(InvalidEncoding)
  }
  if off + 32 + 4 > n {
    return Err(InvalidEncoding)
  }
  let non_empty_bitmap = slice_bytes(raw, off, 32)
  off = off + 32
  let sib_count = read_u32_be(raw, off)
  off = off + 4
  if sib_count < 0 || sib_count > SMT_LOGICAL_DEPTH {
    return Err(InvalidEncoding)
  }
  if sib_count * 32 > n - off {
    return Err(InvalidEncoding)
  }
  let non_empty_siblings : Array[@ct.Digest32] = []
  for _i = 0; _i < sib_count; _i = _i + 1 {
    let sib = match @ct.Digest32::from_bytes(slice_bytes(raw, off, 32)) {
      Some(d) => d
      None => return Err(InvalidEncoding)
    }
    non_empty_siblings.push(sib)
    off = off + 32
  }
  if off != n {
    return Err(TrailingBytes)
  }
  Ok({ version, key, key_path, kind, non_empty_bitmap, non_empty_siblings })
}
