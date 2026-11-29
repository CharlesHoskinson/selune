///| InterfaceDigest canonicalization (`mbt-interface/1`, Architecture Sec 5).
/// Hashes canonical `.mbti` signature, visibility, attributes/derives, and package trait coherence set.

///| Extract leading `#attr(...)` tokens as normalized strings and return remaining slice index.
fn extract_sorted_attributes(tokens : Array[Token]) -> (Array[String], Int) {
  let attrs : Array[String] = []
  let mut i = 0
  let n = tokens.length()
  while i < n && tokens[i].kind == AttrPrefix {
    let buf = StringBuilder()
    buf.write_string("#")
    i = i + 1
    if i < n {
      buf.write_string(tokens[i].text)
      i = i + 1
      // Handle qualified attribute name like #foo.bar
      while i + 1 < n && tokens[i].text == "." {
        buf.write_string(".")
        buf.write_string(tokens[i + 1].text)
        i = i + 2
      }
      // Handle parenthesized attribute payload #derive(Show, Eq)
      if i < n && tokens[i].text == "(" {
        let start_paren = i
        let mut depth = 0
        while i < n {
          if tokens[i].text == "(" {
            depth = depth + 1
          } else if tokens[i].text == ")" {
            depth = depth - 1
            if depth == 0 {
              i = i + 1
              break
            }
          }
          i = i + 1
        }
        // Special-case #derive(...) so item order is canonicalized
        let attr_name = buf.to_string()
        if attr_name == "#derive" && i > start_paren + 2 {
          let items = collect_comma_items(tokens, start_paren + 1, i - 1)
          let sorted_items = sort_dedup(items)
          buf.write_string("(")
          for k = 0; k < sorted_items.length(); k = k + 1 {
            if k > 0 {
              buf.write_string(",")
            }
            buf.write_string(sorted_items[k])
          }
          buf.write_string(")")
        } else {
          for k = start_paren; k < i; k = k + 1 {
            if k > start_paren {
              buf.write_string(" ")
            }
            buf.write_string(tokens[k].text)
          }
        }
      }
    }
    attrs.push(buf.to_string())
  }
  (sort_dedup(attrs), i)
}

///| Split a token slice `[start, end)` on top-level commas and join each item canonically.
fn collect_comma_items(
  tokens : Array[Token],
  start : Int,
  end : Int,
) -> Array[String] {
  let items : Array[String] = []
  let mut cur = StringBuilder()
  let mut depth = 0
  let mut has_tok = false
  for i = start; i < end; i = i + 1 {
    let t = tokens[i].text
    if t == "(" || t == "[" || t == "{" {
      depth = depth + 1
    } else if t == ")" || t == "]" || t == "}" {
      depth = depth - 1
    }
    if depth == 0 && t == "," {
      if has_tok {
        items.push(cur.to_string())
        cur = StringBuilder()
        has_tok = false
      }
    } else {
      if has_tok {
        cur.write_string(" ")
      }
      cur.write_string(t)
      has_tok = true
    }
  }
  if has_tok {
    items.push(cur.to_string())
  }
  items
}

///| Canonicalize a single function parameter slice:
/// - Positional `x : Int` -> `Int` (positional param names do not belong to `.mbti` interface!)
/// - Positional `Int` -> `Int`
/// - Labeled `x~ : Int` -> `x ~ : Int` (external label preserved!)
/// - Optional `x? : Int` -> `x ? : Int` (external label preserved!)
fn canonicalize_fn_param(tokens : Array[Token], start : Int, end : Int) -> String {
  if start >= end {
    return ""
  }
  let mut s = start
  // Strip leading `mut` on positional param if followed by `name : Type`
  let has_mut = tokens[s].text == "mut"
  if has_mut && s + 1 < end {
    s = s + 1
  }
  // Check unlabeled positional `ident : Type` (where next token after ident is `:`, NOT `~` or `?`)
  let effective_start = if s + 1 < end &&
    (tokens[s].kind == LowerIdent || tokens[s].text == "self" || tokens[s].text == "_") &&
    tokens[s + 1].text == ":" {
    s + 2
  } else {
    start
  }
  let buf = StringBuilder()
  for i = effective_start; i < end; i = i + 1 {
    if i > effective_start {
      buf.write_string(" ")
    }
    buf.write_string(tokens[i].text)
  }
  buf.to_string()
}

