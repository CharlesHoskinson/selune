///|
/// Lean 4.35.0 `-DwarningAsError=true` obligation & non-vacuity scaffold emitter
/// for MARS 1.0, including typed `USES` hypotheses, `conclusion` checks (never `→ True`),
/// `witness`/`drop` non-vacuity obligations, and typed `OWED` entries on partial modules.

///|
fn utf8_hex(s : String) -> String {
  let bytes = @utf8.encode(s)
  @crypto.bytes_to_hex_string(bytes)
}

///|
fn mars_symbol(id : String) -> String {
  "marsRow_" + utf8_hex(id)
}

///|
fn parse_nat_opt(s : String) -> Int32? {
  let t = trim_ascii(strip_delims(s))
  if t.length() == 0 {
    return None
  }
  let mut acc = 0
  for ch in t {
    let cp = ch.to_int()
    if cp < 0x30 || cp > 0x39 {
      return None
    }
    acc = acc * 10 + (cp - 0x30)
  }
  Some(acc)
}

///|
fn join_strings(items : Array[String], sep : String) -> String {
  let sb = StringBuilder()
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(sep)
    }
    sb.write_string(items[i])
  }
  sb.to_string()
}

///|
fn lean_conjunction(parts : Array[String]) -> String {
  if parts.length() == 0 {
    "True"
  } else {
    let wrapped : Array[String] = []
    for p in parts {
      wrapped.push("(" + p + ")")
    }
    join_strings(wrapped, " ∧ ")
  }
}

///|
fn lean_implication_chain(premises : Array[String], goal : String) -> String {
  if premises.length() == 0 {
    goal
  } else {
    let items : Array[String] = []
    for p in premises {
      items.push("(" + p + ")")
    }
    items.push("(" + goal + ")")
    join_strings(items, " → ")
  }
}

///|
fn is_ident_char(ch : Char) -> Bool {
  let cp = ch.to_int()
  (cp >= 0x41 && cp <= 0x5a) ||
  (cp >= 0x61 && cp <= 0x7a) ||
  (cp >= 0x30 && cp <= 0x39) ||
  ch == '_' ||
  ch == '\''
}

///|
/// Check whether `ident` appears as a whole identifier token in `expr`.
fn expr_mentions_var(expr : String, ident : String) -> Bool {
  if ident.length() == 0 {
    return false
  }
  let chars : Array[Char] = []
  for ch in expr {
    chars.push(ch)
  }
  let target : Array[Char] = []
  for ch in ident {
    target.push(ch)
  }
  let n = chars.length()
  let m = target.length()
  if m > n {
    return false
  }
  for i = 0; i <= n - m; i = i + 1 {
    let mut matched = true
    for j = 0; j < m; j = j + 1 {
      if chars[i + j] != target[j] {
        matched = false
        break
      }
    }
    if matched {
      let left_ok = i == 0 || !is_ident_char(chars[i - 1])
      let right_ok = i + m == n || !is_ident_char(chars[i + m])
      if left_ok && right_ok {
        return true
      }
    }
  }
  false
}

///|
fn is_trivial_true_term(term : String) -> Bool {
  let t = trim_ascii(strip_delims(term))
  t == "" || t == "True" || t == "(True)"
}

///|
/// Extract `(var_name, type_term)` pairs from `subject x : `T`` fields.
fn extract_subjects(block : @syntax.Block) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  for f in all_fields(block, "subject") {
    let args = f.raw_args
    if args.length() >= 3 && args[1] == ":" {
      out.push((strip_delims(args[0]), strip_backticks(args[2])))
    } else if args.length() >= 2 {
      out.push((strip_delims(args[0]), strip_backticks(args[1])))
    }
  }
  out
}

///|
/// Extract `(premise_name, prop_term)` pairs from `WHERE name : `P`` fields.
fn extract_where_premises(block : @syntax.Block) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  for f in all_fields(block, "WHERE") {
    let args = f.raw_args
    if args.length() >= 3 && args[1] == ":" {
      out.push((strip_delims(args[0]), strip_backticks(args[2])))
    } else if args.length() >= 2 {
      out.push((strip_delims(args[0]), strip_backticks(args[1])))
    }
  }
  out
}

///|
/// Extract `(field_name, field_type)` pairs from `FIELD name : `T`` fields.
fn extract_named_colon_pairs(
  block : @syntax.Block,
  key : String,
) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  for f in all_fields(block, key) {
    let args = f.raw_args
    if args.length() >= 3 && args[1] == ":" {
      out.push((strip_backticks(args[0]), strip_backticks(args[2])))
    } else if args.length() >= 2 {
      out.push((strip_backticks(args[0]), strip_backticks(args[1])))
    }
  }
  out
}

