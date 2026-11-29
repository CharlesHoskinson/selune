///| Content-addressed and logical identifiers from Architecture Sec 5 & CONTRACTS.md Sec 3.

///| Stable logical identifier of a definition across revisions (`"def:<pkg>/<kind>/<stable-id>"`).
#derive(Debug, Eq, Hash, Compare)
pub struct LogicalDefId {
  raw : String
}

///| Construct a `LogicalDefId` from package, definition kind, and stable id.
pub fn LogicalDefId::make(
  pkg : String,
  kind : String,
  stable_id : String,
) -> LogicalDefId {
  { raw: "def:" + pkg + "/" + kind + "/" + stable_id }
}

///| Parse and validate a `LogicalDefId` string (`"def:<pkg>/<kind>/<stable-id>"`).
pub fn LogicalDefId::parse(raw : String) -> LogicalDefId? {
  if !raw.has_prefix("def:") {
    return None
  }
  let rest = raw[4:].to_owned()
  let parts : Array[String] = rest.split("/").map(fn(v) { v.to_owned() }).collect()
  if parts.length() < 3 {
    return None
  }
  let stable = parts[parts.length() - 1]
  let kind = parts[parts.length() - 2]
  if stable.length() == 0 || kind.length() == 0 || parts[0].length() == 0 {
    return None
  }
  Some({ raw, })
}

///| Return the canonical string form `"def:<pkg>/<kind>/<stable-id>"`.
pub fn LogicalDefId::to_string(self : LogicalDefId) -> String {
  self.raw
}

///| Extract the package portion from a `LogicalDefId`.
pub fn LogicalDefId::pkg(self : LogicalDefId) -> String {
  let rest = self.raw[4:].to_owned()
  let parts : Array[String] = rest.split("/").map(fn(v) { v.to_owned() }).collect()
  if parts.length() < 3 {
    return ""
  }
  let buf = StringBuilder()
  for i = 0; i < parts.length() - 2; i = i + 1 {
    if i > 0 {
      buf.write_string("/")
    }
    buf.write_string(parts[i])
  }
  buf.to_string()
}

///| Extract the definition kind portion from a `LogicalDefId`.
pub fn LogicalDefId::kind(self : LogicalDefId) -> String {
  let rest = self.raw[4:].to_owned()
  let parts : Array[String] = rest.split("/").map(fn(v) { v.to_owned() }).collect()
  if parts.length() < 3 {
    return ""
  }
  parts[parts.length() - 2]
}

///| Extract the stable id portion from a `LogicalDefId`.
pub fn LogicalDefId::stable_id(self : LogicalDefId) -> String {
  let rest = self.raw[4:].to_owned()
  let parts : Array[String] = rest.split("/").map(fn(v) { v.to_owned() }).collect()
  if parts.length() < 3 {
    return ""
  }
  parts[parts.length() - 1]
}

///|
pub impl Show for LogicalDefId with fn output(self, logger) {
  logger.write_string(self.raw)
}

///| Digest of a definition's public surface (`"if:sha256:<hex>"`).
#derive(Debug, Eq, Hash, Compare)
pub struct InterfaceDigest {
  raw : String
}

///| Construct from 64-char hex digest.
pub fn InterfaceDigest::from_hex(hex : String) -> InterfaceDigest {
  { raw: "if:sha256:" + hex }
}

///| Parse and validate `"if:sha256:<hex>"`.
pub fn InterfaceDigest::parse(raw : String) -> InterfaceDigest? {
  if raw.has_prefix("if:sha256:") && is_valid_sha256_hex(raw[10:].to_owned()) {
    Some({ raw, })
  } else {
    None
  }
}

///|
pub fn InterfaceDigest::to_string(self : InterfaceDigest) -> String {
  self.raw
}

///|
pub fn InterfaceDigest::hex(self : InterfaceDigest) -> String {
  self.raw[10:].to_owned()
}

