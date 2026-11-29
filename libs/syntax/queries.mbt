///| High-level query and edit-target anchor utilities over `SyntaxExtract`
/// for downstream `libs/identity`, `libs/facts`, `libs/edit`, and `libs/policy`.

///| Look up a declaration by exact name (e.g. `"verify"` or `"Token::is_fresh"`).
pub fn find_declaration(ex : SyntaxExtract, name : String) -> DeclInfo? {
  for d in ex.declarations {
    if d.name == name {
      return Some(d)
    }
  }
  None
}

///| Filter declarations by kind (`"fn"`, `"method"`, `"struct"`, `"impl_decl"`, `"test"`, `"predicate"`, etc.).
pub fn find_declarations_by_kind(
  ex : SyntaxExtract,
  kind : String,
) -> Array[DeclInfo] {
  let out : Array[DeclInfo] = []
  for d in ex.declarations {
    if d.kind == kind {
      out.push(d)
    }
  }
  out
}

///| Resolve a specific edit target anchor (`DeclAnchor`, `NameAnchor`, `SignatureAnchor`, `BodyAnchor`).
pub fn find_edit_anchor(
  ex : SyntaxExtract,
  name : String,
  target : AnchorTarget,
) -> EditAnchor? {
  match find_declaration(ex, name) {
    None => None
    Some(d) =>
      match target {
        DeclAnchor => Some(d.anchors.decl)
        NameAnchor => d.anchors.name
        SignatureAnchor => d.anchors.signature
        BodyAnchor => d.anchors.body
      }
  }
}

///| Extract the package trait coherence set (all `impl` and `impl_decl` signatures)
/// ready to feed directly into `@agentic_identity.compute_interface_digest`.
pub fn extract_trait_coherence_set(ex : SyntaxExtract) -> Array[String] {
  let out : Array[String] = []
  for d in ex.declarations {
    if d.kind == "impl" || d.kind == "impl_decl" {
      out.push(d.signature_text)
    }
  }
  out.sort()
  out
}

///| Extract protected obligation declarations (`test`, `predicate`, `logic_fn`, `lemma`,
/// or any declaration carrying a `#proof_*` attribute) for `libs/policy`.
pub fn extract_protected_obligations(ex : SyntaxExtract) -> Array[DeclInfo] {
  let out : Array[DeclInfo] = []
  for d in ex.declarations {
    let mut is_protected = d.kind == "test" ||
      d.kind == "predicate" ||
      d.kind == "logic_fn" ||
      d.kind == "lemma"
    if !is_protected {
      for a in d.attributes {
        if a.has_prefix("#proof") {
          is_protected = true
          break
        }
      }
    }
    if is_protected {
      out.push(d)
    }
  }
  out
}

///| Apply a byte-range replacement using an `EditAnchor` (safe bounds-checked splice for ASCII/UTF-8 sources).
pub fn apply_anchor_replacement(
  source : String,
  anchor : EditAnchor,
  replacement : String,
) -> String? {
  if anchor.start_byte < 0 ||
    anchor.end_byte < anchor.start_byte ||
    anchor.end_byte > source.length() {
    return None
  }
  let prefix = source[0:anchor.start_byte].to_owned()
  let suffix = source[anchor.end_byte:source.length()].to_owned()
  Some(prefix + replacement + suffix)
}