///|
/// Apply `FOR` quantifiers and optional `subject` binders around `expression`.
fn apply_quantifiers(
  block : @syntax.Block,
  expression : String,
  existential : Bool,
  include_subjects : Bool,
) -> String {
  let mut value = expression
  let fors = all_fields(block, "FOR")
  for i = fors.length() - 1; i >= 0; i = i - 1 {
    let args = fors[i].raw_args
    if args.length() < 3 {
      continue
    }
    let quant = args[0]
    let var_name = strip_delims(args[1])
    let has_colon = args[2] == ":"
    let ty = if has_colon && args.length() >= 4 {
      strip_backticks(args[3])
    } else {
      strip_backticks(args[2])
    }
    let tail_start = if has_colon { 4 } else { 3 }
    if existential || quant == "ALL" {
      let qsym = if existential { "∃" } else { "∀" }
      value = "\{qsym} (\{var_name} : \{ty}), \{value}"
    } else if quant == "SOME" {
      if tail_start < args.length() && args[tail_start] == "INEFFECTIVE" {
        value = "∃ (\{var_name} : \{ty}), \{value}"
      } else if tail_start + 1 < args.length() && args[tail_start] == ":=" {
        let witness_expr = strip_backticks(args[tail_start + 1])
        value = "∀ (\{var_name} : \{ty}), \{var_name} = (\{witness_expr}) → (\{value})"
      } else if tail_start + 1 < args.length() &&
        (
          args[tail_start + 1] == "EFFECTIVE" ||
          args[tail_start + 1] == "EXPLICIT"
        ) {
        // `@syntax.parse_mars` layout: ["SOME", v, ty, witness_term, "EFFECTIVE"|"EXPLICIT"]
        let witness_expr = strip_backticks(args[tail_start])
        value = "∀ (\{var_name} : \{ty}), \{var_name} = (\{witness_expr}) → (\{value})"
      } else {
        value = "∃ (\{var_name} : \{ty}), \{value}"
      }
    } else if quant == "EVENTUALLY" || quant == "FREQUENTLY" {
      let filter_term = if tail_start + 1 < args.length() &&
        args[tail_start] == "IN" {
        strip_backticks(args[tail_start + 1])
      } else if tail_start < args.length() {
        strip_backticks(args[tail_start])
      } else {
        "Filter.atTop"
      }
      let qsym = if quant == "EVENTUALLY" { "∀ᶠ" } else { "∃ᶠ" }
      value = "\{qsym} (\{var_name} : \{ty}) in (\{filter_term}), \{value}"
    }
  }
  if include_subjects {
    let subjs = extract_subjects(block)
    for i = subjs.length() - 1; i >= 0; i = i - 1 {
      let raw_var = subjs[i].0
      let ty = subjs[i].1
      let binder = if expr_mentions_var(value, raw_var) {
        raw_var
      } else {
        "_" + raw_var
      }
      let qsym = if existential { "∃" } else { "∀" }
      value = "\{qsym} (\{binder} : \{ty}), \{value}"
    }
  }
  value
}

///|
fn collect_constants_for_prefix(
  rblocks : Array[@checker.ResolvedBlock],
  prefix : String,
) -> Array[Int32] {
  let seen : Map[Int32, Bool] = Map([])
  let out : Array[Int32] = []
  for rb in rblocks {
    if rb.prefix != prefix || rb.block.kind != "constants" {
      continue
    }
    for mf in all_fields(rb.block, "math") {
      for tok in extract_id_tokens(mf.raw_args) {
        match parse_nat_opt(tok) {
          Some(n) =>
            if !seen.contains(n) {
              seen[n] = true
              out.push(n)
            }
          None => ()
        }
      }
    }
  }
  out.sort()
  out
}