///|
pub impl Show for InterfaceDigest with fn output(self, logger) {
  logger.write_string(self.raw)
}

///| Digest of a definition's canonicalized implementation (`"body:sha256:<hex>"`).
#derive(Debug, Eq, Hash, Compare)
pub struct BodyDigest {
  raw : String
}

///|
pub fn BodyDigest::from_hex(hex : String) -> BodyDigest {
  { raw: "body:sha256:" + hex }
}

///|
pub fn BodyDigest::parse(raw : String) -> BodyDigest? {
  if raw.has_prefix("body:sha256:") && is_valid_sha256_hex(raw[12:].to_owned()) {
    Some({ raw, })
  } else {
    None
  }
}

///|
pub fn BodyDigest::to_string(self : BodyDigest) -> String {
  self.raw
}

///|
pub fn BodyDigest::hex(self : BodyDigest) -> String {
  self.raw[12:].to_owned()
}

///|
pub impl Show for BodyDigest with fn output(self, logger) {
  logger.write_string(self.raw)
}

///| Digest of a definition and its sorted transitive dependency closure (`"cl:sha256:<hex>"`).
#derive(Debug, Eq, Hash, Compare)
pub struct ClosureDigest {
  raw : String
}

///|
pub fn ClosureDigest::from_hex(hex : String) -> ClosureDigest {
  { raw: "cl:sha256:" + hex }
}

///|
pub fn ClosureDigest::parse(raw : String) -> ClosureDigest? {
  if raw.has_prefix("cl:sha256:") && is_valid_sha256_hex(raw[10:].to_owned()) {
    Some({ raw, })
  } else {
    None
  }
}

///|
pub fn ClosureDigest::to_string(self : ClosureDigest) -> String {
  self.raw
}

///|
pub fn ClosureDigest::hex(self : ClosureDigest) -> String {
  self.raw[10:].to_owned()
}

///|
pub impl Show for ClosureDigest with fn output(self, logger) {
  logger.write_string(self.raw)
}

///| Digest of canonicalized `toolchain.lock` (`"tc:sha256:<hex>"`).
#derive(Debug, Eq, Hash, Compare)
pub struct ToolchainDigest {
  raw : String
}

///|
pub fn ToolchainDigest::from_hex(hex : String) -> ToolchainDigest {
  { raw: "tc:sha256:" + hex }
}

///|
pub fn ToolchainDigest::parse(raw : String) -> ToolchainDigest? {
  if raw.has_prefix("tc:sha256:") && is_valid_sha256_hex(raw[10:].to_owned()) {
    Some({ raw, })
  } else {
    None
  }
}

///|
pub fn ToolchainDigest::to_string(self : ToolchainDigest) -> String {
  self.raw
}

///|
pub fn ToolchainDigest::hex(self : ToolchainDigest) -> String {
  self.raw[10:].to_owned()
}

///|
pub impl Show for ToolchainDigest with fn output(self, logger) {
  logger.write_string(self.raw)
}

///| Compute `ToolchainDigest` from LF-normalized UTF-8 contents of `toolchain.lock`
/// (matches `libs/toolchain::canonical_toolchain_digest` so CRLF and LF locks hash identically).
pub fn compute_toolchain_digest(lock_contents : String) -> ToolchainDigest {
  let normalized = lock_contents.replace_all(old="\r\n", new="\n")
  ToolchainDigest::from_hex(sha256_utf8_hex(normalized))
}

///| Git revision identifier: commit OID (`"rev:<git-sha>"`) or tree OID (`"rev:tree:<tree-oid>"`).
#derive(Debug, Eq, Hash, Compare)
pub struct RevisionId {
  raw : String
}

///|
pub fn RevisionId::from_git_sha(git_sha : String) -> RevisionId {
  { raw: "rev:" + git_sha }
}

///| Construct a tree-variant `RevisionId` (`"rev:tree:<tree-oid>"`).
pub fn RevisionId::from_tree_oid(tree_oid : String) -> RevisionId {
  { raw: "rev:tree:" + tree_oid }
}

