///|
/// Parsed fields from the repository's canonical `toolchain.lock` TOML.
#derive(Debug, Eq)
pub(all) struct ToolchainLock {
  arch : String
  toolchain : String
  core : String
  moon : String
  moonc : String
  moonrun : String
  x : String
  x_checksum : String
  why3 : String
  solvers : Array[String]
  tree_sitter_moonbit : String
  moonbit_parser : String
  moonbit_agent_guide : String
  tree_sitter_cli : String
  fact_extractor : String
  fact_schema : String
  quint : String
  graphify : String
  sqlite3 : String
  bubblewrap : String
  clang : String
  node : String
  python : String
}

///|
/// Compute lowercase hex SHA-256 of UTF-8 encoded string bytes.
pub fn sha256_utf8_hex(input : String) -> String {
  let bytes = @utf8.encode(input)
  @crypto.bytes_to_hex_string(@crypto.sha256(bytes))
}

///|
/// Normalize line endings to LF so lock digests are OS-independent.
pub fn canonicalize_text_lf(input : String) -> String {
  input.replace_all(old="\r\n", new="\n")
}

///|
/// Compute canonical `ToolchainDigest` (`"tc:sha256:<hex>"`) of `toolchain.lock`.
pub fn canonical_toolchain_digest(lock_text : String) -> String {
  let normalized = canonicalize_text_lf(lock_text)
  "tc:sha256:" + sha256_utf8_hex(normalized)
}

///|
fn unquote_toml_string(raw : String) -> String raise ToolchainParseError {
  let s = raw.trim().to_owned()
  guard s.strip_prefix("\"") is Some(rest) else {
    raise InvalidLock(msg="expected quoted TOML string, got: " + s)
  }
  guard rest.strip_suffix("\"") is Some(inner) else {
    raise InvalidLock(msg="unterminated TOML string: " + s)
  }
  inner.to_owned()
}

///|
fn parse_toml_string_array(
  raw : String,
) -> Array[String] raise ToolchainParseError {
  let s = raw.trim().to_owned()
  guard s.strip_prefix("[") is Some(rest) else {
    raise InvalidLock(msg="expected TOML array, got: " + s)
  }
  guard rest.strip_suffix("]") is Some(inner_v) else {
    raise InvalidLock(msg="unterminated TOML array: " + s)
  }
  let inner = inner_v.trim().to_owned()
  let items : Array[String] = []
  if inner.is_empty() {
    return items
  }
  for part in inner.split(",") {
    let p = part.trim().to_owned()
    if !p.is_empty() {
      items.push(unquote_toml_string(p))
    }
  }
  items
}

///|
fn require_key(
  table : Map[String, String],
  key : String,
) -> String raise ToolchainParseError {
  match table.get(key) {
    Some(v) => v
    None => raise InvalidLock(msg="missing required lock key: " + key)
  }
}

///|
/// Parse canonical `toolchain.lock` TOML into a strongly-typed `ToolchainLock`.
pub fn parse_toolchain_lock(
  toml_text : String,
) -> ToolchainLock raise ToolchainParseError {
  let kv : Map[String, String] = Map([])
  let mut section = ""
  let normalized = canonicalize_text_lf(toml_text)
  for line_v in normalized.split("\n") {
    let line = line_v.trim().to_owned()
    if line.is_empty() || line.has_prefix("#") {
      continue
    }
    if line.has_prefix("[") && line.has_suffix("]") {
      guard line.strip_prefix("[") is Some(r1) &&
        r1.strip_suffix("]") is Some(sec) else {
        raise InvalidLock(msg="malformed section header: " + line)
      }
      section = sec.trim().to_owned()
      continue
    }
    guard line.split_once("=") is Some((k_v, v_v)) else {
      raise InvalidLock(msg="expected key = value line, got: " + line)
    }
    let key = k_v.trim().to_owned()
    let val = v_v.trim().to_owned()
    let full_key = if section.is_empty() { key } else { section + "." + key }
    kv[full_key] = val
  }
  let arch_val = match kv.get("moonbit.arch") {
    Some(raw) => unquote_toml_string(raw)
    None =>
      match kv.get("moonbit.arches") {
        Some(raw_arches) => {
          let arches = parse_toml_string_array(raw_arches)
          if arches.is_empty() {
            raise InvalidLock(msg="missing required lock key: moonbit.arch")
          }
          arches.join(",")
        }
        None => raise InvalidLock(msg="missing required lock key: moonbit.arch")
      }
  }
  {
    arch: arch_val,
    toolchain: unquote_toml_string(require_key(kv, "moonbit.toolchain")),
    core: unquote_toml_string(require_key(kv, "moonbit.core")),
    moon: unquote_toml_string(require_key(kv, "moonbit.moon")),
    moonc: unquote_toml_string(require_key(kv, "moonbit.moonc")),
    moonrun: unquote_toml_string(require_key(kv, "moonbit.moonrun")),
    x: unquote_toml_string(require_key(kv, "moonbit.x")),
    x_checksum: unquote_toml_string(require_key(kv, "moonbit.x_checksum")),
    why3: unquote_toml_string(require_key(kv, "verification.why3")),
    solvers: parse_toml_string_array(require_key(kv, "verification.solvers")),
    tree_sitter_moonbit: unquote_toml_string(
      require_key(kv, "syntax.tree_sitter_moonbit"),
    ),
    moonbit_parser: unquote_toml_string(
      require_key(kv, "syntax.moonbit_parser"),
    ),
    moonbit_agent_guide: unquote_toml_string(
      require_key(kv, "syntax.moonbit_agent_guide"),
    ),
    tree_sitter_cli: unquote_toml_string(
      require_key(kv, "syntax.tree_sitter_cli"),
    ),
    fact_extractor: unquote_toml_string(
      require_key(kv, "platform.fact_extractor"),
    ),
    fact_schema: unquote_toml_string(require_key(kv, "platform.fact_schema")),
    quint: unquote_toml_string(require_key(kv, "platform.quint")),
    graphify: unquote_toml_string(require_key(kv, "platform.graphify")),
    sqlite3: unquote_toml_string(require_key(kv, "platform.sqlite3")),
    bubblewrap: unquote_toml_string(require_key(kv, "platform.bubblewrap")),
    clang: unquote_toml_string(require_key(kv, "platform.clang")),
    node: unquote_toml_string(require_key(kv, "platform.node")),
    python: match kv.get("platform.python") {
      Some(raw) => unquote_toml_string(raw)
      None => ""
    },
  }
}