///| Canonicalize a `.mbti` declaration entry (or signature header).
/// Ignores comments, whitespace, formatting, and positional parameter names.
/// Preserves visibility, signature types, labeled params, async/raise modifiers,
/// struct fields, enum variants, trait methods, and sorted attributes/derives.
pub fn canonicalize_interface_entry(raw_entry : String) -> String {
  let tokens = lex_moonbit(raw_entry)
  if tokens.length() == 0 {
    return ""
  }
  let (attrs, start_idx) = extract_sorted_attributes(tokens)
  let out = StringBuilder()
  for a in attrs {
    out.write_string(a)
    out.write_string("\n")
  }
  let n = tokens.length()
  let mut i = start_idx
  let mut seen_fn_kw = false
  let mut handled_fn_params = false
  let mut first_body_tok = true
  while i < n {
    let tok = tokens[i]
    // Canonicalize trailing `derive(A, B)` in sorted order
    if tok.text == "derive" && i + 1 < n && tokens[i + 1].text == "(" {
      let mut j = i + 2
      let mut depth = 1
      while j < n && depth > 0 {
        if tokens[j].text == "(" {
          depth = depth + 1
        } else if tokens[j].text == ")" {
          depth = depth - 1
          if depth == 0 {
            break
          }
        }
        j = j + 1
      }
      let items = sort_dedup(collect_comma_items(tokens, i + 2, j))
      if !(first_body_tok) {
        out.write_string(" ")
      }
      first_body_tok = false
      out.write_string("derive ( ")
      for k = 0; k < items.length(); k = k + 1 {
        if k > 0 {
          out.write_string(" , ")
        }
        out.write_string(items[k])
      }
      out.write_string(" )")
      i = j + 1
      continue
    }
    if tok.text == "fn" {
      seen_fn_kw = true
    }
    // Canonicalize function parameter list `(...)` to erase unlabeled positional names
    if seen_fn_kw && !(handled_fn_params) && tok.text == "(" {
      handled_fn_params = true
      let mut j = i + 1
      let mut depth = 1
      while j < n && depth > 0 {
        if tokens[j].text == "(" {
          depth = depth + 1
        } else if tokens[j].text == ")" {
          depth = depth - 1
          if depth == 0 {
            break
          }
        }
        j = j + 1
      }
      if !(first_body_tok) {
        out.write_string(" ")
      }
      first_body_tok = false
      out.write_string("(")
      // Split parameters on depth-0 commas
      let mut pstart = i + 1
      let mut pdepth = 0
      let mut param_idx = 0
      for k = i + 1; k <= j; k = k + 1 {
        let is_end = k == j
        let is_comma = !(is_end) && pdepth == 0 && tokens[k].text == ","
        if !(is_end) {
          let kt = tokens[k].text
          if kt == "(" || kt == "[" || kt == "{" {
            pdepth = pdepth + 1
          } else if kt == ")" || kt == "]" || kt == "}" {
            pdepth = pdepth - 1
          }
        }
        if is_end || is_comma {
          if k > pstart {
            if param_idx > 0 {
              out.write_string(" , ")
            } else {
              out.write_string(" ")
            }
            out.write_string(canonicalize_fn_param(tokens, pstart, k))
            param_idx = param_idx + 1
          }
          pstart = k + 1
        }
      }
      if param_idx > 0 {
        out.write_string(" ")
      }
      out.write_string(")")
      i = j + 1
      continue
    }
    // Drop optional `;` between struct/enum members for formatting invariance, normalizing to `;`
    if !(first_body_tok) {
      out.write_string(" ")
    }
    first_body_tok = false
    out.write_string(tok.text)
    i = i + 1
  }
  out.to_string()
}