///|
fn is_valid_git_oid_hex(sha : String) -> Bool {
  if sha.length() < 7 || sha.length() > 64 {
    return false
  }
  for i = 0; i < sha.length(); i = i + 1 {
    let c = sha[i].to_int()
    let ok = (c >= 48 && c <= 57) || (c >= 97 && c <= 102)
    if !ok {
      return false
    }
  }
  true
}

///|
pub fn RevisionId::parse(raw : String) -> RevisionId? {
  if raw.has_prefix("rev:tree:") {
    let oid = raw[9:].to_owned()
    if is_valid_git_oid_hex(oid) {
      Some({ raw, })
    } else {
      None
    }
  } else if raw.has_prefix("rev:") {
    let sha = raw[4:].to_owned()
    if is_valid_git_oid_hex(sha) {
      Some({ raw, })
    } else {
      None
    }
  } else {
    None
  }
}

///| Return true when this `RevisionId` identifies a Git tree OID (`"rev:tree:<oid>"`).
pub fn RevisionId::is_tree(self : RevisionId) -> Bool {
  self.raw.has_prefix("rev:tree:")
}

///|
pub fn RevisionId::to_string(self : RevisionId) -> String {
  self.raw
}

///| Return the underlying Git hex OID (commit SHA or tree OID).
pub fn RevisionId::oid(self : RevisionId) -> String {
  if self.raw.has_prefix("rev:tree:") {
    self.raw[9:].to_owned()
  } else if self.raw.has_prefix("rev:") {
    self.raw[4:].to_owned()
  } else {
    self.raw
  }
}

///|
pub fn RevisionId::git_sha(self : RevisionId) -> String {
  self.oid()
}

///| Return the complete canonical list of all nine identifier types defined in `libs/identity`.
pub fn all_identifier_types() -> Array[String] {
  [
    "LogicalDefId",
    "InterfaceDigest",
    "BodyDigest",
    "ClosureDigest",
    "ToolchainDigest",
    "RevisionId",
    "EvidenceId",
    "ContextPackId",
    "ManifestDigest",
  ]
}

///|
pub impl Show for RevisionId with fn output(self, logger) {
  logger.write_string(self.raw)
}

///| Content-addressed evidence record identifier (`"ev:sha256:<hex>"`).
#derive(Debug, Eq, Hash, Compare)
pub struct EvidenceId {
  raw : String
}

///|
pub fn EvidenceId::from_hex(hex : String) -> EvidenceId {
  { raw: "ev:sha256:" + hex }
}

///|
pub fn EvidenceId::parse(raw : String) -> EvidenceId? {
  if raw.has_prefix("ev:sha256:") && is_valid_sha256_hex(raw[10:].to_owned()) {
    Some({ raw, })
  } else {
    None
  }
}

///|
pub fn EvidenceId::to_string(self : EvidenceId) -> String {
  self.raw
}

///|
pub fn compute_evidence_id(canonical_record_json : String) -> EvidenceId {
  EvidenceId::from_hex(sha256_utf8_hex(canonical_record_json))
}

///|
pub impl Show for EvidenceId with fn output(self, logger) {
  logger.write_string(self.raw)
}

///| Content-addressed context pack identifier (`"ctx:sha256:<hex>"`).
#derive(Debug, Eq, Hash, Compare)
pub struct ContextPackId {
  raw : String
}

///|
pub fn ContextPackId::from_hex(hex : String) -> ContextPackId {
  { raw: "ctx:sha256:" + hex }
}

///|
pub fn ContextPackId::parse(raw : String) -> ContextPackId? {
  if raw.has_prefix("ctx:sha256:") && is_valid_sha256_hex(raw[11:].to_owned()) {
    Some({ raw, })
  } else {
    None
  }
}

///|
pub fn ContextPackId::to_string(self : ContextPackId) -> String {
  self.raw
}