///|
fn format_int_list(nums : Array[Int32]) -> String {
  let sb = StringBuilder()
  sb.write_char('[')
  for i = 0; i < nums.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string(nums[i].to_string())
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn format_quoted_list(items : Array[String]) -> String {
  let sb = StringBuilder()
  sb.write_char('[')
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string(json_escape(items[i]))
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn collect_budgets(
  rblocks : Array[@checker.ResolvedBlock],
  block_map : Map[String, @checker.ResolvedBlock],
  rb : @checker.ResolvedBlock,
) -> (Array[String], Array[String]) {
  let block = rb.block
  let pref = rb.prefix
  let allow : Array[String] = []
  let seen_allow : Map[String, Bool] = Map([])
  let deny : Array[String] = []
  let seen_deny : Map[String, Bool] = Map([])

  // Resolve trust catalogs
  for tf in all_fields(block, "trust") {
    for tref in extract_id_tokens(tf.raw_args) {
      match block_map.get(pref + tref) {
        Some(trb) =>
          for f in trb.block.fields {
            if f.key == "axiom" && f.raw_args.length() >= 1 {
              push_unique_str(
                allow,
                seen_allow,
                "axiom " + strip_backticks(f.raw_args[0]),
              )
            } else if f.key == "flag" && f.raw_args.length() >= 2 {
              push_unique_str(
                allow,
                seen_allow,
                strip_delims(f.raw_args[0]) +
                " " +
                strip_backticks(f.raw_args[1]),
              )
            } else if f.key == "compiler" {
              push_unique_str(allow, seen_allow, "compiler Lean.ofReduceBool")
            }
          }
        None => ()
      }
    }
  }

  // Handle USING ONLY { ... } restrictions on standard logical axioms
  match first_field(block, "USING") {
    Some(uf) => {
      let permitted : Map[String, Bool] = Map([])
      for raw in uf.raw_args {
        if raw == "ONLY" || raw == "{" || raw == "}" || raw == "," {
          continue
        }
        let cleaned = raw
          .replace_all(old="{", new="")
          .replace_all(old="}", new="")
        for part in cleaned.split(",") {
          let tok = trim_ascii(strip_delims(part.to_owned()))
          if tok != "" {
            permitted[tok] = true
          }
        }
      }
      let std_axioms = ["Classical.choice", "Quot.sound", "propext"]
      for ax in std_axioms {
        if !permitted.contains(ax) {
          push_unique_str(deny, seen_deny, "axiom " + ax)
        }
      }
    }
    None => ()
  }

  // Resolve module policy blocks in the same module prefix
  for prb in rblocks {
    if prb.prefix != pref || prb.block.kind != "policy" {
      continue
    }
    match first_field(prb.block, "THE") {
      Some(pf) => {
        let args = pf.raw_args
        for i = 0; i < args.length(); i = i + 1 {
          if args[i] == "USE" && i + 1 < args.length() {
            push_unique_str(
              deny,
              seen_deny,
              "dependency " + strip_backticks(args[i + 1]),
            )
          } else if args[i] == "DEPEND" &&
            i + 2 < args.length() &&
            args[i + 1] == "ON" {
            push_unique_str(
              deny,
              seen_deny,
              "module " + strip_backticks(args[i + 2]),
            )
          }
        }
      }
      None => ()
    }
  }
  (allow, deny)
}

///|
/// Parse `(verb, goal_term, exact_only, define_args)` from a `THE` field.
fn parse_the_clause(
  f : @syntax.FieldEntry,
) -> (String, String, Bool, Array[String]) {
  let args = f.raw_args
  let mut shall_idx = -1
  for i = 0; i < args.length(); i = i + 1 {
    if args[i] == "SHALL" {
      shall_idx = i
      break
    }
  }
  if shall_idx < 0 || shall_idx + 1 >= args.length() {
    return ("PROVE", "", false, [])
  }
  let verb = args[shall_idx + 1]
  let rest : Array[String] = []
  for i = shall_idx + 2; i < args.length(); i = i + 1 {
    let tok = args[i]
    if tok.has_prefix("form:") {
      continue
    }
    rest.push(tok)
  }
  let exact_only = rest.length() > 0 && rest[rest.length() - 1] == "ONLY"
  let goal = if rest.length() > 0 { strip_backticks(rest[0]) } else { "" }
  (verb, goal, exact_only, rest)
}

///|
fn extract_proof_binding(
  block : @syntax.Block,
) -> (String, String, String, String)? {
  match first_field(block, "proof") {
    None => None
    Some(pf) => {
      let args = pf.raw_args
      if args.length() >= 3 &&
        (args[0] == "PROVE" || args[0] == "REFUTE") &&
        args[1] == "lean" {
        Some(("lean", strip_backticks(args[2]), args[0], ""))
      } else if args.length() >= 2 && args[0] == "lean" {
        Some(("lean", strip_backticks(args[1]), "", ""))
      } else if args.length() >= 2 && args[0] == "veil" {
        let decl = strip_backticks(args[1])
        let mut q_id = ""
        let mut inv_name = ""
        for i = 2; i + 1 < args.length(); i = i + 1 {
          if args[i] == "quint" {
            q_id = strip_delims(args[i + 1])
          } else if args[i] == "invariant" {
            inv_name = strip_delims(args[i + 1])
          }
        }
        Some(("veil", decl, q_id, inv_name))
      } else if args.length() >= 6 &&
        @checker.is_impl_proof_lane(args[0]) &&
        args[2] == "artifact" &&
        args[4] == "sha256" {
        Some(
          (
            args[0],
            strip_backticks(args[1]),
            strip_delims(args[3]),
            strip_delims(args[5]),
          ),
        )
      } else if args.length() >= 1 {
        Some(("lean", strip_backticks(args[0]), "", ""))
      } else {
        None
      }
    }
  }
}

///|
fn extract_rebinds_for_dep(
  block : @syntax.Block,
  dep_id : String,
) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  let pref = dep_id + "."
  for rf in all_fields(block, "rebinds") {
    let args = rf.raw_args
    // Support both `[Dep.x, "to", y, reason]` and parser's `[Dep.x, y, reason]`
    if args.length() >= 3 && args[1] == "to" {
      let lhs = strip_delims(args[0])
      let rhs = strip_delims(args[2])
      if lhs.has_prefix(pref) {
        let pvar = lhs[pref.length():].to_owned()
        out[pvar] = rhs
      }
    } else if args.length() >= 2 {
      let lhs = strip_delims(args[0])
      let rhs = strip_delims(args[1])
      if lhs.has_prefix(pref) {
        let pvar = lhs[pref.length():].to_owned()
        out[pvar] = rhs
      }
    }
  }
  out
}

///|
/// Return the trust allow/deny budgets for a specific resolved block (used by CLI Veil audit).
pub fn row_trust_budgets(
  res : @checker.CheckResult,
  qualified_id : String,
) -> (Array[String], Array[String]) {
  let rblocks = resolved_blocks_for(res)
  let block_map : Map[String, @checker.ResolvedBlock] = Map([])
  for rb in rblocks {
    block_map[rb.qualified_id] = rb
  }
  match block_map.get(qualified_id) {
    Some(rb) => collect_budgets(rblocks, block_map, rb)
    None => ([], [])
  }
}

///|
/// Generate a clean `-DwarningAsError=true` Lean 4.35.0 obligation & non-vacuity
/// scaffold from a checked MARS 1.0 module.
pub fn emit_lean_scaffold(res : @checker.CheckResult) -> String {
  let (src, _, _) = emit_lean_bundle(res, true)
  src
}

///|
/// Generate `(lean_source, manifest_json, bound_top_level_rows)` for Lean 4.35.0
/// elaboration and `MarsAudit.lean --ordinary` verification.
/// When `include_audit_cmds` is false (structural `check`), omits `#mars_audit` /
/// `#mars_origin` / `#mars_owed` while still elaborating types, subject equalities,
/// signature `conclusion` equality (`example ... := rfl`), `#mars_signature`,
/// `#mars_literals`, `#mars_depends`, and `#mars_no_axioms_in`.
pub fn emit_lean_bundle(
  res : @checker.CheckResult,
  include_audit_cmds : Bool,
) -> (String, String, Array[String]) {
  let doc = res.doc
  let rblocks = resolved_blocks_for(res)
  let lines : Array[String] = []
  let lean_imports : Array[String] = []
  let seen_imports : Map[String, Bool] = Map([])
  let imports_by_prefix : Map[String, Array[String]] = Map([])

  let all_mod_dirs : Array[(String, Array[@syntax.Directive])] = [
    ("", doc.directives),
  ]
  for im in res.imported_modules {
    all_mod_dirs.push((im.prefix, im.doc.directives))
  }
  for pair in all_mod_dirs {
    let pref = pair.0
    let p_imps : Array[String] = []
    for d in pair.1 {
      if d.kind == "lean-import" {
        let alias_name = strip_delims(d.alias_name)
        if alias_name.length() > 0 {
          push_unique_str(lean_imports, seen_imports, alias_name)
          p_imps.push(alias_name)
        }
      }
    }
    imports_by_prefix[pref] = p_imps
  }

  lines.push(
    "-- MARS 1.0 Lean 4.35.0 obligation scaffold (-DwarningAsError=true)",
  )
  lines.push(
    "-- Module: " +
    sanitize_mars_id(doc.name, "UnnamedModule") +
    " version " +
    (if doc.version.length() > 0 { doc.version } else { "0.0.0" }),
  )
  lines.push("import MarsAudit")
  for imp in lean_imports {
    lines.push("import " + imp)
  }
  lines.push("")
  lines.push("set_option autoImplicit false")
  lines.push("set_option linter.unusedVariables false")
  let universe_names : Array[String] = []
  let seen_univ : Map[String, Bool] = Map([])
  for rb0 in rblocks {
    for f0 in rb0.block.fields {
      if f0.key == "universes" {
        for a0 in f0.raw_args {
          for pv in a0.split(",") {
            let nm = pv.trim().to_owned()
            if nm != "" && !seen_univ.contains(nm) {
              seen_univ[nm] = true
              universe_names.push(nm)
            }
          }
        }
      }
    }
  }
  if !universe_names.is_empty() {
    lines.push("universe " + join_strings(universe_names, " "))
  }
  lines.push("")

  // Emit `#mars_no_axioms_in [...]` for policy blocks forbidding custom axioms.
  for rb in rblocks {
    if rb.block.kind == "policy" {
      match first_field(rb.block, "THE") {
        Some(pf) => {
          let toks = @syntax.field_canonical_tokens(pf)
          if toks.length() >= 5 &&
            toks[0] == "MODULE" &&
            toks[1] == "SHALL" &&
            toks[2] == "NOT" &&
            toks[3] == "DECLARE" &&
            toks[4] == "axioms" {
            let p_imps = imports_by_prefix.get(rb.prefix).unwrap_or([])
            lines.push(
              "#mars_no_axioms_in [" + join_strings(p_imps, ", ") + "]",
            )
          }
        }
        None => ()
      }
    }
  }

  let block_map : Map[String, @checker.ResolvedBlock] = Map([])
  for rb in rblocks {
    block_map[rb.qualified_id] = rb
  }
  let imports_list_str = join_strings(lean_imports, ", ")
  let strict_transfer = doc.lang_version == "1.1" ||
    res.imported_modules.any(fn(m) { m.doc.lang_version == "1.1" })
  let docs_by_prefix : Map[String, @syntax.MarsDocument] = Map([("", doc)])
  for im in res.imported_modules {
    docs_by_prefix[im.prefix] = im.doc
  }
  let manifest_items : Array[String] = []
  let bound_top_rows : Array[String] = []
  let seen_bound_top : Map[String, Bool] = Map([])
  let added_model_imports : Map[String, Bool] = Map([])

  let emitted : Map[String, Bool] = Map([])
  let visiting : Map[String, Bool] = Map([])

  fn record_obligation(
    row_id : String,
    top_row_id : String,
    constants_json : String,
    sym : String,
    suffix : String,
    ty : String,
    actual : String?,
    sort_opt : String?,
    allow : Array[String],
    deny : Array[String],
  ) -> Unit {
    let decl = sym + suffix
    let type_annot = match sort_opt {
      Some(s) => " : " + s
      None => ""
    }
    let opts_sb = StringBuilder()
    if allow.length() > 0 {
      opts_sb.write_string(" allow ")
      opts_sb.write_string(format_quoted_list(allow))
    }
    if deny.length() > 0 {
      opts_sb.write_string(" deny ")
      opts_sb.write_string(format_quoted_list(deny))
    }
    let opts = opts_sb.to_string()
    lines.push("-- MARS-ROW " + row_id)
    lines.push("def " + decl + type_annot + " := " + ty)
    lines.push(
      "#mars_literals " +
      json_escape(row_id) +
      " " +
      decl +
      " " +
      constants_json,
    )
    if include_audit_cmds {
      match actual {
        Some(act) => {
          lines.push(
            "#mars_origin " +
            json_escape(row_id) +
            " " +
            act +
            " [" +
            imports_list_str +
            "]",
          )
          lines.push(
            "#mars_audit " +
            json_escape(row_id) +
            " " +
            act +
            " against " +
            decl +
            opts,
          )
        }
        None => {
          lines.push("-- OWED " + row_id + " " + decl + " : " + ty)
          lines.push("#mars_owed " + json_escape(row_id) + " " + decl + opts)
        }
      }
    }
    // Build MarsAudit.lean JSON manifest entry
    let mb = StringBuilder()
    mb.write_string("{\"row\":")
    mb.write_string(json_escape(row_id))
    mb.write_string(",\"expected\":")
    mb.write_string(json_escape(decl))
    mb.write_string(",\"status\":")
    match actual {
      Some(act) => {
        mb.write_string("\"bound\",\"actual\":")
        mb.write_string(json_escape(act))
        if row_id == top_row_id {
          let rb = block_map[top_row_id]
          if strict_transfer &&
            field_scalar(rb.block, "scope") == Some("implementation") {
            if @checker.production_binding(docs_by_prefix[rb.prefix], rb.block)
              is Some((owner, name)) {
              mb.write_string(",\"productionModule\":")
              mb.write_string(json_escape(owner))
              mb.write_string(",\"productionSymbol\":")
              mb.write_string(json_escape(name))
            }
          }
          push_unique_str(bound_top_rows, seen_bound_top, top_row_id)
        }
      }
      None => mb.write_string("\"owed\"")
    }
    mb.write_string(",\"allow\":")
    write_json_string_array(mb, allow)
    mb.write_string(",\"deny\":")
    write_json_string_array(mb, deny)
    mb.write_char('}')
    manifest_items.push(mb.to_string())
  }

  fn visit(rb : @checker.ResolvedBlock) -> Unit {
    let qid = rb.qualified_id
    let pref = rb.prefix
    let block = rb.block
    if emitted.contains(qid) || visiting.contains(qid) {
      return
    }
    visiting[qid] = true
    if block.kind != "requirement" &&
      block.kind != "statement" &&
      block.kind != "assumption" {
      emitted[qid] = true
      return
    }

    let proof_binding = extract_proof_binding(block)
    match proof_binding {
      Some(("veil", decl, q_id, inv_name)) => {
        lines.push(
          "-- MARS-VEIL " +
          qid +
          " binds " +
          decl +
          " from quint " +
          q_id +
          " invariant " +
          inv_name,
        )
        emitted[qid] = true
        return
      }
      Some((lane, decl, art_path, art_sha)) if @checker.is_impl_proof_lane(lane) => {
        lines.push(
          "-- MARS-IMPL-PROOF " +
          qid +
          " lane=" +
          lane +
          " target=" +
          decl +
          " artifact=" +
          art_path +
          " sha256=" +
          art_sha +
          " (verified by mars1 audit implementation-proof verifier)",
        )
        emitted[qid] = true
        return
      }
      _ => ()
    }

    let sym = mars_symbol(qid)
    let constants_json = format_int_list(
      collect_constants_for_prefix(rblocks, pref),
    )
    let subjs = extract_subjects(block)
    let wheres = extract_where_premises(block)
    let the_form = detect_the_form(block)
    let has_the = match first_field(block, "THE") {
      Some(_) => true
      None => false
    }
    let has_conclusion = match field_scalar(block, "conclusion") {
      Some(c) => !is_trivial_true_term(c)
      None => false
    }
    let is_prose_only = block.kind == "requirement" &&
      ((!has_the && !has_conclusion) || the_form == Some("prose"))

    if is_prose_only {
      lines.push("-- OPEN " + qid)
      if subjs.length() == 0 && wheres.length() == 0 {
        emitted[qid] = true
        return
      }
    }

    // Subject type definitions (support dependent subject telescopes)
    let prior_binders : Array[String] = []
    let local_types : Map[String, String] = Map([])
    for i = 0; i < subjs.length(); i = i + 1 {
      let x = subjs[i].0
      let ty = subjs[i].1
      local_types[x] = ty
      let prior_str = if prior_binders.length() > 0 {
        " " + join_strings(prior_binders, " ")
      } else {
        ""
      }
      lines.push(
        "def " +
        sym +
        "Subject" +
        i.to_string() +
        prior_str +
        " := (" +
        ty +
        ")",
      )
      prior_binders.push("(" + x + " : " + ty + ")")
    }

    // Typed GIVEN and USES hypotheses (emit dependencies first)
    let outer : Array[String] = []
    let dep_keys = ["GIVEN", "USES", "USES_ANY"]
    for dk in dep_keys {
      for df in all_fields(block, dk) {
        let any_hyps : Array[String] = []
        for dep_ref in extract_id_tokens(df.raw_args) {
          let dep_qid = pref + dep_ref
          match block_map.get(dep_qid) {
            None => ()
            Some(dep_rb) => {
              let dep = dep_rb.block
              visit(dep_rb)
              let rebind_map = extract_rebinds_for_dep(block, dep_ref)
              let dep_subjs = extract_subjects(dep)
              let dep_sym = mars_symbol(dep_rb.qualified_id)
              let shared : Array[String] = []
              for si = 0; si < dep_subjs.length(); si = si + 1 {
                let pvar = dep_subjs[si].0
                let child_var = match rebind_map.get(pvar) {
                  Some(mapped) => mapped
                  None => pvar
                }
                match local_types.get(child_var) {
                  Some(child_ty) => {
                    let shared_str = if shared.length() > 0 {
                      " " + join_strings(shared, " ")
                    } else {
                      ""
                    }
                    let parent_ty = dep_sym +
                      "Subject" +
                      si.to_string() +
                      shared_str
                    let p_bind = if prior_binders.length() > 0 {
                      " " + join_strings(prior_binders, " ")
                    } else {
                      ""
                    }
                    lines.push(
                      "example" +
                      p_bind +
                      " : (" +
                      parent_ty +
                      ") = (" +
                      child_ty +
                      ") := rfl",
                    )
                    shared.push(child_var)
                  }
                  None => shared.push(child_var)
                }
              }
              let dep_proof = extract_proof_binding(dep)
              let hyp_head = match dep_proof {
                Some(("veil", _, q_id, inv_name)) => {
                  let q_qid = dep_rb.prefix + q_id
                  let mmod = "MarsModel" + utf8_hex(q_qid)
                  if !added_model_imports.contains(mmod) {
                    added_model_imports[mmod] = true
                    lines.insert(3, "import " + mmod)
                  }
                  match block_map.get(q_qid) {
                    Some(qrb) =>
                      match field_scalar(qrb.block, "main") {
                        Some(m) => m + ".mars_model_" + inv_name
                        None => dep_sym + "At"
                      }
                    None => dep_sym + "At"
                  }
                }
                _ => dep_sym + "At"
              }
              let hyp = if shared.length() > 0 {
                hyp_head + " " + join_strings(shared, " ")
              } else {
                hyp_head
              }
              if dk == "USES_ANY" {
                any_hyps.push(hyp)
              } else {
                outer.push(hyp)
              }
            }
          }
        }
        if dk == "USES_ANY" && !any_hyps.is_empty() {
          outer.push("(" + join_strings(any_hyps, " ∨ ") + ")")
        }
      }
    }

    let conditions : Array[String] = []
    for w in wheres {
      conditions.push(w.1)
    }

    if is_prose_only {
      let combined : Array[String] = []
      for o in outer {
        combined.push(o)
      }
      for c in conditions {
        combined.push(c)
      }
      lines.push(
        "def " +
        sym +
        "Antecedents : Prop := " +
        apply_quantifiers(block, lean_conjunction(combined), false, true),
      )
      lines.push("")
      emitted[qid] = true
      return
    }

    let budgets = collect_budgets(rblocks, block_map, rb)
    let allow = budgets.0
    let deny = budgets.1
    let actual_proof : String? = match proof_binding {
      Some(("lean", decl, _, _)) => Some(decl)
      _ => None
    }

    // Determine goal proposition/type according to block kind
    let mut goal = ""
    let mut verb = "PROVE"
    let mut exact_only = false

    if block.kind == "statement" {
      let lean_term = match field_scalar(block, "lean") {
        Some(t) => strip_backticks(t)
        None => ""
      }
      if is_trivial_true_term(lean_term) {
        lines.push(
          "-- ABSTRACT-STATEMENT " +
          qid +
          " (untyped proposition; remains OWED)",
        )
        lines.push("opaque " + sym + "Prop : Prop")
        goal = sym + "Prop"
      } else {
        let dir_refute = match proof_binding {
          Some(("lean", _, "REFUTE", _)) => true
          _ => false
        }
        goal = match field_scalar(block, "status") {
          Some("refuted") => "¬ (" + lean_term + ")"
          _ => if dir_refute { "¬ (" + lean_term + ")" } else { lean_term }
        }
      }
    } else if block.kind == "assumption" {
      match first_field(block, "cites") {
        Some(cf) =>
          if cf.raw_args.length() > 0 {
            goal = strip_backticks(cf.raw_args[cf.raw_args.length() - 1])
          }
        None => ()
      }
      let has_trivial_decl = first_field(block, "trivial") is Some(_)
      if is_trivial_true_term(goal) && !has_trivial_decl {
        lines.push(
          "-- ABSTRACT-ASSUMPTION " +
          qid +
          " (non-upgradable boundary assumption)",
        )
        lines.push("opaque " + sym + "Prop : Prop")
        goal = sym + "Prop"
      }
    } else {
      // requirement
      match first_field(block, "THE") {
        Some(tf) => {
          let parsed = parse_the_clause(tf)
          verb = parsed.0
          goal = parsed.1
          exact_only = parsed.2
          let define_rest = parsed.3
          if verb == "DEFINE" {
            let params_str = join_strings(prior_binders, " ")
            let arg_names : Array[String] = []
            for s in subjs {
              arg_names.push(s.0)
            }
            let args_str = join_strings(arg_names, " ")
            let mut def_goal = "Type"
            if define_rest.length() > 0 && define_rest[0] == "STRUCTURE" {
              let typ = match actual_proof {
                Some(act) => act
                None => sym + "Shape"
              }
              let struct_fields = extract_named_colon_pairs(block, "FIELD")
              match actual_proof {
                None => {
                  let hdr = if params_str.length() > 0 {
                    "structure " + typ + " " + params_str + " where"
                  } else {
                    "structure " + typ + " where"
                  }
                  lines.push(hdr)
                  for sf in struct_fields {
                    lines.push("  " + sf.0 + " : " + sf.1)
                  }
                }
                Some(_) => ()
              }
              let val_type = if args_str.length() > 0 {
                "(" + typ + " " + args_str + ")"
              } else {
                typ
              }
              for sf in struct_fields {
                let proj_actual : String? = match actual_proof {
                  Some(_) => Some(typ + "." + sf.0)
                  None => None
                }
                record_obligation(
                  qid + "/field/" + sf.0,
                  qid,
                  constants_json,
                  sym,
                  "Field" + utf8_hex(sf.0),
                  apply_quantifiers(
                    block,
                    val_type + " → " + sf.1,
                    false,
                    true,
                  ),
                  proj_actual,
                  None,
                  allow,
                  deny,
                )
              }
              def_goal = "Type"
            } else {
              let mut colon_idx = -1
              let mut assign_idx = -1
              for i = 0; i < define_rest.length(); i = i + 1 {
                if define_rest[i] == ":" && colon_idx < 0 {
                  colon_idx = i
                } else if define_rest[i] == ":=" && assign_idx < 0 {
                  assign_idx = i
                }
              }
              if colon_idx >= 0 && colon_idx + 1 < define_rest.length() {
                def_goal = strip_backticks(define_rest[colon_idx + 1])
              } else {
                let ty_idx = if define_rest.length() > 0 &&
                  define_rest[0] == "INSTANCE" {
                  1
                } else {
                  0
                }
                if ty_idx < define_rest.length() && define_rest[ty_idx] != ":=" {
                  def_goal = strip_backticks(define_rest[ty_idx])
                }
              }
              if assign_idx >= 0 && assign_idx + 1 < define_rest.length() {
                match actual_proof {
                  Some(act) => {
                    let rhs = strip_backticks(define_rest[assign_idx + 1])
                    let lhs = if args_str.length() > 0 {
                      "(" + act + " " + args_str + ")"
                    } else {
                      "(" + act + ")"
                    }
                    let p_hdr = if params_str.length() > 0 {
                      " " + params_str
                    } else {
                      ""
                    }
                    lines.push(
                      "example" +
                      p_hdr +
                      " : " +
                      lhs +
                      " = (" +
                      rhs +
                      ") := rfl",
                    )
                  }
                  None => ()
                }
              }
            }
            record_obligation(
              qid,
              qid,
              constants_json,
              sym,
              "",
              apply_quantifiers(block, def_goal, false, true),
              actual_proof,
              None,
              allow,
              deny,
            )
            let at_params = if params_str.length() > 0 {
              " " + params_str
            } else {
              ""
            }
            lines.push("def " + sym + "At" + at_params + " := " + def_goal)
            for lw in extract_named_colon_pairs(block, "LAW") {
              let law_actual : String? = match actual_proof {
                Some(_) => Some(lw.0)
                None => None
              }
              record_obligation(
                qid + "/law/" + lw.0,
                qid,
                constants_json,
                sym,
                "Law" + utf8_hex(lw.0),
                apply_quantifiers(block, lw.1, false, true),
                law_actual,
                Some("Prop"),
                allow,
                deny,
              )
            }
            lines.push("")
            emitted[qid] = true
            return
          }
          if verb == "REFUSE" {
            goal = "¬ (" + goal + ")"
          }
        }
        None =>
          match field_scalar(block, "conclusion") {
            Some(c) => goal = strip_backticks(c)
            None => ()
          }
      }
      let has_trivial_decl = first_field(block, "trivial") is Some(_)
      if is_trivial_true_term(goal) && !has_trivial_decl {
        lines.push(
          "-- REJECTED-CLOSED-PROP " +
          qid +
          " (non-trivial conclusion required; never emit -> True)",
        )
        emitted[qid] = true
        return
      }
    }

    let raw_goal = goal
    let body = if exact_only {
      lean_conjunction(conditions) + " ↔ (" + goal + ")"
    } else {
      goal
    }
    let premises : Array[String] = []
    for o in outer {
      premises.push(o)
    }
    if !exact_only {
      for c in conditions {
        premises.push(c)
      }
    }
    let family = if verb == "REFUTE" {
      let inner_refute = apply_quantifiers(
        block,
        lean_implication_chain(conditions, goal),
        false,
        false,
      )
      lean_implication_chain(outer, "¬ (" + inner_refute + ")")
    } else {
      apply_quantifiers(
        block,
        lean_implication_chain(premises, body),
        false,
        false,
      )
    }

    let subj_params = if prior_binders.length() > 0 {
      " " + join_strings(prior_binders, " ")
    } else {
      ""
    }
    lines.push("def " + sym + "At" + subj_params + " : Prop := " + family)

    let mut full_stmt = family
    for i = subjs.length() - 1; i >= 0; i = i - 1 {
      full_stmt = "∀ (" + subjs[i].0 + " : " + subjs[i].1 + "), " + full_stmt
    }

    // M1: Verify `conclusion` matches `THE` goal on signature rows via Lean definitional equality!
    let is_signature = field_scalar(block, "status") == Some("signature")
    match field_scalar(block, "conclusion") {
      Some(concl_raw) => {
        let concl = strip_backticks(concl_raw)
        if !is_trivial_true_term(concl) && is_signature {
          lines.push(
            "example" +
            subj_params +
            " : (" +
            raw_goal +
            ") = (" +
            concl +
            ") := rfl",
          )
        }
      }
      None => ()
    }

    record_obligation(
      qid,
      qid,
      constants_json,
      sym,
      "",
      full_stmt,
      actual_proof,
      Some("Prop"),
      allow,
      deny,
    )

    let is_trivial_waived = match first_field(block, "trivial") {
      Some(_) => true
      None => false
    }
    if is_signature && !is_trivial_waived {
      lines.push("#mars_signature " + json_escape(qid) + " " + sym)
    }

    // Non-vacuity `#mars_depends` check on non-trivial stubbed requirements with subjects
    let is_stubbed = field_scalar(block, "status") == Some("stubbed")
    if block.kind == "requirement" &&
      is_stubbed &&
      !is_trivial_waived &&
      subjs.length() > 0 {
      let lam = join_strings(prior_binders, " ")
      lines.push(
        "def " +
        sym +
        "Predicate := fun " +
        lam +
        " => (" +
        raw_goal +
        " : Prop)",
      )
      let all_prems : Array[String] = []
      for o in outer {
        all_prems.push(o)
      }
      for c in conditions {
        all_prems.push(c)
      }
      let prem_refs : Array[String] = []
      for pi = 0; pi < all_prems.length(); pi = pi + 1 {
        let pref_name = sym + "Premise" + pi.to_string()
        prem_refs.push(pref_name)
        lines.push(
          "def " +
          pref_name +
          " := fun " +
          lam +
          " => (" +
          all_prems[pi] +
          " : Prop)",
        )
      }
      let prem_clause = if prem_refs.length() > 0 {
        " premises [" + join_strings(prem_refs, ", ") + "]"
      } else {
        ""
      }
      lines.push(
        "#mars_depends " +
        json_escape(qid) +
        " " +
        sym +
        "Predicate" +
        prem_clause,
      )
    }

    // Non-vacuity `witness` obligation
    let all_antecedents : Array[String] = []
    for o in outer {
      all_antecedents.push(o)
    }
    for c in conditions {
      all_antecedents.push(c)
    }
    match field_scalar(block, "witness") {
      Some(wit_decl) => {
        let wit_ty = apply_quantifiers(
          block,
          lean_conjunction(all_antecedents),
          true,
          true,
        )
        record_obligation(
          qid + "/witness",
          qid,
          constants_json,
          sym,
          "Witness",
          wit_ty,
          Some(strip_backticks(wit_decl)),
          Some("Prop"),
          allow,
          deny,
        )
      }
      None =>
        if block.kind == "requirement" &&
          is_stubbed &&
          !is_trivial_waived &&
          all_antecedents.length() > 0 {
          let wit_ty = apply_quantifiers(
            block,
            lean_conjunction(all_antecedents),
            true,
            true,
          )
          record_obligation(
            qid + "/witness",
            qid,
            constants_json,
            sym,
            "Witness",
            wit_ty,
            None,
            Some("Prop"),
            allow,
            deny,
          )
        }
    }

    // MARS 1.1 sanity instances: closed propositions, never waived by trivial.
    for sf in all_fields(block, "sanity") {
      if sf.raw_args.length() >= 2 {
        let sname = strip_delims(sf.raw_args[0])
        let sprop = strip_backticks(sf.raw_args[1])
        let sactual : String? = if sf.raw_args.length() >= 4 &&
          sf.raw_args[2] == "lean" {
          Some(strip_backticks(sf.raw_args[3]))
        } else {
          None
        }
        record_obligation(
          qid + "/sanity/" + sname,
          qid,
          constants_json,
          sym,
          "Sanity" + utf8_hex(sname),
          sprop,
          sactual,
          Some("Prop"),
          allow,
          deny,
        )
      }
    }

    // Non-vacuity `drop <premise> <term>` counter-witness obligations
    let dropped_map : Map[String, String] = Map([])
    for df in all_fields(block, "drop") {
      if df.raw_args.length() >= 2 {
        let pname = strip_delims(df.raw_args[0])
        let dterm = strip_backticks(df.raw_args[1])
        dropped_map[pname] = dterm
      }
    }
    for wi = 0; wi < wheres.length(); wi = wi + 1 {
      let pname = wheres[wi].0
      let omitted = wheres[wi].1
      match dropped_map.get(pname) {
        Some(dterm) => {
          let parts : Array[String] = []
          for o in outer {
            parts.push(o)
          }
          for wj = 0; wj < wheres.length(); wj = wj + 1 {
            if wj != wi {
              parts.push(wheres[wj].1)
            }
          }
          parts.push("¬ (" + omitted + ")")
          parts.push("¬ (" + raw_goal + ")")
          let drop_ty = apply_quantifiers(
            block,
            lean_conjunction(parts),
            true,
            true,
          )
          record_obligation(
            qid + "/drop/" + pname,
            qid,
            constants_json,
            sym,
            "Drop" + utf8_hex(pname),
            drop_ty,
            Some(dterm),
            Some("Prop"),
            allow,
            deny,
          )
        }
        None =>
          if block.kind == "requirement" && is_stubbed && !is_trivial_waived {
            let parts : Array[String] = []
            for o in outer {
              parts.push(o)
            }
            for wj = 0; wj < wheres.length(); wj = wj + 1 {
              if wj != wi {
                parts.push(wheres[wj].1)
              }
            }
            parts.push("¬ (" + omitted + ")")
            parts.push("¬ (" + raw_goal + ")")
            let drop_ty = apply_quantifiers(
              block,
              lean_conjunction(parts),
              true,
              true,
            )
            record_obligation(
              qid + "/drop/" + pname,
              qid,
              constants_json,
              sym,
              "Drop" + utf8_hex(pname),
              drop_ty,
              None,
              Some("Prop"),
              allow,
              deny,
            )
          }
      }
    }

    lines.push("")
    emitted[qid] = true
  }

  for rb in rblocks {
    visit(rb)
  }

  let manifest_json = "[" + join_strings(manifest_items, ",") + "]"
  (join_strings(lines, "\n") + "\n", manifest_json, bound_top_rows)
}
