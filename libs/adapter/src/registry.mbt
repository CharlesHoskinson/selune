///| Pure MoonBit 1.0 RC1 Adapter Registry, extension resolver, and JSON emitters.

///|
pub fn AdapterRegistry::new() -> AdapterRegistry {
  { languages: [], libraries: [], agents: [] }
}

///|
pub fn normalize_extension(raw : String) -> String {
  let trimmed = raw.trim().to_owned()
  if trimmed.length() == 0 {
    ""
  } else if trimmed.has_prefix(".") {
    trimmed
  } else {
    "." + trimmed
  }
}

///|
pub fn AdapterRegistry::has_adapter_id(
  self : AdapterRegistry,
  id : String,
) -> Bool {
  for i = 0; i < self.languages.length(); i = i + 1 {
    if self.languages[i].adapter_id == id {
      return true
    }
  }
  for i = 0; i < self.libraries.length(); i = i + 1 {
    if self.libraries[i].adapter_id == id {
      return true
    }
  }
  for i = 0; i < self.agents.length(); i = i + 1 {
    if self.agents[i].adapter_id == id {
      return true
    }
  }
  false
}

///|
pub fn AdapterRegistry::register_language(
  self : AdapterRegistry,
  adapter : LanguageAdapter,
) -> Result[Unit, String] {
  if self.has_adapter_id(adapter.adapter_id) {
    return Err("duplicate adapter_id: " + adapter.adapter_id)
  }
  self.languages.push(adapter)
  Ok(())
}

///|
pub fn AdapterRegistry::register_library(
  self : AdapterRegistry,
  adapter : LibraryAdapter,
) -> Result[Unit, String] {
  if self.has_adapter_id(adapter.adapter_id) {
    return Err("duplicate adapter_id: " + adapter.adapter_id)
  }
  self.libraries.push(adapter)
  Ok(())
}

///|
pub fn AdapterRegistry::register_agent(
  self : AdapterRegistry,
  adapter : AgentAdapter,
) -> Result[Unit, String] {
  if self.has_adapter_id(adapter.adapter_id) {
    return Err("duplicate adapter_id: " + adapter.adapter_id)
  }
  self.agents.push(adapter)
  Ok(())
}

///|
pub fn AdapterRegistry::register_parsed(
  self : AdapterRegistry,
  parsed : ParsedAdapter,
) -> Result[Unit, String] {
  match parsed {
    Lang(la) => self.register_language(la)
    Lib(lb) => self.register_library(lb)
    Agent(ag) => self.register_agent(ag)
  }
}

///|
pub fn AdapterRegistry::find_agent(
  self : AdapterRegistry,
  cli_or_id : String,
) -> AgentAdapter? {
  for i = 0; i < self.agents.length(); i = i + 1 {
    let a = self.agents[i]
    if a.cli == cli_or_id || a.adapter_id == cli_or_id {
      return Some(a)
    }
  }
  None
}

///|
pub fn AdapterRegistry::find_language(
  self : AdapterRegistry,
  lang_or_id : String,
) -> LanguageAdapter? {
  for i = 0; i < self.languages.length(); i = i + 1 {
    let a = self.languages[i]
    if a.language == lang_or_id || a.adapter_id == lang_or_id {
      return Some(a)
    }
  }
  None
}

///|
pub fn AdapterRegistry::find_library(
  self : AdapterRegistry,
  lib_or_id : String,
) -> LibraryAdapter? {
  for i = 0; i < self.libraries.length(); i = i + 1 {
    let a = self.libraries[i]
    if a.library == lib_or_id || a.adapter_id == lib_or_id {
      return Some(a)
    }
  }
  None
}

///|
pub fn lexical_compare_str(a : String, b : String) -> Int {
  let la = a.length()
  let lb = b.length()
  let min_len = if la < lb { la } else { lb }
  for i = 0; i < min_len; i = i + 1 {
    let ca = a[i].to_int()
    let cb = b[i].to_int()
    if ca != cb {
      return ca - cb
    }
  }
  la - lb
}