///| Canonicalize, deduplicate, and sort a package's trait coherence `impl` set.
pub fn canonicalize_trait_coherence_set(
  impls : Array[String],
) -> Array[String] {
  let canon : Array[String] = []
  for imp in impls {
    let c = canonicalize_interface_entry(imp)
    if c.length() > 0 {
      canon.push(c)
    }
  }
  sort_dedup(canon)
}

///| Compute `InterfaceDigest` (`"if:sha256:<hex>"`) from a `.mbti` entry and
/// the enclosing package's trait coherence `impl` set (Sec 5).
pub fn compute_interface_digest(
  mbti_entry : String,
  trait_coherence_set? : Array[String] = [],
) -> InterfaceDigest {
  let canon_entry = canonicalize_interface_entry(mbti_entry)
  let sorted_impls = canonicalize_trait_coherence_set(trait_coherence_set)
  let payload = StringBuilder()
  payload.write_string("entry:")
  payload.write_string(canon_entry)
  payload.write_string("\ncoherence_count:")
  payload.write_string(sorted_impls.length().to_string())
  for imp in sorted_impls {
    payload.write_string("\nimpl:")
    payload.write_string(imp)
  }
  InterfaceDigest::from_hex(sha256_domain_hex("mbt-interface/1", payload.to_string()))
}

///| Compute a package-level `InterfaceDigest` from a complete `.mbti` file.
/// Splits top-level statements, sorts declarations and `impl` coherence entries,
/// and ignores comment headers and blank lines.
pub fn compute_package_interface_digest(mbti_content : String) -> InterfaceDigest {
  let lines : Array[String] = mbti_content
    .split("\n")
    .map(fn(v) { v.to_owned() })
    .collect()
  let decls : Array[String] = []
  let impls : Array[String] = []
  let mut pkg_line = ""
  let mut cur = StringBuilder()
  let mut brace_depth = 0
  let mut in_block = false
  for raw_line in lines {
    let trimmed = raw_line.trim(chars=" \t\r").to_owned()
    if trimmed.length() == 0 || trimmed.has_prefix("//") {
      if !(in_block) {
        continue
      }
    }
    if !(in_block) && trimmed.has_prefix("package ") {
      pkg_line = canonicalize_interface_entry(trimmed)
      continue
    }
    if !(in_block) {
      cur = StringBuilder()
      in_block = true
    } else {
      cur.write_string("\n")
    }
    cur.write_string(trimmed)
    // Track brace depth ignoring comments
    let toks = lex_moonbit(trimmed)
    for t in toks {
      if t.text == "{" {
        brace_depth = brace_depth + 1
      } else if t.text == "}" {
        brace_depth = brace_depth - 1
      }
    }
    // Keep attributes attached to the following declaration
    let is_attr_only = trimmed.has_prefix("#") && brace_depth == 0
    if brace_depth <= 0 && !(is_attr_only) {
      let item = canonicalize_interface_entry(cur.to_string())
      if item.length() > 0 {
        if item.has_prefix("pub impl ") || item.has_prefix("impl ") {
          impls.push(item)
        } else {
          decls.push(item)
        }
      }
      in_block = false
      brace_depth = 0
    }
  }
  let sorted_decls = sort_dedup(decls)
  let sorted_impls = sort_dedup(impls)
  let payload = StringBuilder()
  payload.write_string("pkg:")
  payload.write_string(pkg_line)
  payload.write_string("\ndecl_count:")
  payload.write_string(sorted_decls.length().to_string())
  for d in sorted_decls {
    payload.write_string("\ndecl:")
    payload.write_string(d)
  }
  payload.write_string("\ncoherence_count:")
  payload.write_string(sorted_impls.length().to_string())
  for imp in sorted_impls {
    payload.write_string("\nimpl:")
    payload.write_string(imp)
  }
  InterfaceDigest::from_hex(
    sha256_domain_hex("mbt-pkg-interface/1", payload.to_string()),
  )
}
