///|
/// Normalize `.mbti` interface content to canonical LF with trailing newline.
pub fn normalize_mbti(content : String) -> String {
  let lf = canonicalize_text_lf(content)
  if lf.is_empty() || lf.has_suffix("\n") {
    lf
  } else {
    lf + "\n"
  }
}

///|
/// Compute canonical SHA-256 digest of a `.mbti` file (`"sha256:<hex>"`).
pub fn mbti_digest(content : String) -> String {
  "sha256:" + sha256_utf8_hex(normalize_mbti(content))
}

///|
/// Parse compiler-generated `pkg.generated.mbti` sections into a structured summary.
pub fn parse_mbti(content : String) -> MbtiSummary {
  let normalized = normalize_mbti(content)
  let mut pkg = ""
  let imports : Array[String] = []
  let values : Array[String] = []
  let errors : Array[String] = []
  let types : Array[String] = []
  let aliases : Array[String] = []
  let traits : Array[String] = []
  let mut section = ""
  let mut in_import = false
  for line_v in normalized.split("\n") {
    let trimmed = line_v.trim().to_owned()
    if trimmed.is_empty() {
      continue
    }
    if trimmed.strip_prefix("package \"") is Some(r1) &&
      r1.strip_suffix("\"") is Some(p) {
      pkg = p.to_owned()
      continue
    }
    if trimmed == "import {" {
      in_import = true
      continue
    }
    if in_import {
      if trimmed == "}" {
        in_import = false
      } else {
        let cleaned = trimmed.trim_end(chars=",").trim(chars="\"").to_owned()
        if !cleaned.is_empty() {
          imports.push(cleaned)
        }
      }
      continue
    }
    if trimmed == "// Values" {
      section = "values"
      continue
    } else if trimmed == "// Errors" {
      section = "errors"
      continue
    } else if trimmed == "// Types and methods" {
      section = "types"
      continue
    } else if trimmed == "// Type aliases" {
      section = "aliases"
      continue
    } else if trimmed == "// Traits" {
      section = "traits"
      continue
    } else if trimmed.has_prefix("//") {
      continue
    }
    match section {
      "values" => values.push(trimmed)
      "errors" => errors.push(trimmed)
      "types" => types.push(trimmed)
      "aliases" => aliases.push(trimmed)
      "traits" => traits.push(trimmed)
      _ => ()
    }
  }
  { pkg, imports, values, errors, types, aliases, traits, }
}