///|
pub fn compute_context_pack_id(canonical_pack_json : String) -> ContextPackId {
  ContextPackId::from_hex(sha256_utf8_hex(canonical_pack_json))
}

///|
pub impl Show for ContextPackId with fn output(self, logger) {
  logger.write_string(self.raw)
}

///| Content-addressed graph manifest identifier (`"man:sha256:<hex>"`).
#derive(Debug, Eq, Hash, Compare)
pub struct ManifestDigest {
  raw : String
}

///|
pub fn ManifestDigest::from_hex(hex : String) -> ManifestDigest {
  { raw: "man:sha256:" + hex }
}

///|
pub fn ManifestDigest::parse(raw : String) -> ManifestDigest? {
  if raw.has_prefix("man:sha256:") && is_valid_sha256_hex(raw[11:].to_owned()) {
    Some({ raw, })
  } else {
    None
  }
}

///|
pub fn ManifestDigest::to_string(self : ManifestDigest) -> String {
  self.raw
}

///|
pub fn compute_manifest_digest(canonical_manifest_json : String) -> ManifestDigest {
  ManifestDigest::from_hex(sha256_utf8_hex(canonical_manifest_json))
}

///|
pub impl Show for ManifestDigest with fn output(self, logger) {
  logger.write_string(self.raw)
}

///| Resolved handle pinning a symbol's logical identity, interface digest, and body digest (Sec 4).
#derive(Debug, Eq)
pub(all) struct SymbolHandle {
  logical : LogicalDefId
  interface : InterfaceDigest
  body : BodyDigest
}

///|
pub impl Show for SymbolHandle with fn output(self, logger) {
  logger.write_string("SymbolHandle(")
  logger.write_string(self.logical.to_string())
  logger.write_string(", ")
  logger.write_string(self.interface.to_string())
  logger.write_string(", ")
  logger.write_string(self.body.to_string())
  logger.write_string(")")
}

///| Registry tracking `LogicalDefId` continuity across recorded `Rename` operations (Sec 5).
pub struct LogicalIdRegistry {
  by_name : Map[String, LogicalDefId]
  mut next_seq : Int
}

///|
pub fn LogicalIdRegistry::new() -> LogicalIdRegistry {
  { by_name: Map([]), next_seq: 1 }
}

///|
fn registry_key(pkg : String, kind : String, name : String) -> String {
  pkg + "::" + kind + "::" + name
}

///| Split `"<pkg>::<kind>::<name>"` on the first two `"::"` separators
/// (preserving any `"::"` inside `<name>`, e.g. `"Type::method"`).
pub fn parse_registry_key(key : String) -> (String, String, String)? {
  let n = key.length()
  let mut first = -1
  let mut i = 0
  while i + 1 < n {
    if key[i] == ':' && key[i + 1] == ':' {
      first = i
      break
    }
    i = i + 1
  }
  if first <= 0 {
    return None
  }
  let mut second = -1
  i = first + 2
  while i + 1 < n {
    if key[i] == ':' && key[i + 1] == ':' {
      second = i
      break
    }
    i = i + 1
  }
  if second <= first + 2 || second + 2 >= n {
    return None
  }
  let pkg = key[0:first].to_owned()
  let kind = key[first + 2:second].to_owned()
  let name = key[second + 2:].to_owned()
  Some((pkg, kind, name))
}

///| Reconstruct a `LogicalIdRegistry` from persisted `(registry_key, LogicalDefId)` entries
/// and the next sequence counter.
pub fn LogicalIdRegistry::from_entries(
  entries : Array[(String, LogicalDefId)],
  next_seq : Int,
) -> LogicalIdRegistry {
  let by_name : Map[String, LogicalDefId] = Map([])
  for pair in entries {
    by_name.set(pair.0, pair.1)
  }
  let seq = if next_seq < 1 { 1 } else { next_seq }
  { by_name, next_seq: seq }
}

