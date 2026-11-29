///|
/// Extracts the canonicalized `THE` field signature (presence + canonical token array) from a block.
fn block_the_signature(blk : @syntax.Block) -> Array[String]? {
  for f in blk.fields {
    if f.key == "THE" {
      return Some(@syntax.field_canonical_tokens(f))
    }
  }
  None
}

///|
fn arr_eq(a : Array[String], b : Array[String]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i = 0; i < a.length(); i = i + 1 {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
fn the_changed(old_blk : @syntax.Block, new_blk : @syntax.Block) -> Bool {
  if @syntax.block_the_form(old_blk) != @syntax.block_the_form(new_blk) {
    return true
  }
  match (block_the_signature(old_blk), block_the_signature(new_blk)) {
    (None, None) => false
    (Some(a), Some(b)) => !arr_eq(a, b)
    _ => true
  }
}

///|
/// Applies an OpenSpec-aligned MARS 1.0 delta document to a base module document.
pub fn apply_delta(
  base : @syntax.MarsDocument,
  delta : @syntax.MarsDocument,
) -> (@syntax.MarsDocument, Array[@syntax.Diagnostic]) {
  apply_delta_with_context(base, delta, CheckContext::empty())
}

///|
/// Applies an OpenSpec-aligned MARS 1.0 delta document with host artifact context
/// (verifying pinned ruling file digests on disk before authorizing any `THE` change!).
pub fn apply_delta_with_context(
  base : @syntax.MarsDocument,
  delta : @syntax.MarsDocument,
  ctx : CheckContext,
) -> (@syntax.MarsDocument, Array[@syntax.Diagnostic]) {
  let diags : Array[@syntax.Diagnostic] = []
  for d in delta.diagnostics {
    diags.push(d)
  }
  let base_span : @syntax.Span = { file: base.name, line: 1, col: 1 }

  if !delta.is_delta {
    diags.push(
      err_diag(
        "MARS-E060",
        "delta document is not declared with `delta <MODULE>:` header",
        base_span,
        "",
        "start delta files with `mars 1.0` followed by `delta " + base.name + ":`",
      ),
    )
    return (base, diags)
  }
  if delta.name != base.name {
    diags.push(
      err_diag(
        "MARS-E060",
        "delta targets module '" + delta.name + "' but base module is '" + base.name + "'",
        base_span,
        "",
        "match the `delta <MODULE>:` name to the base module name",
      ),
    )
    return (base, diags)
  }
  if delta.delta_items.is_empty() {
    diags.push(
      err_diag(
        "MARS-E061",
        "delta contains no operations",
        base_span,
        "",
        "include at least one ADDED, MODIFIED, REMOVED, or RENAMED entry",
      ),
    )
    return (base, diags)
  }

  // Index registered rulings from base module for `authorized-by` & live file pin checks.
  let base_rulings : Map[String, (String, String)] = Map([])
  for dir in base.directives {
    if dir.kind == "ruling" {
      base_rulings[dir.alias_name] = (dir.target_path, dir.sha256)
    }
  }

  // Track section contiguity/uniqueness and single-target-per-row invariant.
  let closed_sections : Map[String, Bool] = Map([])
  let mut active_section = ""
  let targeted_ids : Map[String, Bool] = Map([])

  // Build mutable working block table preserving base order.
  let working_blocks : Array[@syntax.Block] = []
  let index_by_id : Map[String, Int] = Map([])
  for b in base.blocks {
    index_by_id[b.id] = working_blocks.length()
    working_blocks.push(b)
  }
  let removed_idx : Map[Int, Bool] = Map([])
  let pending_successors : Array[(String, @syntax.Span, String)] = []

  for item in delta.delta_items {
    let sec = item.section
    if sec != active_section {
      if active_section != "" {
        closed_sections[active_section] = true
      }
      if closed_sections.contains(sec) {
        diags.push(
          err_diag(
            "MARS-E061",
            "delta section '" + sec + "' appears more than once",
            item.span,
            item.target_id,
            "combine all '" + sec + "' operations under a single section header",
          ),
        )
      }
      active_section = sec
    }

    let key_id = match item.block {
      Some(b) => b.id
      None => item.target_id
    }
    if key_id != "" {
      if targeted_ids.contains(key_id) {
        diags.push(
          err_diag(
            "MARS-E061",
            "row '" + key_id + "' is targeted by more than one operation in this delta",
            item.span,
            key_id,
            "apply at most one delta operation per row ID",
          ),
        )
        continue
      }
      targeted_ids[key_id] = true
    }

    match sec {
      "ADDED" =>
        match item.block {
          None =>
            diags.push(
              err_diag(
                "MARS-E062",
                "ADDED delta entry is missing a complete block",
                item.span,
                "",
                "provide a full block inside ADDED",
              ),
            )
          Some(nb) =>
            if index_by_id.contains(nb.id) {
              diags.push(
                err_diag(
                  "MARS-E062",
                  "ADDED block ID '" + nb.id + "' already exists in base module",
                  nb.span,
                  nb.id,
                  "use MODIFIED to update an existing block or choose a new ID",
                ),
              )
            } else {
              let hashed : @syntax.Block = {
                ..nb,
                row_hash: @syntax.canonical_row_hash(nb),
              }
              index_by_id[hashed.id] = working_blocks.length()
              working_blocks.push(hashed)
            }
        }
      "MODIFIED" =>
        match item.block {
          None =>
            diags.push(
              err_diag(
                "MARS-E063",
                "MODIFIED delta entry is missing replacement block",
                item.span,
                item.target_id,
                "provide a full replacement block inside MODIFIED",
              ),
            )
          Some(nb) =>
            match index_by_id.get(nb.id) {
              None =>
                diags.push(
                  err_diag(
                    "MARS-E063",
                    "MODIFIED block ID '" + nb.id + "' does not exist in base module",
                    nb.span,
                    nb.id,
                    "use ADDED for new blocks",
                  ),
                )
              Some(idx) => {
                let old_blk = working_blocks[idx]
                let has_auth = item.auth_id != "" || item.auth_sha256 != ""
                if the_changed(old_blk, nb) && !has_auth {
                  diags.push(
                    err_diag(
                      "MARS-E064",
                      "modification to THE field on '" +
                      nb.id +
                      "' requires `authorized-by <RULING> sha256 \"<digest>\"`",
                      nb.span,
                      nb.id,
                      "register a ruling in the base module and place `authorized-by` directly after the modified block",
                    ),
                  )
                } else if has_auth {
                  match base_rulings.get(item.auth_id) {
                    None =>
                      diags.push(
                        err_diag(
                          "MARS-E064",
                          "authorized-by references unregistered ruling '" +
                          item.auth_id +
                          "'",
                          item.span,
                          nb.id,
                          "declare `ruling " +
                          item.auth_id +
                          " from \"...\" sha256 \"...\"` in the base module",
                        ),
                      )
                    Some((reg_path, reg_sha)) =>
                      if reg_sha != item.auth_sha256 {
                        diags.push(
                          err_diag(
                            "MARS-E064",
                            "authorized-by digest for ruling '" +
                            item.auth_id +
                            "' does not match base module pin",
                            item.span,
                            nb.id,
                            "match `authorized-by` sha256 to the registered ruling digest",
                          ),
                        )
                      } else {
                        // M10: Verify the pinned ruling file bytes on disk when supplied or fresh!
                        match lookup_file_digest(ctx, reg_path) {
                          Some(fd) =>
                            if !fd.exists || fd.actual_sha256 != reg_sha {
                              diags.push(
                                err_diag(
                                  "stale-pin",
                                  "stale-pin: authorizing ruling '" +
                                  item.auth_id +
                                  "' file '" +
                                  reg_path +
                                  "' differs from its pinned sha256",
                                  item.span,
                                  nb.id,
                                  "re-pin the ruling file digest or restore the original ruling artifact",
                                ),
                              )
                            }
                          None =>
                            if ctx.check_fresh {
                              diags.push(
                                err_diag(
                                  "stale-pin",
                                  "stale-pin: authorizing ruling '" +
                                  item.auth_id +
                                  "' file '" +
                                  reg_path +
                                  "' was not found on disk",
                                  item.span,
                                  nb.id,
                                  "ensure the pinned ruling file exists relative to the base module",
                                ),
                              )
                            }
                        }
                      }
                  }
                }
                working_blocks[idx] = {
                  ..nb,
                  row_hash: @syntax.canonical_row_hash(nb),
                }
              }
            }
        }
      "REMOVED" =>
        match index_by_id.get(item.target_id) {
          None =>
            diags.push(
              err_diag(
                "MARS-E065",
                "REMOVED target '" + item.target_id + "' does not exist in base module",
                item.span,
                item.target_id,
                "check the block ID in REMOVED",
              ),
            )
          Some(idx) => {
            let has_reason = !is_blank(item.reason)
            let has_succ = !is_blank(item.successor)
            if !has_reason && !has_succ {
              diags.push(
                err_diag(
                  "MARS-E066",
                  "REMOVED entry for '" +
                  item.target_id +
                  "' requires a non-blank `reason` or a `successor`",
                  item.span,
                  item.target_id,
                  "write `<ID> reason \"...\"` or `<ID> successor <EXISTING>`",
                ),
              )
            } else {
              if has_succ {
                pending_successors.push((item.successor, item.span, item.target_id))
              }
              removed_idx[idx] = true
            }
          }
        }
      "RENAMED" =>
        match index_by_id.get(item.target_id) {
          None =>
            diags.push(
              err_diag(
                "MARS-E067",
                "RENAMED target '" + item.target_id + "' does not exist in base module",
                item.span,
                item.target_id,
                "check the source ID in RENAMED",
              ),
            )
          Some(idx) =>
            if is_blank(item.rename_to) {
              diags.push(
                err_diag(
                  "MARS-E067",
                  "RENAMED entry for '" + item.target_id + "' is missing new ID",
                  item.span,
                  item.target_id,
                  "write `<OLD> to <NEW>`",
                ),
              )
            } else if index_by_id.contains(item.rename_to) {
              diags.push(
                err_diag(
                  "MARS-E067",
                  "RENAMED destination '" + item.rename_to + "' already exists",
                  item.span,
                  item.target_id,
                  "choose an unused destination ID",
                ),
              )
            } else {
              let old_b = working_blocks[idx]
              let renamed_b : @syntax.Block = { ..old_b, id: item.rename_to }
              let hashed_b : @syntax.Block = {
                ..renamed_b,
                row_hash: @syntax.canonical_row_hash(renamed_b),
              }
              working_blocks[idx] = hashed_b
              index_by_id[item.rename_to] = idx
            }
        }
      _ =>
        diags.push(
          err_diag(
            "MARS-E061",
            "unknown delta section '" + sec + "'",
            item.span,
            key_id,
            "use ADDED, MODIFIED, REMOVED, or RENAMED",
          ),
        )
    }
  }

  // Assemble candidate block list excluding removed indices.
  let final_blocks : Array[@syntax.Block] = []
  let final_ids : Map[String, Bool] = Map([])
  for i = 0; i < working_blocks.length(); i = i + 1 {
    if !removed_idx.contains(i) {
      let b = working_blocks[i]
      final_ids[b.id] = true
      final_blocks.push(b)
    }
  }

  // Validate every declared `REMOVED ... successor <ID>` exists in resulting module!
  for ps in pending_successors {
    if !final_ids.contains(ps.0) {
      diags.push(
        err_diag(
          "MARS-E066",
          "REMOVED successor '" + ps.0 + "' does not exist in resulting module",
          ps.1,
          ps.2,
          "point `successor` to a valid block ID in the candidate module",
        ),
      )
    }
  }

  if count_errors(diags) > 0 {
    return (base, diags)
  }

  let candidate : @syntax.MarsDocument = {
    lang_version: base.lang_version,
    is_delta: false,
    name: base.name,
    version: base.version,
    source_sha256: base.source_sha256,
    directives: base.directives,
    blocks: final_blocks,
    delta_items: [],
    diagnostics: [],
  }

  // Check resulting candidate module as a complete module (catches dangling USES/@row refs!).
  let checked = check_document(candidate, ctx)
  for d in checked.diagnostics {
    diags.push(d)
  }
  if !checked.ok {
    return (base, diags)
  }
  (candidate, diags)
}

///|
fn is_meaning_field(key : String) -> Bool {
  match key {
    "THE"
    | "WHERE"
    | "subject"
    | "FOR"
    | "conclusion"
    | "USES"
    | "GIVEN"
    | "rebinds"
    | "scope"
    | "priority"
    | "error"
    | "BY"
    | "USING"
    | "lean"
    | "cites"
    | "instantiation" => true
    _ => false
  }
}

///|
fn format_field_values(fields : Array[@syntax.FieldEntry], key : String) -> String {
  let parts : Array[String] = []
  for f in fields {
    if f.key == key {
      let buf = StringBuilder::StringBuilder()
      for i = 0; i < f.raw_args.length(); i = i + 1 {
        if i > 0 {
          buf.write_char(' ')
        }
        buf.write_string(f.raw_args[i])
      }
      parts.push(buf.to_string())
    }
  }
  let out = StringBuilder::StringBuilder()
  for i = 0; i < parts.length(); i = i + 1 {
    if i > 0 {
      out.write_string(" | ")
    }
    out.write_string(parts[i])
  }
  out.to_string()
}

///|
/// Produces a field-level diff between `base` and `revised` matched by local ID,
/// explicitly classifying meaning changes vs evidence/trace/metadata changes.
pub fn diff_documents(
  base : @syntax.MarsDocument,
  revised : @syntax.MarsDocument,
) -> Array[String] {
  let out : Array[String] = []
  let base_map : Map[String, @syntax.Block] = Map([])
  let rev_map : Map[String, @syntax.Block] = Map([])
  for b in base.blocks {
    base_map[b.id] = b
  }
  for b in revised.blocks {
    rev_map[b.id] = b
  }

  // Removed and modified blocks (in base order)
  for ob in base.blocks {
    match rev_map.get(ob.id) {
      None => out.push("- " + ob.kind + " " + ob.id + " (removed)")
      Some(nb) => {
        if ob.kind != nb.kind {
          out.push(
            "~ " + ob.id + " [meaning] kind: " + ob.kind + " -> " + nb.kind,
          )
        }
        if ob.title != nb.title {
          out.push(
            "~ " +
            nb.kind +
            " " +
            nb.id +
            " [meta] title: \"" +
            ob.title +
            "\" -> \"" +
            nb.title +
            "\"",
          )
        }
        // Gather sorted union of field keys
        let keys : Array[String] = []
        let kseen : Map[String, Bool] = Map([])
        for f in ob.fields {
          if !kseen.contains(f.key) {
            kseen[f.key] = true
            keys.push(f.key)
          }
        }
        for f in nb.fields {
          if !kseen.contains(f.key) {
            kseen[f.key] = true
            keys.push(f.key)
          }
        }
        keys.sort()
        for k in keys {
          let ov = format_field_values(ob.fields, k)
          let nv = format_field_values(nb.fields, k)
          if ov != nv {
            let tag = if is_meaning_field(k) { "meaning" } else { "evidence" }
            out.push(
              "~ " +
              nb.kind +
              " " +
              nb.id +
              " [" +
              tag +
              "] field " +
              k +
              ": " +
              ov +
              " -> " +
              nv,
            )
          }
        }
      }
    }
  }

  // Added blocks (in revised order)
  for nb in revised.blocks {
    if !base_map.contains(nb.id) {
      out.push("+ " + nb.kind + " " + nb.id + " (added)")
    }
  }
  out
}