///|
/// Resolve a file extension (e.g. ".mbt", ".rs", "ts") to all matching language adapters,
/// deterministically ordered by trust tier (Tier A -> Tier B -> Tier C) then adapter_id.
pub fn AdapterRegistry::resolve_extension(
  self : AdapterRegistry,
  raw_ext : String,
) -> Array[LanguageAdapter] {
  let ext = normalize_extension(raw_ext)
  let matches : Array[LanguageAdapter] = []
  if ext.length() == 0 {
    return matches
  }
  for i = 0; i < self.languages.length(); i = i + 1 {
    let a = self.languages[i]
    for j = 0; j < a.extensions.length(); j = j + 1 {
      if a.extensions[j] == ext {
        matches.push(a)
        break
      }
    }
  }
  matches.sort_by(fn(a, b) {
    let pa = a.trust_tier.priority()
    let pb = b.trust_tier.priority()
    if pa != pb {
      pa - pb
    } else {
      lexical_compare_str(a.adapter_id, b.adapter_id)
    }
  })
  matches
}

///|
/// RFC 8259 compliant JSON string escaping.
pub fn escape_json(s : String) -> String {
  let hex : FixedArray[Char] = [
    '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e',
    'f',
  ]
  let buf = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let code = s[i].to_int()
    if code == 34 {
      buf.write_string("\\\"")
    } else if code == 92 {
      buf.write_string("\\\\")
    } else if code == 8 {
      buf.write_string("\\b")
    } else if code == 12 {
      buf.write_string("\\f")
    } else if code == 10 {
      buf.write_string("\\n")
    } else if code == 13 {
      buf.write_string("\\r")
    } else if code == 9 {
      buf.write_string("\\t")
    } else if code < 32 {
      buf.write_string("\\u00")
      buf.write_char(hex[(code >> 4) & 0xF])
      buf.write_char(hex[code & 0xF])
    } else {
      buf.write_char(code.unsafe_to_char())
    }
  }
  buf.to_string()
}

///|
fn write_json_string_array(buf : StringBuilder, items : Array[String]) -> Unit {
  buf.write_char('[')
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_char('"')
    buf.write_string(escape_json(items[i]))
    buf.write_char('"')
  }
  buf.write_char(']')
}

///|
pub fn report_to_json(rep : ValidationReport) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"ok\":")
  buf.write_string(if rep.ok { "true" } else { "false" })
  buf.write_string(",\"path\":\"")
  buf.write_string(escape_json(rep.path))
  buf.write_string("\",\"kind\":\"")
  buf.write_string(escape_json(rep.kind))
  buf.write_string("\",\"adapter_id\":\"")
  buf.write_string(escape_json(rep.adapter_id))
  buf.write_string("\",\"digest\":\"")
  buf.write_string(escape_json(rep.digest))
  buf.write_string("\",\"errors\":[")
  for i = 0; i < rep.errors.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let e = rep.errors[i]
    buf.write_string("{\"code\":\"")
    buf.write_string(escape_json(e.code))
    buf.write_string("\",\"field\":\"")
    buf.write_string(escape_json(e.field))
    buf.write_string("\",\"message\":\"")
    buf.write_string(escape_json(e.message))
    buf.write_string("\"}")
  }
  buf.write_string("]}")
  buf.to_string()
}

///|
pub fn language_adapter_to_json(a : LanguageAdapter) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"adapter_id\":\"")
  buf.write_string(escape_json(a.adapter_id))
  buf.write_string("\",\"language\":\"")
  buf.write_string(escape_json(a.language))
  buf.write_string("\",\"display_name\":\"")
  buf.write_string(escape_json(a.display_name))
  buf.write_string("\",\"version\":\"")
  buf.write_string(escape_json(a.version))
  buf.write_string("\",\"trust_tier\":\"")
  buf.write_string(a.trust_tier.as_str())
  buf.write_string("\",\"default_provenance\":\"")
  buf.write_string(escape_json(a.default_provenance))
  buf.write_string("\",\"extensions\":")
  write_json_string_array(buf, a.extensions)
  buf.write_string(",\"lsp_command\":\"")
  buf.write_string(escape_json(a.lsp_command))
  buf.write_string("\",\"digest\":\"")
  buf.write_string(escape_json(a.raw_sha256))
  buf.write_string("\"}")
  buf.to_string()
}