///| Return all `(registry_key, LogicalDefId)` pairs sorted lexicographically by key.
pub fn LogicalIdRegistry::entries(
  self : LogicalIdRegistry,
) -> Array[(String, LogicalDefId)] {
  let keys : Array[String] = []
  self.by_name.each(fn(k, _) { keys.push(k) })
  keys.sort()
  let out : Array[(String, LogicalDefId)] = []
  for k in keys {
    match self.by_name.get(k) {
      Some(v) => out.push((k, v))
      None => ()
    }
  }
  out
}

///| Return the current next sequence counter for serialization.
pub fn LogicalIdRegistry::next_sequence(self : LogicalIdRegistry) -> Int {
  self.next_seq
}

///| Look up an existing `LogicalDefId` for `(pkg, kind, name)` without assigning a new one.
pub fn LogicalIdRegistry::lookup(
  self : LogicalIdRegistry,
  pkg : String,
  kind : String,
  name : String,
) -> LogicalDefId? {
  self.by_name.get(registry_key(pkg, kind, name))
}

///| Reverse-lookup the current `(pkg, kind, name)` currently bound to `id`, if present.
pub fn LogicalIdRegistry::find_by_logical_id(
  self : LogicalIdRegistry,
  id : LogicalDefId,
) -> (String, String, String)? {
  let keys : Array[String] = []
  self.by_name.each(fn(k, _) { keys.push(k) })
  keys.sort()
  for k in keys {
    match self.by_name.get(k) {
      Some(v) =>
        if v == id {
          match parse_registry_key(k) {
            Some(triple) => return Some(triple)
            None => ()
          }
        }
      None => ()
    }
  }
  None
}

///| Register or look up a definition by `(pkg, kind, name)`.
pub fn LogicalIdRegistry::get_or_assign(
  self : LogicalIdRegistry,
  pkg : String,
  kind : String,
  name : String,
) -> LogicalDefId {
  let key = registry_key(pkg, kind, name)
  match self.by_name.get(key) {
    Some(existing) => existing
    None => {
      let id = LogicalDefId::make(pkg, kind, name + "#" + self.next_seq.to_string())
      self.next_seq = self.next_seq + 1
      self.by_name.set(key, id)
      id
    }
  }
}

///| Carry an existing `LogicalDefId` across a recorded `Rename` operation.
pub fn LogicalIdRegistry::record_rename(
  self : LogicalIdRegistry,
  pkg : String,
  kind : String,
  old_name : String,
  new_name : String,
) -> LogicalDefId? {
  let old_key = registry_key(pkg, kind, old_name)
  match self.by_name.get(old_key) {
    None => None
    Some(id) => {
      self.by_name.remove(old_key)
      self.by_name.set(registry_key(pkg, kind, new_name), id)
      Some(id)
    }
  }
}

///| Ensure `(pkg, kind, old_name)` has a `LogicalDefId`, then carry it across a
/// recorded `Rename` to `(pkg, kind, new_name)`.
pub fn LogicalIdRegistry::record_rename_or_assign(
  self : LogicalIdRegistry,
  pkg : String,
  kind : String,
  old_name : String,
  new_name : String,
) -> LogicalDefId {
  let id = self.get_or_assign(pkg, kind, old_name)
  let old_key = registry_key(pkg, kind, old_name)
  self.by_name.remove(old_key)
  self.by_name.set(registry_key(pkg, kind, new_name), id)
  id
}

///| Record an unlinked raw text edit removing `old_name` and adding `new_name` (assigns fresh id).
pub fn LogicalIdRegistry::record_unlinked_replace(
  self : LogicalIdRegistry,
  pkg : String,
  kind : String,
  old_name : String,
  new_name : String,
) -> LogicalDefId {
  let old_key = registry_key(pkg, kind, old_name)
  self.by_name.remove(old_key)
  let id = LogicalDefId::make(pkg, kind, new_name + "#" + self.next_seq.to_string())
  self.next_seq = self.next_seq + 1
  self.by_name.set(registry_key(pkg, kind, new_name), id)
  id
}