///|
pub fn library_adapter_to_json(a : LibraryAdapter) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"adapter_id\":\"")
  buf.write_string(escape_json(a.adapter_id))
  buf.write_string("\",\"library\":\"")
  buf.write_string(escape_json(a.library))
  buf.write_string("\",\"display_name\":\"")
  buf.write_string(escape_json(a.display_name))
  buf.write_string("\",\"library_version_pin\":\"")
  buf.write_string(escape_json(a.library_version_pin))
  buf.write_string("\",\"source_kind\":\"")
  buf.write_string(escape_json(a.source_kind))
  buf.write_string("\",\"languages\":")
  write_json_string_array(buf, a.languages)
  buf.write_string(",\"authoritative_commit_gate\":")
  buf.write_string(
    if a.trust_boundary.authoritative_commit_gate { "true" } else { "false" },
  )
  buf.write_string(",\"prompt_injection_filter\":")
  buf.write_string(
    if a.trust_boundary.prompt_injection_filter { "true" } else { "false" },
  )
  buf.write_string(",\"digest\":\"")
  buf.write_string(escape_json(a.raw_sha256))
  buf.write_string("\"}")
  buf.to_string()
}

///|
pub fn agent_adapter_to_json(a : AgentAdapter) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"adapter_id\":\"")
  buf.write_string(escape_json(a.adapter_id))
  buf.write_string("\",\"cli\":\"")
  buf.write_string(escape_json(a.cli))
  buf.write_string("\",\"vendor\":\"")
  buf.write_string(escape_json(a.vendor))
  buf.write_string("\",\"display_name\":\"")
  buf.write_string(escape_json(a.display_name))
  buf.write_string("\",\"version\":\"")
  buf.write_string(escape_json(a.version))
  buf.write_string("\",\"mcp_server_name\":\"")
  buf.write_string(escape_json(a.mcp_server_name))
  buf.write_string("\",\"mcp_transports\":")
  write_json_string_array(buf, a.mcp_transports)
  buf.write_string(",\"mcp_mode\":\"")
  buf.write_string(escape_json(a.mcp_mode))
  buf.write_string("\",\"mcp_protocol_version\":\"")
  buf.write_string(escape_json(a.mcp_protocol_version))
  buf.write_string("\",\"hooks_supported\":")
  buf.write_string(if a.hooks_supported { "true" } else { "false" })
  buf.write_string(",\"hooks_payload_casing\":\"")
  buf.write_string(escape_json(a.hooks_payload_casing))
  buf.write_string("\",\"install_script\":\"")
  buf.write_string(escape_json(a.install_script))
  buf.write_string("\",\"digest\":\"")
  buf.write_string(escape_json(a.raw_sha256))
  buf.write_string("\"}")
  buf.to_string()
}

///|
pub fn AdapterRegistry::list_summary_json(self : AdapterRegistry) -> String {
  let langs : Array[LanguageAdapter] = []
  for i = 0; i < self.languages.length(); i = i + 1 {
    langs.push(self.languages[i])
  }
  langs.sort_by(fn(a, b) { lexical_compare_str(a.adapter_id, b.adapter_id) })

  let libs : Array[LibraryAdapter] = []
  for i = 0; i < self.libraries.length(); i = i + 1 {
    libs.push(self.libraries[i])
  }
  libs.sort_by(fn(a, b) { lexical_compare_str(a.adapter_id, b.adapter_id) })

  let ags : Array[AgentAdapter] = []
  for i = 0; i < self.agents.length(); i = i + 1 {
    ags.push(self.agents[i])
  }
  ags.sort_by(fn(a, b) { lexical_compare_str(a.adapter_id, b.adapter_id) })

  let buf = StringBuilder()
  buf.write_string("{\"language_adapters\":[")
  for i = 0; i < langs.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_string(language_adapter_to_json(langs[i]))
  }
  buf.write_string("],\"library_adapters\":[")
  for i = 0; i < libs.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_string(library_adapter_to_json(libs[i]))
  }
  buf.write_string("],\"agent_adapters\":[")
  for i = 0; i < ags.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_string(agent_adapter_to_json(ags[i]))
  }
  buf.write_string("]}")
  buf.to_string()
}
