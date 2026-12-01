///| Live Quint IR compilation/exercise/ITF backend and Lean 4.35.0 + Veil +
/// MarsAudit.lean verification backend for native MARS 1.0 CLI.

///|
fn run_capture(
  argv : Array[String],
  cwd : String,
  extra_env : Array[(String, String)],
) -> (Int, Bytes, String) {
  if !host_is_native() {
    return (127, Bytes::makei(0, fn(_) { b'\x00' }), "native subprocess backend unavailable")
  }
  let tmp = match host_mkdtemp("mars-cmd-") {
    Some(d) => d
    None => return (127, Bytes::makei(0, fn(_) { b'\x00' }), "failed to create temp directory")
  }
  let out_p = tmp + "/stdout"
  let err_p = tmp + "/stderr"
  let rc = host_run_cmd(argv, cwd, extra_env, out_p, err_p)
  let out_bytes = @fs.read_file_to_bytes(out_p) catch {
    _ => Bytes::makei(0, fn(_) { b'\x00' })
  }
  let err_str = @fs.read_file_to_string(err_p) catch { _ => "" }
  host_rm_rf(tmp)
  (rc, out_bytes, err_str)
}

///|
fn bytes_to_string_lossy(b : Bytes) -> String {
  @utf8.decode_lossy(b)
}

///|
fn trim_str(s : String) -> String {
  s.trim().to_owned()
}

///|
fn split_lines_lf(s : String) -> Array[String] {
  let out : Array[String] = []
  for part in s.split("\n") {
    let line = part.to_owned()
    if line.has_suffix("\r") {
      out.push(line[0:line.length() - 1].to_owned())
    } else {
      out.push(line)
    }
  }
  out
}

///|
fn json_int_as_string(v : Json) -> String {
  match v {
    Number(n, ..) => n.to_int().to_string()
    String(s) => s
    _ => ""
  }
}

///|
fn is_valid_quint_name(s : String) -> Bool {
  if s.length() == 0 {
    return false
  }
  for part in s.split("::") {
    let seg = part.to_owned()
    if seg.length() == 0 {
      return false
    }
    let c0 = seg[0].to_int()
    if !((c0 >= 65 && c0 <= 90) || (c0 >= 97 && c0 <= 122) || c0 == 95) {
      return false
    }
    for i = 1; i < seg.length(); i = i + 1 {
      let c = seg[i].to_int()
      if !(
        (c >= 65 && c <= 90) ||
        (c >= 97 && c <= 122) ||
        (c >= 48 && c <= 57) ||
        c == 95
      ) {
        return false
      }
    }
  }
  true
}

///|
fn is_valid_lean_decl(s : String) -> Bool {
  if s.length() == 0 {
    return false
  }
  for part in s.split(".") {
    let seg = part.to_owned()
    if seg.length() == 0 {
      return false
    }
    let c0 = seg[0].to_int()
    if !((c0 >= 65 && c0 <= 90) || (c0 >= 97 && c0 <= 122) || c0 == 95) {
      return false
    }
    for i = 1; i < seg.length(); i = i + 1 {
      let c = seg[i].to_int()
      if !(
        (c >= 65 && c <= 90) ||
        (c >= 97 && c <= 122) ||
        (c >= 48 && c <= 57) ||
        c == 95 ||
        c == 39
      ) {
        return false
      }
    }
  }
  true
}

///|
fn block_field_toks(blk : @syntax.Block, key : String) -> Array[Array[String]] {
  let out : Array[Array[String]] = []
  for f in blk.fields {
    if f.key == key {
      out.push(@syntax.field_canonical_tokens(f))
    }
  }
  out
}

///|
fn block_one_scalar(blk : @syntax.Block, key : String) -> String {
  let rows = block_field_toks(blk, key)
  if rows.length() == 1 && rows[0].length() >= 1 {
    rows[0][0]
  } else {
    ""
  }
}

///|
fn block_artifact_pin(blk : @syntax.Block, key : String) -> (String, String)? {
  let rows = block_field_toks(blk, key)
  if rows.length() == 1 && rows[0].length() == 3 && rows[0][1] == "sha256" {
    Some((rows[0][0], rows[0][2]))
  } else {
    None
  }
}

///|
fn block_names_for(blk : @syntax.Block, key : String) -> Array[String] {
  let out : Array[String] = []
  for row in block_field_toks(blk, key) {
    for tok in row {
      if tok != "," {
        for piece in tok.split(",") {
          let s = trim_str(piece.to_owned())
          if s.length() > 0 {
            out.push(s)
          }
        }
      }
    }
  }
  out
}

///|
fn parse_quint_bounds(blk : @syntax.Block) -> Array[(String, Int)] {
  let out : Array[(String, Int)] = []
  let rows = block_field_toks(blk, "bounds")
  if rows.is_empty() {
    return out
  }
  let toks = rows[0]
  let mut i = 0
  while i < toks.length() {
    let t = toks[i]
    if t == "{" || t == "}" || t == "," {
      i = i + 1
      continue
    }
    if i + 2 < toks.length() && toks[i + 1] == "=" {
      let mut acc = 0
      let mut ok = toks[i + 2].length() > 0
      for ch in toks[i + 2] {
        let cp = ch.to_int()
        if cp < 48 || cp > 57 {
          ok = false
        } else {
          acc = acc * 10 + (cp - 48)
        }
      }
      if ok {
        out.push((t, acc))
      }
      i = i + 3
    } else {
      i = i + 1
    }
  }
  out
}

///|
fn join_csv(items : Array[String]) -> String {
  let sb = StringBuilder()
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(items[i])
  }
  sb.to_string()
}

///|
fn join_sep(items : Array[String], sep : String) -> String {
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
fn quint_stdout_fd(argv : Array[String], base_dir : String) -> Result[Bytes, String] {
  let cmd : Array[String] = ["quint"]
  for a in argv {
    cmd.push(a)
  }
  let (rc, out_b, err_s) = run_capture(cmd, base_dir, [])
  if rc == 127 {
    return Err("Quint unavailable: could not execute 'quint'")
  }
  if rc != 0 {
    let detail = if trim_str(err_s).length() > 0 {
      trim_str(err_s)
    } else {
      trim_str(bytes_to_string_lossy(out_b))
    }
    let clipped = if detail.length() > 1600 {
      detail[0:1600].to_owned()
    } else {
      detail
    }
    return Err("Quint exited " + rc.to_string() + ": " + clipped)
  }
  Ok(out_b)
}

///|
/// Resolve each synthetic `q::inv` argument through Quint's compiler symbol table
/// and verify every selected name is a Boolean state predicate.
fn verify_quint_predicates(
  raw : Bytes,
  main_mod : String,
  names : Array[String],
) -> Result[Json, String] {
  let ir = @json.parse(bytes_to_string_lossy(raw)) catch {
    _ => return Err("unexpected or incomplete Quint JSON IR")
  }
  let root = match ir {
    Object(m) => m
    _ => return Err("unexpected or incomplete Quint JSON IR")
  }
  if json_str_field(root, "main") != main_mod {
    return Err("unexpected Quint main, errors or invariant selection")
  }
  match root.get("errors") {
    Some(Array(errs)) =>
      if errs.length() > 0 {
        return Err("unexpected Quint main, errors or invariant selection")
      }
    _ => return Err("unexpected Quint main, errors or invariant selection")
  }
  let expected_inv_csv = join_csv(names)
  match root.get("invariants") {
    Some(Array(invs)) =>
      if invs.length() != 1 || invs[0] != Json::string(expected_inv_csv) {
        return Err("unexpected Quint main, errors or invariant selection")
      }
    _ => return Err("unexpected Quint main, errors or invariant selection")
  }
  let table = match root.get("table") {
    Some(Object(t)) => t
    _ => return Err("unexpected or incomplete Quint JSON IR")
  }
  let types = match root.get("types") {
    Some(Object(t)) => t
    _ => return Err("unexpected or incomplete Quint JSON IR")
  }
  let decls = match root.get("modules") {
    Some(Array(mods)) => {
      let mut found : Array[Json]? = None
      for m in mods {
        match m {
          Object(mm) =>
            if json_str_field(mm, "name") == main_mod {
              match mm.get("declarations") {
                Some(Array(ds)) => {
                  found = Some(ds)
                  break
                }
                _ => ()
              }
            }
          _ => ()
        }
      }
      match found {
        Some(ds) => ds
        None => return Err("unexpected or incomplete Quint JSON IR")
      }
    }
    _ => return Err("unexpected or incomplete Quint JSON IR")
  }
  let mut sel_expr : Map[String, Json]? = None
  for d in decls {
    match d {
      Object(dm) =>
        if json_str_field(dm, "name") == "q::inv" {
          match dm.get("expr") {
            Some(Object(em)) => {
              sel_expr = Some(em)
              break
            }
            _ => ()
          }
        }
      _ => ()
    }
  }
  let selection = match sel_expr {
    Some(s) => s
    None => return Err("Quint did not resolve the requested named predicates")
  }
  if json_str_field(selection, "opcode") != "and" {
    return Err("Quint did not resolve the requested named predicates")
  }
  let args = match selection.get("args") {
    Some(Array(xs)) => xs
    _ => return Err("Quint did not resolve the requested named predicates")
  }
  if args.length() != names.length() {
    return Err("Quint did not resolve the requested named predicates")
  }
  for i = 0; i < args.length(); i = i + 1 {
    match args[i] {
      Object(am) => {
        let aname = json_str_field(am, "name")
        if aname != names[i] {
          return Err("Quint did not resolve the requested named predicates")
        }
        let akind = json_str_field(am, "kind")
        let ref_id = match am.get("id") {
          Some(v) => json_int_as_string(v)
          None => ""
        }
        let decl_ok = match table.get(ref_id) {
          Some(Object(dm)) => {
            let dk = json_str_field(dm, "kind")
            let qual = json_str_field(dm, "qualifier")
            akind == "name" &&
            dk == "def" &&
            (qual == "val" || qual == "pureval" || qual == "def" || qual == "puredef")
          }
          _ => false
        }
        let bool_ok = match types.get(ref_id) {
          Some(Object(tm)) =>
            match tm.get("type") {
              Some(Object(ty_obj)) => json_str_field(ty_obj, "kind") == "bool"
              _ => false
            }
          _ => false
        }
        if !decl_ok || !bool_ok {
          return Err(aname + " is not a Boolean state predicate")
        }
      }
      _ => return Err("Quint did not resolve the requested named predicates")
    }
  }
  Ok(ir)
}

///|
/// Verify declared `conjunction agg = m1, m2, ...` definitions match the compiled Quint IR.
fn verify_quint_conjunctions(
  ir : Json,
  main_mod : String,
  blk : @syntax.Block,
) -> Result[Unit, String] {
  let conj_rows = block_field_toks(blk, "conjunction")
  if conj_rows.is_empty() {
    return Ok(())
  }
  let root = match ir {
    Object(m) => m
    _ => return Err("unexpected Quint IR")
  }
  let table = match root.get("table") {
    Some(Object(t)) => t
    _ => return Err("unexpected Quint IR")
  }
  let decls = match root.get("modules") {
    Some(Array(mods)) => {
      let mut found : Array[Json] = []
      for m in mods {
        match m {
          Object(mm) =>
            if json_str_field(mm, "name") == main_mod {
              match mm.get("declarations") {
                Some(Array(ds)) => found = ds
                _ => ()
              }
            }
          _ => ()
        }
      }
      found
    }
    _ => return Err("unexpected Quint IR")
  }
  let selected : Map[String, Map[String, Json]] = Map([])
  for d in decls {
    match d {
      Object(dm) =>
        if json_str_field(dm, "name") == "q::inv" {
          match dm.get("expr") {
            Some(Object(em)) =>
              match em.get("args") {
                Some(Array(args)) =>
                  for a in args {
                    match a {
                      Object(am) => {
                        let aname = json_str_field(am, "name")
                        let rid = match am.get("id") {
                          Some(v) => json_int_as_string(v)
                          None => ""
                        }
                        match table.get(rid) {
                          Some(Object(td)) => selected[aname] = td
                          _ => ()
                        }
                      }
                      _ => ()
                    }
                  }
                _ => ()
              }
            _ => ()
          }
        }
      _ => ()
    }
  }

  for crow in conj_rows {
    if crow.length() < 3 || crow[1] != "=" {
      return Err("invalid conjunction declaration")
    }
    let cname = crow[0]
    let comps : Array[String] = []
    let comp_seen : Map[String, Bool] = Map([])
    for i = 2; i < crow.length(); i = i + 1 {
      if crow[i] != "," {
        if comp_seen.contains(crow[i]) || crow[i] == cname {
          return Err("invalid conjunction declaration: " + cname)
        }
        comp_seen[crow[i]] = true
        comps.push(crow[i])
      }
    }
    if comps.is_empty() || !selected.contains(cname) {
      return Err("invalid conjunction declaration: " + cname)
    }
    let target_ids : Map[String, Bool] = Map([])
    for comp in comps {
      match selected.get(comp) {
        Some(cd) => {
          let cid = match cd.get("id") {
            Some(v) => json_int_as_string(v)
            None => ""
          }
          target_ids[cid] = true
        }
        None => return Err("invalid conjunction declaration: " + cname)
      }
    }

    fn collect_leaves(
      expr : Json,
      seen : Map[String, Bool],
      out : Array[String],
    ) -> Result[Unit, String] {
      match expr {
        Object(em) => {
          let ek = json_str_field(em, "kind")
          if ek == "app" && json_str_field(em, "opcode") == "and" {
            match em.get("args") {
              Some(Array(args)) => {
                for item in args {
                  match collect_leaves(item, seen, out) {
                    Err(e) => return Err(e)
                    Ok(_) => ()
                  }
                }
                Ok(())
              }
              _ => Err("compiled " + cname + " is not the declared conjunction")
            }
          } else if ek == "name" {
            let rid = match em.get("id") {
              Some(v) => json_int_as_string(v)
              None => ""
            }
            match table.get(rid) {
              Some(Object(decl)) => {
                let did = match decl.get("id") {
                  Some(v) => json_int_as_string(v)
                  None => ""
                }
                if target_ids.contains(did) {
                  out.push(did)
                  return Ok(())
                }
                if !seen.contains(did) && json_str_field(decl, "kind") == "def" {
                  let next_seen : Map[String, Bool] = Map([])
                  seen.each(fn(k, v) { next_seen[k] = v })
                  next_seen[did] = true
                  match decl.get("expr") {
                    Some(body) => return collect_leaves(body, next_seen, out)
                    None => ()
                  }
                }
                Err("compiled " + cname + " is not the declared conjunction")
              }
              _ => Err("compiled " + cname + " is not the declared conjunction")
            }
          } else {
            Err("compiled " + cname + " is not the declared conjunction")
          }
        }
        _ => Err("compiled " + cname + " is not the declared conjunction")
      }
    }

    let root_decl = selected[cname]
    let root_id = match root_decl.get("id") {
      Some(v) => json_int_as_string(v)
      None => ""
    }
    let init_seen : Map[String, Bool] = Map([])
    init_seen[root_id] = true
    let observed : Array[String] = []
    match root_decl.get("expr") {
      Some(rexpr) =>
        match collect_leaves(rexpr, init_seen, observed) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
      None => return Err("compiled " + cname + " is not the declared conjunction")
    }
    let obs_set : Map[String, Bool] = Map([])
    for o in observed {
      obs_set[o] = true
    }
    if observed.length() != comps.length() || obs_set.length() != target_ids.length() {
      return Err("compiled " + cname + " differs from its declared conjuncts")
    }
  }
  Ok(())
}

///|
/// Live Quint compiler check matching `quint_bind.py::verify_quint`:
/// checks Quint version, compiles source with ordered checks, verifies Boolean
/// state predicates and conjunction definitions, and compares exact compiled IR
/// bytes against pinned `ir` SHA-256!
fn verify_quint_live(
  base_dir : String,
  blk : @syntax.Block,
  override_file : (String, String)?,
) -> Result[(String, String, Array[String]), String] {
  let (file_rel, file_sha) = match override_file {
    Some(p) => p
    None =>
      match block_artifact_pin(blk, "file") {
        Some(p) => p
        None => return Err("expected file path sha256 digest")
      }
  }
  let abs_file = host_realpath(resolve_rel_path(base_dir, file_rel))
  let (fexists, actual_fsha) = hash_file_on_disk(abs_file)
  if !fexists {
    return Err("file unavailable: " + file_rel)
  }
  if actual_fsha != file_sha {
    return Err("stale file: " + file_rel)
  }
  let main_mod = block_one_scalar(blk, "main")
  let version = block_one_scalar(blk, "version")
  if main_mod == "" || version == "" {
    return Err("expected main and version in quint block")
  }
  let ver_bytes = match quint_stdout_fd(["--version"], base_dir) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  if trim_str(bytes_to_string_lossy(ver_bytes)) != version {
    return Err("expected Quint " + version)
  }

  let checks = block_names_for(blk, "checks")
  if checks.is_empty() {
    return Err("checks must be nonempty and unique")
  }
  let check_seen : Map[String, Bool] = Map([])
  for c in checks {
    if check_seen.contains(c) {
      return Err("checks must be nonempty and unique")
    }
    check_seen[c] = true
  }
  let extra : Array[String] = []
  for w in block_names_for(blk, "witness") {
    extra.push(w)
  }
  for sc in block_names_for(blk, "state-constraint") {
    extra.push(sc)
  }
  let all_names : Array[String] = []
  let all_seen : Map[String, Bool] = Map([])
  for c in checks {
    all_seen[c] = true
    all_names.push(c)
  }
  for ex in extra {
    if !all_seen.contains(ex) {
      all_seen[ex] = true
      all_names.push(ex)
    }
  }
  if !is_valid_quint_name(main_mod) {
    return Err("expected a Quint declaration name")
  }
  for n in all_names {
    if !is_valid_quint_name(n) {
      return Err("expected a Quint declaration name")
    }
  }

  fn compile_for(selected : Array[String]) -> Result[(Bytes, Json), String] {
    let args = [
      "compile",
      "--target",
      "json",
      "--flatten=false",
      "--main",
      main_mod,
      "--init",
      "init",
      "--step",
      "step",
      "--invariant",
      join_csv(selected),
      abs_file,
    ]
    let raw = match quint_stdout_fd(args, base_dir) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    match verify_quint_predicates(raw, main_mod, selected) {
      Ok(ir) => Ok((raw, ir))
      Err(e) => Err(e)
    }
  }

  let (compiled_raw, compiled_ir) = match compile_for(checks) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  if override_file is None {
    match verify_quint_conjunctions(compiled_ir, main_mod, blk) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  let digest = @crypto.bytes_to_hex_string(@crypto.sha256(compiled_raw))
  if override_file is None {
    match block_artifact_pin(blk, "ir") {
      Some((ir_rel, ir_sha)) => {
        let ir_abs = resolve_rel_path(base_dir, ir_rel)
        let (iexists, actual_isha) = hash_file_on_disk(ir_abs)
        if !iexists {
          return Err("ir unavailable: " + ir_rel)
        }
        if actual_isha != ir_sha {
          return Err("stale ir: " + ir_rel)
        }
        if digest != ir_sha {
          return Err("stale Quint IR: current compilation differs from its pin")
        }
      }
      None => ()
    }
    match block_artifact_pin(blk, "proofs") {
      Some((pr_rel, pr_sha)) => {
        let pr_abs = resolve_rel_path(base_dir, pr_rel)
        let (pexists, actual_psha) = hash_file_on_disk(pr_abs)
        if !pexists {
          return Err("proofs unavailable: " + pr_rel)
        }
        if actual_psha != pr_sha {
          return Err("stale proofs: " + pr_rel)
        }
      }
      None => ()
    }
  }
  if all_names.length() != checks.length() {
    match compile_for(all_names) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  Ok((digest, main_mod, checks))
}

///|
/// Run fast `quint typecheck` on every declared `mutant` `.qnt` file in a `quint` block.
/// Invoked during `--fresh` checks so broken mutant specs fail immediately without waiting
/// for full `--exercise` simulation/verification.
fn verify_quint_mutants_typecheck(
  base_dir : String,
  blk : @syntax.Block,
) -> Array[String] {
  let errs : Array[String] = []
  for mtoks in block_field_toks(blk, "mutant") {
    // label file path sha256 digest expect violates inv1 [, inv2 ...]
    if mtoks.length() < 8 {
      errs.push("invalid mutant declaration")
      continue
    }
    let mlabel = mtoks[0]
    let mpath = mtoks[2]
    let abs_file = host_realpath(resolve_rel_path(base_dir, mpath))
    let exists = @fs.is_file(abs_file) catch { _ => false }
    if !exists {
      errs.push("mutant '" + mlabel + "' file unavailable: " + mpath)
      continue
    }
    let (rc, out_b, err_s) = run_capture(
      ["quint", "typecheck", abs_file],
      base_dir,
      [],
    )
    if rc == 127 {
      errs.push("Quint unavailable: could not execute 'quint'")
      return errs
    }
    if rc != 0 {
      let combined = trim_str(bytes_to_string_lossy(out_b) + "\n" + err_s)
      let clipped = if combined.length() > 900 {
        combined[0:900].to_owned()
      } else {
        combined
      }
      errs.push(
        "mutant '" +
        mlabel +
        "' (" +
        mpath +
        ") failed quint typecheck: " +
        clipped,
      )
    }
  }
  errs
}

///|
/// Symbolic AST for verifying Quint IR invariants are state-dependent (not closed/tautological).
priv enum QSym {
  State(String)
  Param(String)
  BoolLit(Bool)
  Atom(String, String)
  App(String, Array[QSym])
  Lam(QSym)
}

///|
fn qsym_eq(a : QSym, b : QSym) -> Bool {
  match (a, b) {
    (State(x), State(y)) => x == y
    (Param(x), Param(y)) => x == y
    (BoolLit(x), BoolLit(y)) => x == y
    (Atom(k1, v1), Atom(k2, v2)) => k1 == k2 && v1 == v2
    (Lam(x), Lam(y)) => qsym_eq(x, y)
    (App(op1, xs), App(op2, ys)) => {
      if op1 != op2 || xs.length() != ys.length() {
        return false
      }
      for i = 0; i < xs.length(); i = i + 1 {
        if !qsym_eq(xs[i], ys[i]) {
          return false
        }
      }
      true
    }
    _ => false
  }
}

///|
fn qsym_has_state(e : QSym) -> Bool {
  match e {
    State(_) => true
    Lam(inner) => qsym_has_state(inner)
    App(_, args) => {
      for a in args {
        if qsym_has_state(a) {
          return true
        }
      }
      false
    }
    _ => false
  }
}

///|
fn qsym_meaningful(e : QSym) -> Bool {
  match e {
    App("and", args) => {
      for a in args {
        if !qsym_meaningful(a) {
          return false
        }
      }
      true
    }
    _ => qsym_has_state(e)
  }
}

///|
fn check_quint_ir_state_dependent(
  ir_bytes : Bytes,
  invariants : Array[String],
) -> Result[Unit, String] {
  let ir = @json.parse(bytes_to_string_lossy(ir_bytes)) catch {
    _ => return Err("invalid Quint IR JSON")
  }
  let root = match ir {
    Object(m) => m
    _ => return Err("invalid Quint IR JSON")
  }
  let table = match root.get("table") {
    Some(Object(t)) => t
    _ => return Err("invalid Quint IR JSON")
  }
  let main_name = json_str_field(root, "main")
  let selected : Map[String, Map[String, Json]] = Map([])
  match root.get("modules") {
    Some(Array(mods)) =>
      for m in mods {
        match m {
          Object(mm) =>
            if json_str_field(mm, "name") == main_name {
              match mm.get("declarations") {
                Some(Array(ds)) =>
                  for d in ds {
                    match d {
                      Object(dm) =>
                        if json_str_field(dm, "name") == "q::inv" {
                          match dm.get("expr") {
                            Some(Object(em)) =>
                              match em.get("args") {
                                Some(Array(args)) =>
                                  for a in args {
                                    match a {
                                      Object(am) => {
                                        let nm = json_str_field(am, "name")
                                        let rid = match am.get("id") {
                                          Some(v) => json_int_as_string(v)
                                          None => ""
                                        }
                                        match table.get(rid) {
                                          Some(Object(td)) => selected[nm] = td
                                          _ => ()
                                        }
                                      }
                                      _ => ()
                                    }
                                  }
                                _ => ()
                              }
                            _ => ()
                          }
                        }
                      _ => ()
                    }
                  }
                _ => ()
              }
            }
          _ => ()
        }
      }
    _ => return Err("invalid Quint IR JSON")
  }

  fn eval_tree(
    e : Json,
    env : Map[String, QSym],
    active : Map[String, Bool],
  ) -> QSym {
    match e {
      Object(em) => {
        let kind = json_str_field(em, "kind")
        if kind == "let" {
          match em.get("expr") {
            Some(inner) => return eval_tree(inner, env, active)
            None => return Atom("let", "")
          }
        }
        if kind == "lambda" {
          match em.get("expr") {
            Some(inner) => return Lam(eval_tree(inner, env, active))
            None => return Atom("lambda", "")
          }
        }
        if kind == "bool" {
          match em.get("value") {
            Some(True) => return BoolLit(true)
            Some(False) => return BoolLit(false)
            _ => return BoolLit(false)
          }
        }
        if kind == "app" || kind == "name" {
          let eval_args : Array[QSym] = []
          match em.get("args") {
            Some(Array(xs)) =>
              for x in xs {
                eval_args.push(eval_tree(x, env, active))
              }
            _ => ()
          }
          let ref_id = match em.get("id") {
            Some(v) => json_int_as_string(v)
            None => ""
          }
          match table.get(ref_id) {
            Some(Object(decl)) => {
              let dk = json_str_field(decl, "kind")
              let target = match decl.get("id") {
                Some(v) => json_int_as_string(v)
                None => ""
              }
              if dk == "param" {
                return env.get(target).unwrap_or(Param(target))
              }
              if dk == "var" {
                return State(target)
              }
              if dk == "def" && !active.contains(target) {
                match decl.get("expr") {
                  Some(body_json) => {
                    let next_env : Map[String, QSym] = Map([])
                    env.each(fn(k, v) { next_env[k] = v })
                    let mut final_body = body_json
                    if kind == "app" {
                      match body_json {
                        Object(bm) =>
                          if json_str_field(bm, "kind") == "lambda" {
                            match (bm.get("params"), bm.get("expr")) {
                              (Some(Array(ps)), Some(be)) => {
                                let lim = if ps.length() < eval_args.length() {
                                  ps.length()
                                } else {
                                  eval_args.length()
                                }
                                for pi = 0; pi < lim; pi = pi + 1 {
                                  match ps[pi] {
                                    Object(pm) =>
                                      match pm.get("id") {
                                        Some(pv) =>
                                          next_env[json_int_as_string(pv)] = eval_args[pi]
                                        None => ()
                                      }
                                    _ => ()
                                  }
                                }
                                final_body = be
                              }
                              _ => ()
                            }
                          }
                        _ => ()
                      }
                    }
                    let next_active : Map[String, Bool] = Map([])
                    active.each(fn(k, v) { next_active[k] = v })
                    next_active[target] = true
                    return eval_tree(final_body, next_env, next_active)
                  }
                  None => ()
                }
              }
            }
            _ => ()
          }
          let op = if json_str_field(em, "opcode") != "" {
            json_str_field(em, "opcode")
          } else {
            json_str_field(em, "name")
          }
          if (op == "eq" || op == "iff" || op == "implies") &&
            eval_args.length() == 2 &&
            qsym_eq(eval_args[0], eval_args[1]) {
            return BoolLit(true)
          }
          if op == "ite" && eval_args.length() == 3 {
            if qsym_eq(eval_args[1], eval_args[2]) {
              return eval_args[1]
            }
            match eval_args[0] {
              BoolLit(true) => return eval_args[1]
              BoolLit(false) => return eval_args[2]
              _ => ()
            }
          }
          return App(op, eval_args)
        }
        let val_s = match em.get("value") {
          Some(String(s)) => s
          Some(Number(n, ..)) => n.to_string()
          _ => ""
        }
        Atom(kind, val_s)
      }
      _ => Atom("other", "")
    }
  }

  for inv in invariants {
    match selected.get(inv) {
      None => return Err("closed-prop: " + inv + " has a closed result or conjunct")
      Some(decl) =>
        match decl.get("expr") {
          Some(rexpr) => {
            let sym = eval_tree(rexpr, Map([]), Map([]))
            if !qsym_meaningful(sym) {
              return Err("closed-prop: " + inv + " has a closed result or conjunct")
            }
          }
          None => return Err("closed-prop: " + inv + " has a closed result or conjunct")
        }
    }
  }
  Ok(())
}

///|
fn find_bound_val_local(bounds : Array[(String, Int)], key : String) -> Int? {
  for p in bounds {
    if p.0 == key {
      return Some(p.1)
    }
  }
  None
}

///|
fn relative_path_simple(target_abs : String, from_dir_abs : String) -> String {
  let t_parts : Array[String] = []
  for p in target_abs.split("/") {
    let s = p.to_owned()
    if s.length() > 0 {
      t_parts.push(s)
    }
  }
  let f_parts : Array[String] = []
  for p in from_dir_abs.split("/") {
    let s = p.to_owned()
    if s.length() > 0 {
      f_parts.push(s)
    }
  }
  let mut common = 0
  while common < t_parts.length() &&
        common < f_parts.length() &&
        t_parts[common] == f_parts[common] {
    common = common + 1
  }
  let rel : Array[String] = []
  for _ in common..<f_parts.length() {
    rel.push("..")
  }
  for i = common; i < t_parts.length(); i = i + 1 {
    rel.push(t_parts[i])
  }
  if rel.is_empty() {
    "."
  } else {
    join_sep(rel, "/")
  }
}

///|
fn strip_qnt_suffix(p : String) -> String {
  if p.has_suffix(".qnt") {
    p[0:p.length() - 4].to_owned()
  } else {
    p
  }
}

///|
fn quint_import_spec(
  scratch_dir : String,
  abs_qnt_path : String,
  main_mod : String,
  bounds : Array[(String, Int)],
) -> String {
  let rel_no_ext = relative_path_simple(strip_qnt_suffix(abs_qnt_path), host_realpath(scratch_dir))
  let params : Array[String] = []
  for pair in bounds {
    if pair.0 != "max-steps" && pair.0 != "max-samples" && pair.0 != "seed" {
      params.push(pair.0 + " = " + pair.1.to_string())
    }
  }
  let inst = if params.length() > 0 {
    "(" + join_sep(params, ", ") + ")"
  } else {
    ""
  }
  let sb = StringBuilder()
  sb.write_string("import ")
  sb.write_string(main_mod)
  sb.write_string(inst)
  sb.write_string(".* from ")
  write_json_str(sb, rel_no_ext)
  sb.to_string()
}

///|
fn quint_args_fallback_to_typescript(args : Array[String]) -> Array[String]? {
  if args.is_empty() || args[0] != "run" {
    return None
  }
  for i = 0; i + 1 < args.length(); i = i + 1 {
    if args[i] == "--backend" && args[i + 1] == "rust" {
      let fb = args.copy()
      fb[i + 1] = "typescript"
      return Some(fb)
    }
  }
  None
}

///|
fn quint_observe_once(
  args : Array[String],
  witness : String,
) -> Result[String, (Int, String)] {
  let cmd : Array[String] = ["quint"]
  for a in args {
    cmd.push(a)
  }
  let (rc, out_b, err_s) = run_capture(cmd, "", [])
  if rc == 127 {
    return Err((127, "could not execute 'quint'"))
  }
  let log = bytes_to_string_lossy(out_b) + "\n" + err_s
  let lines = split_lines_lf(log)
  if witness.length() > 0 {
    let prefix = "[observed] Observed " + witness
    if rc == 0 {
      for line in lines {
        if line.has_prefix(prefix) {
          if line.length() == prefix.length() {
            return Ok("observed")
          }
          let nxt = line.code_unit_at(prefix.length()).to_int()
          let is_w = (nxt >= 65 && nxt <= 90) ||
            (nxt >= 97 && nxt <= 122) ||
            (nxt >= 48 && nxt <= 57) ||
            nxt == 95
          if !is_w {
            return Ok("observed")
          }
        }
      }
    }
  } else {
    if rc == 0 {
      for line in lines {
        if line.has_prefix("[ok] No violation found") {
          return Ok("holds")
        }
      }
    } else if rc == 1 {
      for line in lines {
        if line.has_prefix("[violation] Found an issue") {
          return Ok("violated")
        }
      }
    }
  }
  Err((rc, log))
}

///|
fn quint_observe(
  args : Array[String],
  witness : String,
) -> Result[String, String] {
  match quint_observe_once(args, witness) {
    Ok(outcome) => Ok(outcome)
    Err((rc, log)) => {
      if rc == 127 {
        return Err("Quint search incomplete: could not execute 'quint'")
      }
      // Clean fallback from `--backend rust` to `--backend typescript` if the Rust backend
      // fails/is unsupported on this Quint build (genuine violations already returned Ok("violated")).
      if rc != 0 {
        match quint_args_fallback_to_typescript(args) {
          Some(ts_args) =>
            match quint_observe_once(ts_args, witness) {
              Ok(outcome) => return Ok(outcome)
              Err(_) => ()
            }
          None => ()
        }
      }
      let tail = if log.length() > 900 {
        log[log.length() - 900:].to_owned()
      } else {
        log
      }
      Err("Quint search incomplete: " + trim_str(tail))
    }
  }
}

///|
fn build_quint_driver(
  scratch_dir : String,
  abs_qnt : String,
  main_mod : String,
  checks : Array[String],
  witness : String,
  constraints : Array[String],
  mode : String,
  bounds : Array[(String, Int)],
) -> Result[(Array[String], Map[String, String]), String] {
  let simulation = mode == "simulation"
  let args : Array[String] = [
    if simulation { "run" } else { "verify" },
    abs_qnt,
    "--main",
    main_mod,
    "--backend",
    if simulation { "rust" } else { "veil" },
  ]
  if simulation {
    for k in ["max-steps", "max-samples", "seed"] {
      match find_bound_val_local(bounds, k) {
        Some(v) => {
          args.push("--" + k)
          args.push(v.to_string())
        }
        None => ()
      }
    }
  } else if !constraints.is_empty() {
    args.push("--state-constraints")
    for c in constraints {
      args.push(c)
    }
  }
  let lookup : Map[String, String] = Map([])
  for c in checks {
    lookup[c] = c
  }
  if witness.length() > 0 {
    lookup[witness] = witness
  }
  let mut has_params = false
  for p in bounds {
    if p.0 != "max-steps" && p.0 != "max-samples" && p.0 != "seed" {
      has_params = true
    }
  }
  if mode != "bounded" && !(constraints.length() > 0 && simulation) && !has_params {
    return Ok((args, lookup))
  }
  let tag = "mars" +
    @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(abs_qnt)))[0:10].to_owned()
  let driver_mod = tag + "Driver"
  let lines : Array[String] = [
    "module " + driver_mod + " {",
    "  " + quint_import_spec(scratch_dir, abs_qnt, main_mod, bounds),
  ]
  if mode == "bounded" {
    let ms = find_bound_val_local(bounds, "max-steps").unwrap_or(0)
    lines.push("  var " + tag + "Depth: int")
    lines.push("  action " + tag + "Init = all { init, " + tag + "Depth' = 0 }")
    lines.push(
      "  action " +
      tag +
      "Step = all { " +
      tag +
      "Depth < " +
      ms.to_string() +
      ", step, " +
      tag +
      "Depth' = " +
      tag +
      "Depth + 1 }",
    )
  } else if !constraints.is_empty() && simulation {
    let guard_expr = join_sep(constraints, " and ")
    lines.push("  var " + tag + "Prefix: bool")
    lines.push("  action " + tag + "Init = all { init, " + tag + "Prefix' = true }")
    lines.push(
      "  action " +
      tag +
      "Step = all { step, " +
      tag +
      "Prefix' = (" +
      tag +
      "Prefix and (" +
      guard_expr +
      ")) }",
    )
    for i = 0; i < checks.length(); i = i + 1 {
      let cname = tag + "Check" + i.to_string()
      lookup[checks[i]] = cname
      lines.push(
        "  val " +
        cname +
        " = (" +
        tag +
        "Prefix and (" +
        guard_expr +
        ")) implies " +
        checks[i],
      )
    }
    if witness.length() > 0 {
      let oname = tag + "Observation"
      lookup["#observation"] = oname
      lines.push(
        "  val " +
        oname +
        " = " +
        tag +
        "Prefix and (" +
        guard_expr +
        ") and " +
        witness,
      )
    }
  }
  lines.push("}")
  let wrapper = scratch_dir + "/" + driver_mod + ".qnt"
  @fs.write_string_to_file(wrapper, join_sep(lines, "\n") + "\n") catch {
    _ => return Err("failed to write Quint driver file")
  }
  args[1] = wrapper
  args[3] = driver_mod
  if mode == "bounded" || (!constraints.is_empty() && simulation) {
    args.push("--init")
    args.push(tag + "Init")
    args.push("--step")
    args.push(tag + "Step")
  }
  Ok((args, lookup))
}

///|
/// Verify non-waived model invariants are state-dependent and observe the declared witness.
fn verify_model_witness_live(
  base_dir : String,
  blk : @syntax.Block,
  invariants : Array[String],
) -> Result[Unit, String] {
  if invariants.is_empty() {
    return Ok(())
  }
  let (_, main_mod, _) = match verify_quint_live(base_dir, blk, None) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match block_artifact_pin(blk, "ir") {
    Some((ir_rel, _)) => {
      let ir_bytes = @fs.read_file_to_bytes(resolve_rel_path(base_dir, ir_rel)) catch {
        _ => return Err("ir unavailable: " + ir_rel)
      }
      match check_quint_ir_state_dependent(ir_bytes, invariants) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    }
    None => return Err("missing pinned IR for model witness check")
  }
  let witness = block_one_scalar(blk, "witness")
  if witness == "" {
    return Err("missing reachable model witness")
  }
  let mode = block_one_scalar(blk, "mode")
  let constraints = block_names_for(blk, "state-constraint")
  let bounds = parse_quint_bounds(blk)
  let file_rel = match block_artifact_pin(blk, "file") {
    Some((p, _)) => p
    None => return Err("missing file pin")
  }
  let abs_qnt = host_realpath(resolve_rel_path(base_dir, file_rel))
  let scratch = match host_mkdtemp("mars-model-witness-") {
    Some(d) => d
    None => return Err("failed to create temp dir")
  }
  let witness_main = match block_one_scalar(blk, "x-witness.main") {
    "" => main_mod
    wm => {
      if !is_valid_quint_name(wm) {
        return Err("invalid x-witness.main module name: " + wm)
      }
      let qsrc = @fs.read_file_to_string(abs_qnt) catch {
        _ => return Err("cannot read Quint file for x-witness.main verification")
      }
      if !qsrc.contains("module " + wm) || !qsrc.contains("import " + main_mod + "(") {
        return Err(
          "x-witness.main '" +
          wm +
          "' must declare a concrete instantiation of '" +
          main_mod +
          "' in the same pinned .qnt file",
        )
      }
      wm
    }
  }
  let drv = build_quint_driver(
    scratch, abs_qnt, witness_main, [], witness, constraints, mode, bounds,
  )
  let outcome : Result[Unit, String] = match drv {
    Err(e) => Err(e)
    Ok((args, lookup)) => {
      let obs = lookup.get("#observation").unwrap_or(lookup.get(witness).unwrap_or(witness))
      let obs_args = args.copy()
      obs_args.push("--no-invariant")
      obs_args.push("--observation")
      obs_args.push(obs)
      match quint_observe(obs_args, obs) {
        Ok(_) => Ok(())
        Err(e) => Err(e)
      }
    }
  }
  host_rm_rf(scratch)
  outcome
}

///|
/// Convert an ITF JSON value into a Quint literal expression (port of `quint_itf.py::_value`).
fn itf_value_to_quint(v : Json) -> Result[String, String] {
  match v {
    True => Ok("true")
    False => Ok("false")
    String(s) => {
      let sb = StringBuilder()
      write_json_str(sb, s)
      Ok(sb.to_string())
    }
    Number(n, ..) => Ok(n.to_int().to_string())
    Array(xs) => {
      let parts : Array[String] = []
      for x in xs {
        match itf_value_to_quint(x) {
          Ok(s) => parts.push(s)
          Err(e) => return Err(e)
        }
      }
      Ok("List(" + join_sep(parts, ", ") + ")")
    }
    Object(m) => {
      if m.length() == 1 {
        match m.get("#bigint") {
          Some(String(s)) => return Ok(s)
          _ => ()
        }
        match m.get("#set") {
          Some(Array(xs)) => {
            let parts : Array[String] = []
            for x in xs {
              match itf_value_to_quint(x) {
                Ok(s) => parts.push(s)
                Err(e) => return Err(e)
              }
            }
            return Ok("Set(" + join_sep(parts, ", ") + ")")
          }
          _ => ()
        }
        match m.get("#tup") {
          Some(Array(xs)) => {
            let parts : Array[String] = []
            for x in xs {
              match itf_value_to_quint(x) {
                Ok(s) => parts.push(s)
                Err(e) => return Err(e)
              }
            }
            return Ok("Tup(" + join_sep(parts, ", ") + ")")
          }
          _ => ()
        }
        match m.get("#map") {
          Some(Array(pairs)) => {
            let parts : Array[String] = []
            for pair in pairs {
              match pair {
                Array(kv) if kv.length() == 2 => {
                  let ks = match itf_value_to_quint(kv[0]) {
                    Ok(s) => s
                    Err(e) => return Err(e)
                  }
                  let vs = match itf_value_to_quint(kv[1]) {
                    Ok(s) => s
                    Err(e) => return Err(e)
                  }
                  parts.push("Tup(" + ks + ", " + vs + ")")
                }
                _ => return Err("invalid ITF map entry")
              }
            }
            return Ok("Map(" + join_sep(parts, ", ") + ")")
          }
          _ => ()
        }
      }
      if m.length() == 2 && m.contains("tag") && m.contains("value") {
        let tag = json_str_field(m, "tag")
        if !is_valid_quint_name(tag) {
          return Err("invalid Quint tag in ITF")
        }
        match m.get("value") {
          Some(Object(vm)) if vm.length() == 1 && vm.get("#tup") == Some(Json::array([])) =>
            return Ok(tag)
          Some(val) => {
            let vs = match itf_value_to_quint(val) {
              Ok(s) => s
              Err(e) => return Err(e)
            }
            return Ok(tag + "(" + vs + ")")
          }
          None => ()
        }
      }
      let entries : Array[String] = []
      let mut fail_msg = ""
      m.each(fn(k, val) {
        if fail_msg != "" {
          return
        }
        if !is_valid_quint_name(k) {
          fail_msg = "invalid Quint field name in ITF: " + k
          return
        }
        match itf_value_to_quint(val) {
          Ok(vs) => entries.push(k + ": " + vs)
          Err(e) => fail_msg = e
        }
      })
      if fail_msg != "" {
        return Err(fail_msg)
      }
      Ok("{ " + join_sep(entries, ", ") + " }")
    }
    _ => Err("unsupported ITF value")
  }
}

///|
fn replay_itf_live(
  base_dir : String,
  qblk : @syntax.Block,
  trace_path : String,
  invariant_opt : String?,
) -> Result[(Int, String), String] {
  let (_, main_mod, checks) = match verify_quint_live(base_dir, qblk, None) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match invariant_opt {
    Some(inv) => {
      let mut found = false
      for c in checks {
        if c == inv {
          found = true
        }
      }
      if !found {
        return Err("ITF target is not a selected invariant")
      }
    }
    None => ()
  }
  let file_rel = match block_artifact_pin(qblk, "file") {
    Some((p, _)) => p
    None => return Err("missing quint file pin")
  }
  let abs_qnt = host_realpath(resolve_rel_path(base_dir, file_rel))
  let raw = @fs.read_file_to_bytes(trace_path) catch {
    _ => return Err("cannot read ITF trace: " + trace_path)
  }
  let trace_sha = @crypto.bytes_to_hex_string(@crypto.sha256(raw))
  let doc = @json.parse(bytes_to_string_lossy(raw)) catch {
    _ => return Err("malformed ITF JSON: " + trace_path)
  }
  let root = match doc {
    Object(m) => m
    _ => return Err("malformed ITF JSON")
  }
  let states = match root.get("states") {
    Some(Array(xs)) if xs.length() > 0 => xs
    _ => return Err("ITF requires nonempty states and a unique variable list")
  }
  let raw_vars = match root.get("vars") {
    Some(Array(vs)) => vs
    _ => return Err("ITF requires nonempty states and a unique variable list")
  }
  let vars : Array[String] = []
  let var_seen : Map[String, Bool] = Map([])
  for v in raw_vars {
    match v {
      String(s) => {
        if var_seen.contains(s) {
          return Err("ITF requires nonempty states and a unique variable list")
        }
        var_seen[s] = true
        if s != "mbt::actionTaken" && s != "mbt::nondetPicks" {
          if !is_valid_quint_name(s) {
            return Err("invalid Quint name in ITF: " + s)
          }
          vars.push(s)
        }
      }
      _ => return Err("ITF vars must be strings")
    }
  }
  // Compile flattened model to verify state variable set matches exactly
  let flat_raw = match quint_stdout_fd(
    ["compile", "--target", "json", "--flatten=true", "--main", main_mod, abs_qnt],
    base_dir,
  ) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let flat_json = @json.parse(bytes_to_string_lossy(flat_raw)) catch {
    _ => return Err("failed to parse flattened Quint IR")
  }
  let model_vars : Map[String, Bool] = Map([])
  match flat_json {
    Object(fr) =>
      match fr.get("modules") {
        Some(Array(mods)) =>
          for m in mods {
            match m {
              Object(mm) if json_str_field(mm, "name") == main_mod =>
                match mm.get("declarations") {
                  Some(Array(ds)) =>
                    for d in ds {
                      match d {
                        Object(dm) if json_str_field(dm, "kind") == "var" =>
                          model_vars[json_str_field(dm, "name")] = true
                        _ => ()
                      }
                    }
                  _ => ()
                }
              _ => ()
            }
          }
        _ => ()
      }
    _ => ()
  }
  if model_vars.length() != vars.length() {
    return Err("ITF must cover exactly the model's state variables")
  }
  for v in vars {
    if !model_vars.contains(v) {
      return Err("ITF must cover exactly the model's state variables")
    }
  }
  let bounds = parse_quint_bounds(qblk)
  match find_bound_val_local(bounds, "max-steps") {
    Some(ms) =>
      if states.length() - 1 > ms {
        return Err("trace exceeds the declared step bound")
      }
    None => ()
  }
  let scratch = match host_mkdtemp("mars-itf-") {
    Some(d) => d
    None => return Err("failed to create temp dir")
  }
  let tag = "mars" + trace_sha[0:10].to_owned()
  let lines : Array[String] = [
    "module " + tag + " {",
    "  " + quint_import_spec(scratch, abs_qnt, main_mod, bounds),
    "  var " + tag + "Index: int",
    "  action " + tag + "Init = all { init, " + tag + "Index' = 0 }",
    "  action " +
    tag +
    "Step = all { " +
    tag +
    "Index < " +
    (states.length() - 1).to_string() +
    ", step, " +
    tag +
    "Index' = " +
    tag +
    "Index + 1 }",
  ]
  let cells : Array[String] = []
  for si = 0; si < states.length(); si = si + 1 {
    match states[si] {
      Object(sm) => {
        let clauses : Array[String] = [tag + "Index == " + si.to_string()]
        for v in vars {
          match sm.get(v) {
            Some(val) =>
              match itf_value_to_quint(val) {
                Ok(qv) => clauses.push(v + " == " + qv)
                Err(e) => {
                  host_rm_rf(scratch)
                  return Err(e)
                }
              }
            None => {
              host_rm_rf(scratch)
              return Err("ITF state " + si.to_string() + " differs from declared variables")
            }
          }
        }
        cells.push("(" + join_sep(clauses, " and ") + ")")
      }
      _ => {
        host_rm_rf(scratch)
        return Err("ITF state must be an object")
      }
    }
  }
  lines.push("  val " + tag + "Match = " + join_sep(cells, " or "))
  let final_pred = "(" +
    tag +
    "Index == " +
    (states.length() - 1).to_string() +
    ")" +
    (match invariant_opt {
      Some(inv) => " and not(" + inv + ")"
      None => ""
    })
  lines.push("  val " + tag + "Final = " + final_pred)
  lines.push("}")
  let drv_path = scratch + "/" + tag + ".qnt"
  @fs.write_string_to_file(drv_path, join_sep(lines, "\n") + "\n") catch {
    _ => {
      host_rm_rf(scratch)
      return Err("failed to write ITF driver")
    }
  }
  let vargs : Array[String] = [
    "verify",
    drv_path,
    "--backend",
    "veil",
    "--main",
    tag,
    "--init",
    tag + "Init",
    "--step",
    tag + "Step",
    "--state-constraints",
    tag + "Match",
  ]
  for sc in block_names_for(qblk, "state-constraint") {
    vargs.push(sc)
  }
  vargs.push("--no-invariant")
  vargs.push("--observation")
  vargs.push(tag + "Final")
  let obs_res = quint_observe(vargs, tag + "Final")
  host_rm_rf(scratch)
  match obs_res {
    Ok(_) => Ok((states.length(), trace_sha))
    Err(e) => Err(e)
  }
}

///|
/// Execute `--exercise` across all Quint blocks (and ITF refutes/conforms evidence)
/// returning a JSON fragment (`"exercise":{...}` and optional `,"replays":{...}`).
fn run_quint_exercise(
  mod_dirs : Map[String, String],
  res : @checker.CheckResult,
  adapter_opts : Array[String],
) -> Result[String, String] {
  let adapters : Map[String, String] = Map([])
  for opt in adapter_opts {
    match opt.split_once("=") {
      Some((label_v, path_v)) => {
        let label = label_v.to_owned()
        let path = path_v.to_owned()
        let is_f = @fs.is_file(path) catch { _ => false }
        if label.length() == 0 || adapters.contains(label) || !is_f {
          return Err("Adapter requires a unique NAME=PATH to a local executable.")
        }
        adapters[label] = host_realpath(path)
      }
      None => return Err("Adapter requires a unique NAME=PATH to a local executable.")
    }
  }

  let qblocks : Array[@checker.ResolvedBlock] = []
  let qmap : Map[String, @checker.ResolvedBlock] = Map([])
  for rb in res.resolved_blocks {
    if rb.block.kind == "quint" {
      qblocks.push(rb)
      qmap[rb.qualified_id] = rb
    }
  }

  // Handle ITF evidence replays (`refutes` and `conforms`)
  let refuted_map : Map[String, Map[String, Bool]] = Map([])
  let replay_entries : Array[(String, Array[(Int, String)])] = []
  for rb in res.resolved_blocks {
    if rb.block.kind != "evidence" {
      continue
    }
    let b = rb.block
    let base_dir = mod_dirs.get(rb.prefix).unwrap_or(".")
    let ref_rows = block_field_toks(b, "refutes")
    let conf_rows = block_field_toks(b, "conforms")
    if ref_rows.is_empty() && conf_rows.is_empty() {
      continue
    }
    let measurements : Array[(Int, String)] = []
    if !ref_rows.is_empty() {
      let target = rb.prefix + ref_rows[0][0]
      let selected_checks : Map[String, Bool] = Map([])
      for c in block_names_for(b, "checks") {
        selected_checks[rb.prefix + c] = true
      }
      let matches : Array[(@checker.ResolvedBlock, String)] = []
      for qrb in qblocks {
        for mrow in block_field_toks(qrb.block, "models") {
          if mrow.length() >= 2 && qrb.prefix + mrow[1] == target {
            if selected_checks.is_empty() ||
               selected_checks.contains(qrb.qualified_id + "." + mrow[0]) {
              matches.push((qrb, mrow[0]))
            }
          }
        }
      }
      if matches.length() != 1 {
        return Err("A counterexample must identify one mapped invariant.")
      }
      let (qrb, inv) = matches[0]
      let itf_rel = match block_artifact_pin(b, "itf") {
        Some((p, _)) => p
        None => return Err("Counterexample requires a pinned ITF file")
      }
      let qbase = mod_dirs.get(qrb.prefix).unwrap_or(".")
      match replay_itf_live(qbase, qrb.block, resolve_rel_path(base_dir, itf_rel), Some(inv)) {
        Ok(m) => {
          measurements.push(m)
          let rset = match refuted_map.get(qrb.qualified_id) {
            Some(s) => s
            None => {
              let s : Map[String, Bool] = Map([])
              refuted_map[qrb.qualified_id] = s
              s
            }
          }
          rset[inv] = true
        }
        Err(e) => return Err(e)
      }
    }
    if !conf_rows.is_empty() {
      let cf = conf_rows[0]
      if cf.length() < 5 {
        return Err("Malformed conforms field")
      }
      let qid = rb.prefix + cf[0]
      let qrb = match qmap.get(qid) {
        Some(q) => q
        None => return Err("Unknown quint model in conforms: " + qid)
      }
      let trace_dir = resolve_rel_path(base_dir, cf[2])
      let runner_name = cf[4]
      let adapter_exe = match adapters.get(runner_name) {
        Some(exe) => exe
        None => return Err("Conformance needs ITF files and an authorized --adapter NAME=PATH.")
      }
      let entries = @fs.read_dir(trace_dir) catch {
        _ => return Err("Conformance needs ITF files and an authorized --adapter NAME=PATH.")
      }
      let traces : Array[String] = []
      for ent in entries {
        if ent.has_suffix(".json") {
          traces.push(ent)
        }
      }
      traces.sort()
      if traces.is_empty() {
        return Err("Conformance needs ITF files and an authorized --adapter NAME=PATH.")
      }
      let qbase = mod_dirs.get(qrb.prefix).unwrap_or(".")
      for tname in traces {
        let tpath = resolve_rel_path(trace_dir, tname)
        let m = match replay_itf_live(qbase, qrb.block, tpath, None) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let (rc, _, _) = run_capture([adapter_exe, tpath], base_dir, [])
        if rc != 0 {
          return Err("Conformance adapter rejected " + tname)
        }
        measurements.push(m)
      }
    }
    replay_entries.push((rb.qualified_id, measurements))
  }

  // Exercise each Quint model + mutant matrix + witness
  let sb = StringBuilder()
  sb.write_string("\"exercise\":{")
  for qi = 0; qi < qblocks.length(); qi = qi + 1 {
    if qi > 0 {
      sb.write_char(',')
    }
    let qrb = qblocks[qi]
    let blk = qrb.block
    let base_dir = mod_dirs.get(qrb.prefix).unwrap_or(".")
    let (ir_hash, main_mod, checks) = match verify_quint_live(base_dir, blk, None) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let mode = block_one_scalar(blk, "mode")
    let bounds = parse_quint_bounds(blk)
    let witness = block_one_scalar(blk, "witness")
    let constraints = block_names_for(blk, "state-constraint")
    let orig_file = match block_artifact_pin(blk, "file") {
      Some((p, _)) => p
      None => return Err("missing file pin in quint block")
    }
    let orig_expected : Map[String, Bool] = refuted_map.get(qrb.qualified_id).unwrap_or(Map([]))
    // models: (label_opt, rel_path, expected_violated_set)
    let models : Array[(String?, String, Map[String, Bool])] = [(None, orig_file, orig_expected)]
    let seen_labels : Map[String, Bool] = Map([])
    for mtoks in block_field_toks(blk, "mutant") {
      // label file path sha256 digest expect violates inv1 [, inv2 ...]
      if mtoks.length() < 8 {
        return Err("invalid mutant declaration")
      }
      let mlabel = mtoks[0]
      let mpath = mtoks[2]
      let msha = mtoks[4]
      if seen_labels.contains(mlabel) {
        return Err("invalid mutant declaration " + mlabel)
      }
      seen_labels[mlabel] = true
      let exp_set : Map[String, Bool] = Map([])
      for k = 7; k < mtoks.length(); k = k + 1 {
        if mtoks[k] != "," {
          if exp_set.contains(mtoks[k]) {
            return Err("invalid mutant declaration " + mlabel)
          }
          let mut in_checks = false
          for c in checks {
            if c == mtoks[k] {
              in_checks = true
            }
          }
          if !in_checks {
            return Err("invalid mutant declaration " + mlabel)
          }
          exp_set[mtoks[k]] = true
        }
      }
      match verify_quint_live(base_dir, blk, Some((mpath, msha))) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      models.push((Some(mlabel), mpath, exp_set))
    }

    let matrix : Array[(String?, String, String)] = []
    let scratch = match host_mkdtemp("mars-exploration-") {
      Some(d) => d
      None => return Err("failed to create temp dir")
    }
    for mdl in models {
      let (label_opt, rel_path, expected_set) = mdl
      let abs_path = host_realpath(resolve_rel_path(base_dir, rel_path))
      let obs_w = match label_opt {
        None => witness
        Some(_) => ""
      }
      let (drv_args, lookup) = match build_quint_driver(
        scratch, abs_path, main_mod, checks, obs_w, constraints, mode, bounds,
      ) {
        Ok(pair) => pair
        Err(e) => {
          host_rm_rf(scratch)
          return Err(e)
        }
      }
      for cname in checks {
        let iargs = drv_args.copy()
        iargs.push("--invariants")
        iargs.push(lookup.get(cname).unwrap_or(cname))
        let outcome = match quint_observe(iargs, "") {
          Ok(o) => o
          Err(e) => {
            host_rm_rf(scratch)
            return Err(e)
          }
        }
        let is_viol = outcome == "violated"
        let exp_viol = expected_set.contains(cname)
        if is_viol != exp_viol {
          host_rm_rf(scratch)
          let who = match label_opt {
            Some(l) => l
            None => "original"
          }
          return Err(who + ": " + cname + " " + outcome + "; mutant matrix mismatch")
        }
        matrix.push((label_opt, cname, outcome))
      }
      if obs_w.length() > 0 {
        let obs_name = lookup.get("#observation").unwrap_or(lookup.get(obs_w).unwrap_or(obs_w))
        let oargs = drv_args.copy()
        oargs.push("--no-invariant")
        oargs.push("--observation")
        oargs.push(obs_name)
        match quint_observe(oargs, obs_name) {
          Ok(_) => ()
          Err(e) => {
            host_rm_rf(scratch)
            return Err(e)
          }
        }
      }
    }
    host_rm_rf(scratch)

    write_json_str(sb, qrb.qualified_id)
    sb.write_string(":{\"mode\":")
    write_json_str(sb, mode)
    sb.write_string(",\"bounds\":{")
    for bi = 0; bi < bounds.length(); bi = bi + 1 {
      if bi > 0 {
        sb.write_char(',')
      }
      write_json_str(sb, bounds[bi].0)
      sb.write_char(':')
      sb.write_string(bounds[bi].1.to_string())
    }
    sb.write_string("},\"witness\":")
    if witness.length() > 0 {
      write_json_str(sb, witness)
    } else {
      sb.write_string("null")
    }
    sb.write_string(",\"constraints\":")
    write_json_str_array(sb, constraints)
    sb.write_string(",\"ir_hash\":")
    write_json_str(sb, ir_hash)
    sb.write_string(",\"matrix\":[")
    for mi = 0; mi < matrix.length(); mi = mi + 1 {
      if mi > 0 {
        sb.write_char(',')
      }
      let cell = matrix[mi]
      sb.write_string("{\"mutant\":")
      match cell.0 {
        Some(l) => write_json_str(sb, l)
        None => sb.write_string("null")
      }
      sb.write_string(",\"invariant\":")
      write_json_str(sb, cell.1)
      sb.write_string(",\"outcome\":")
      write_json_str(sb, cell.2)
      sb.write_char('}')
    }
    sb.write_string("]}")
  }
  sb.write_char('}')

  if !replay_entries.is_empty() {
    sb.write_string(",\"replays\":{")
    for ri = 0; ri < replay_entries.length(); ri = ri + 1 {
      if ri > 0 {
        sb.write_char(',')
      }
      write_json_str(sb, replay_entries[ri].0)
      sb.write_string(":[")
      let ms = replay_entries[ri].1
      for mi = 0; mi < ms.length(); mi = mi + 1 {
        if mi > 0 {
          sb.write_char(',')
        }
        sb.write_string("{\"states\":")
        sb.write_string(ms[mi].0.to_string())
        sb.write_string(",\"sha256\":")
        write_json_str(sb, ms[mi].1)
        sb.write_char('}')
      }
      sb.write_char(']')
    }
    sb.write_char('}')
  }
  Ok(sb.to_string())
}

///|
/// Locate `MarsAudit.lean` cleanly without hardcoded paths:
/// prefers self-contained `libs/mars/lean/MarsAudit.lean` (or standalone `<mars>/lean/MarsAudit.lean`),
/// then falls back to `mars-next/lean/MarsAudit.lean`, and finally `MARS_AUDIT`.
fn find_mars_audit_lean(mars_file : String) -> String? {
  let seeds : Array[String] = []
  let argv = @env.args()
  if argv.length() > 0 {
    seeds.push(path_dirname(host_realpath(argv[0])))
  }
  seeds.push(host_realpath("."))
  if mars_file.length() > 0 {
    seeds.push(path_dirname(host_realpath(mars_file)))
  }
  // Pass 1: self-contained `libs/mars/lean/MarsAudit.lean` (or standalone `lean/MarsAudit.lean` outside `mars-next`)
  for seed in seeds {
    let mut cur = seed
    for _ in 0..<10 {
      let base = if cur == "/" { "" } else { cur }
      let cand_libs = base + "/libs/mars/lean/MarsAudit.lean"
      if (@fs.is_file(cand_libs) catch { _ => false }) {
        return Some(host_realpath(cand_libs))
      }
      if !cur.has_suffix("/mars-next") {
        let cand_local = base + "/lean/MarsAudit.lean"
        if (@fs.is_file(cand_local) catch { _ => false }) {
          return Some(host_realpath(cand_local))
        }
      }
      let parent = path_dirname(cur)
      if parent == cur || parent.length() == 0 {
        break
      }
      cur = parent
    }
  }
  // Pass 2: legacy fallback `mars-next/lean/MarsAudit.lean`
  for seed in seeds {
    let mut cur = seed
    for _ in 0..<10 {
      let base = if cur == "/" { "" } else { cur }
      for suffix in ["/mars-next/lean/MarsAudit.lean", "/lean/MarsAudit.lean"] {
        let cand = base + suffix
        if (@fs.is_file(cand) catch { _ => false }) {
          return Some(host_realpath(cand))
        }
      }
      let parent = path_dirname(cur)
      if parent == cur || parent.length() == 0 {
        break
      }
      cur = parent
    }
  }
  // Pass 3: explicit `MARS_AUDIT` environment variable fallback
  let env_p = host_getenv("MARS_AUDIT")
  if env_p.length() > 0 {
    if (@fs.is_file(env_p) catch { _ => false }) {
      return Some(host_realpath(env_p))
    }
  }
  None
}

///|
fn extract_lean_import_deps(source : String) -> Array[String] {
  let out : Array[String] = []
  for raw_line in split_lines_lf(source) {
    let line = trim_str(raw_line)
    let mut rest = line
    if rest.has_prefix("public ") {
      rest = trim_str(rest[7:].to_owned())
    }
    if rest.has_prefix("import ") {
      rest = trim_str(rest[7:].to_owned())
      if rest.has_prefix("all ") {
        rest = trim_str(rest[4:].to_owned())
      }
      let sb = StringBuilder()
      for ch in rest {
        let cp = ch.to_int()
        if (cp >= 65 && cp <= 90) ||
           (cp >= 97 && cp <= 122) ||
           (cp >= 48 && cp <= 57) ||
           cp == 95 ||
           cp == 46 {
          sb.write_char(ch)
        } else {
          break
        }
      }
      let mname = sb.to_string()
      if mname.length() > 0 {
        out.push(mname)
      }
    }
  }
  out
}

///|
fn module_to_rel_path(mod_name : String, ext : String) -> String {
  mod_name.replace_all(old=".", new="/") + ext
}

///|
fn utf8_hex_cmd(s : String) -> String {
  @crypto.bytes_to_hex_string(@utf8.encode(s))
}

///|
fn run_tool_strict(
  argv : Array[String],
  cwd : String,
  extra_env : Array[(String, String)],
) -> Result[String, String] {
  let (rc, out_b, err_s) = run_capture(argv, cwd, extra_env)
  let out_s = bytes_to_string_lossy(out_b)
  if rc == 127 {
    return Err(argv[0] + " unavailable: executable not found")
  }
  if rc != 0 {
    let combined = trim_str(err_s + "\n" + out_s)
    let clipped = if combined.length() > 5000 {
      combined[combined.length() - 5000:].to_owned()
    } else {
      combined
    }
    return Err(
      if clipped.length() > 0 {
        clipped
      } else {
        argv[0] + " exited " + rc.to_string()
      },
    )
  }
  Ok(out_s)
}

///|
fn resolve_veil_workspace(base_dir : String) -> Result[String, String] {
  let out = match run_tool_strict(["quint", "veil", "status"], base_dir, []) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let ready : Array[String] = []
  for line in split_lines_lf(out) {
    if line.has_prefix("ready ") {
      ready.push(trim_str(line[6:].to_owned()))
    }
  }
  if ready.length() != 1 {
    return Err("Quint Veil workspace is unavailable; run quint veil install")
  }
  Ok(host_realpath(ready[0]))
}

///|
fn resolve_quint_veil_lib(base_dir : String) -> Result[String, String] {
  let qexe = host_which("quint")
  if qexe == "" {
    return Err("Quint is missing")
  }
  let dir = path_dirname(qexe)
  let direct = dir + "/veilProofs.js"
  let is_direct = @fs.is_file(direct) catch { _ => false }
  if is_direct {
    return Ok(dir)
  }
  let npm_root = match run_tool_strict(["npm", "root", "-g"], base_dir, []) {
    Ok(s) => trim_str(s)
    Err(_) => return Err("Cannot locate Quint veilProofs.js")
  }
  let cand = npm_root + "/@informalsystems/quint/dist/src"
  let ok = @fs.is_file(cand + "/veilProofs.js") catch { _ => false }
  if ok {
    Ok(cand)
  } else {
    Err("Cannot locate Quint veilProofs.js")
  }
}

///|
fn prepare_veil_model_for_lean(
  base_dir : String,
  qblk : @syntax.Block,
  work_dir : String,
  module_name : String,
) -> Result[String, String] {
  let (ir_hash, main_mod, checks) = match verify_quint_live(base_dir, qblk, None) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (ir_rel, ir_sha) = match block_artifact_pin(qblk, "ir") {
    Some(p) => p
    None => return Err("missing pinned IR for Veil model import")
  }
  if ir_hash != ir_sha {
    return Err("stale model IR")
  }
  let workspace = match resolve_veil_workspace(base_dir) {
    Ok(w) => w
    Err(e) => return Err(e)
  }
  let raw_ir = @fs.read_file_to_bytes(resolve_rel_path(base_dir, ir_rel)) catch {
    _ => return Err("cannot read model IR")
  }
  if @crypto.bytes_to_hex_string(@crypto.sha256(raw_ir)) != ir_sha {
    return Err("model IR changed during elaboration")
  }
  let model_json_name = module_name + ".json"
  @fs.write_bytes_to_file(work_dir + "/" + model_json_name, raw_ir) catch {
    _ => return Err("failed to stage model IR")
  }
  let lines : Array[String] = [
    "module",
    "public import Quint",
    "quint_module \"" +
    model_json_name +
    "\" (main := " +
    main_mod +
    ") (invariants := [" +
    join_sep(checks, ", ") +
    "])",
  ]
  for inv in checks {
    lines.push("public def mars_model_" + inv + " : Prop := holds% " + inv)
  }
  lines.push("end " + main_mod)
  let src_path = work_dir + "/" + module_name + ".lean"
  let olean_path = work_dir + "/" + module_name + ".olean"
  @fs.write_string_to_file(src_path, join_sep(lines, "\n") + "\n") catch {
    _ => return Err("failed to write model Lean wrapper")
  }
  let existing_lp = host_getenv("LEAN_PATH")
  let lp = if existing_lp.length() > 0 {
    work_dir + ":" + existing_lp
  } else {
    work_dir
  }
  match run_tool_strict(
    [
      "lake",
      "env",
      "lean",
      "-DwarningAsError=true",
      "--root",
      work_dir,
      "-o",
      olean_path,
      src_path,
    ],
    workspace,
    [("LEAN_PATH", lp)],
  ) {
    Ok(_) => Ok(workspace)
    Err(e) => Err(e)
  }
}

///|
let veil_generate_js : String =
  #|const fs = require("node:fs");
  #|const path = require("node:path");
  #|const crypto = require("node:crypto");
  #|const [lib, requestFile] = process.argv.slice(1);
  #|const {proofSources} = require(path.join(lib, "veilProofs.js"));
  #|const {moduleSource} = require(path.join(lib, "veil.js"));
  #|const r = JSON.parse(fs.readFileSync(requestFile, "utf8"));
  #|const text = file => fs.readFileSync(file, "utf8");
  #|const sources = proofSources({text:text(r.proofs), path:r.proofs}, name => {
  #|  const file = path.join(path.dirname(r.proofs), ...name.split(".")) + ".lean";
  #|  if (!fs.existsSync(file)) return undefined;
  #|  const bytes = fs.readFileSync(file);
  #|  const actual = crypto.createHash("sha256").update(bytes).digest("hex");
  #|  if (r.imports[fs.realpathSync(file)] !== actual)
  #|    throw new Error("unbound or stale local proof import: " + name);
  #|  return {text:bytes.toString("utf8"),path:file};
  #|}, r.main, r.checks, []);
  #|if (sources.isLeft()) throw new Error(sources.value);
  #|const {entry, options, modules} = sources.value;
  #|const helper = name => modules.has(name) ? "MarsHelpers." + name : undefined;
  #|const files = {};
  #|function generate(name, checked) {
  #|  const deps = [];
  #|  const source = checked.source("MarsQuintSpec", i => {
  #|    const h = helper(i);
  #|    if (h) deps.push(h);
  #|    return h;
  #|  });
  #|  files[name] = {source, deps};
  #|}
  #|for (const [name, file] of modules) generate(helper(name), file.checked);
  #|generate("MarsQuintProof", entry);
  #|files.MarsQuintSpec = {source:moduleSource("model.json", r.main, options, []), deps:[]};
  #|process.stdout.write(JSON.stringify(files));

///|
fn verify_veil_group(
  base_dir : String,
  qblk : @syntax.Block,
  bindings : Array[(String, String, String)],
  res : @checker.CheckResult,
  auditor_path : String,
  pinned_imports : Map[String, String],
) -> Result[Array[String], String] {
  if bindings.is_empty() {
    return Ok([])
  }
  let (ir_hash, main_mod, checks) = match verify_quint_live(base_dir, qblk, None) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (ir_rel, ir_sha) = match block_artifact_pin(qblk, "ir") {
    Some(p) => p
    None => return Err("missing pinned IR for Veil audit")
  }
  let (proofs_rel, _) = match block_artifact_pin(qblk, "proofs") {
    Some(p) => p
    None => return Err("missing pinned proofs for Veil audit")
  }
  if ir_hash != ir_sha {
    return Err("stale model IR")
  }
  for b in bindings {
    let mut found_inv = false
    for c in checks {
      if c == b.2 {
        found_inv = true
      }
    }
    if !found_inv || !is_valid_lean_decl(b.1) {
      return Err(b.0 + ": invalid invariant or declaration binding")
    }
  }
  let lib_dir = match resolve_quint_veil_lib(base_dir) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let workspace = match resolve_veil_workspace(base_dir) {
    Ok(w) => w
    Err(e) => return Err(e)
  }
  let work = match host_mkdtemp("mars-veil-") {
    Some(d) => d
    None => return Err("failed to create Veil scratch directory")
  }

  // Write request.json for veilProofs.js generator
  let req_sb = StringBuilder()
  req_sb.write_string("{\"proofs\":")
  write_json_str(req_sb, host_realpath(resolve_rel_path(base_dir, proofs_rel)))
  req_sb.write_string(",\"main\":")
  write_json_str(req_sb, main_mod)
  req_sb.write_string(",\"checks\":")
  write_json_str_array(req_sb, checks)
  req_sb.write_string(",\"imports\":{")
  let mut first_imp = true
  pinned_imports.each(fn(p, h) {
    if !first_imp {
      req_sb.write_char(',')
    }
    first_imp = false
    write_json_str(req_sb, host_realpath(p))
    req_sb.write_char(':')
    write_json_str(req_sb, h)
  })
  req_sb.write_string("}}")
  @fs.write_string_to_file(work + "/request.json", req_sb.to_string()) catch {
    _ => {
      host_rm_rf(work)
      return Err("failed to write Veil request.json")
    }
  }

  let gen_out = match run_tool_strict(
    ["node", "-e", veil_generate_js, lib_dir, "request.json"],
    work,
    [],
  ) {
    Ok(s) => s
    Err(e) => {
      host_rm_rf(work)
      return Err(e)
    }
  }
  let files_json = @json.parse(gen_out) catch {
    _ => {
      host_rm_rf(work)
      return Err("failed to parse Veil generated sources JSON")
    }
  }
  let files_map : Map[String, (String, Array[String])] = Map([])
  match files_json {
    Object(fm) =>
      fm.each(fn(name, entry) {
        match entry {
          Object(em) => {
            let src_s = json_str_field(em, "source")
            let deps : Array[String] = []
            match em.get("deps") {
              Some(Array(ds)) =>
                for d in ds {
                  match d {
                    String(ds_name) => deps.push(ds_name)
                    _ => ()
                  }
                }
              _ => ()
            }
            files_map[name] = (src_s, deps)
          }
          _ => ()
        }
      })
    _ => {
      host_rm_rf(work)
      return Err("malformed Veil sources JSON")
    }
  }

  let raw_ir = @fs.read_file_to_bytes(resolve_rel_path(base_dir, ir_rel)) catch {
    _ => {
      host_rm_rf(work)
      return Err("cannot read model IR")
    }
  }
  if @crypto.bytes_to_hex_string(@crypto.sha256(raw_ir)) != ir_sha {
    host_rm_rf(work)
    return Err("model IR changed during audit")
  }
  @fs.write_bytes_to_file(work + "/model.json", raw_ir) catch {
    _ => {
      host_rm_rf(work)
      return Err("failed to write model.json")
    }
  }

  let exp_lines : Array[String] = [
    "module",
    "public import MarsQuintSpec",
    "veil module " + main_mod,
  ]
  let audit_sb = StringBuilder()
  audit_sb.write_char('[')
  for i = 0; i < bindings.length(); i = i + 1 {
    let (row_id, decl, inv) = bindings[i]
    let exp_name = "mars_expected_" + i.to_string()
    exp_lines.push("public def " + exp_name + " : Prop := holds% " + inv)
    let (allow, deny) = @emit.row_trust_budgets(res, row_id)
    if i > 0 {
      audit_sb.write_char(',')
    }
    audit_sb.write_string("{\"row\":")
    write_json_str(audit_sb, row_id)
    audit_sb.write_string(",\"status\":\"bound\",\"actual\":")
    write_json_str(audit_sb, decl)
    audit_sb.write_string(",\"expected\":")
    write_json_str(audit_sb, main_mod + "." + exp_name)
    audit_sb.write_string(",\"allow\":")
    write_json_str_array(audit_sb, allow)
    audit_sb.write_string(",\"deny\":")
    write_json_str_array(audit_sb, deny)
    audit_sb.write_char('}')
  }
  audit_sb.write_char(']')
  exp_lines.push("end " + main_mod)
  files_map["MarsQuintExpected"] = (join_sep(exp_lines, "\n") + "\n", [])
  @fs.write_string_to_file(work + "/audit.json", audit_sb.to_string()) catch {
    _ => {
      host_rm_rf(work)
      return Err("failed to write Veil audit.json")
    }
  }

  let existing_lp = host_getenv("LEAN_PATH")
  let lp = if existing_lp.length() > 0 {
    work + ":" + existing_lp
  } else {
    work
  }
  let done : Map[String, Bool] = Map([])
  let visiting : Map[String, Bool] = Map([])

  fn build_veil_mod(mname : String) -> Result[Unit, String] {
    if done.contains(mname) {
      return Ok(())
    }
    if visiting.contains(mname) {
      return Err("cyclic Lean import at " + mname)
    }
    visiting[mname] = true
    let (src_s, deps) = match files_map.get(mname) {
      Some(v) => v
      None => return Err("missing Veil module " + mname)
    }
    for d in deps {
      match build_veil_mod(d) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    }
    let fpath = work + "/" + module_to_rel_path(mname, ".lean")
    let opath = work + "/" + module_to_rel_path(mname, ".olean")
    ignore(host_mkdir_p(path_dirname(fpath)))
    @fs.write_string_to_file(fpath, src_s) catch {
      _ => return Err("failed to write " + mname + ".lean")
    }
    match run_tool_strict(
      [
        "lake",
        "env",
        "lean",
        "-DwarningAsError=true",
        "--root",
        work,
        "-o",
        opath,
        fpath,
      ],
      workspace,
      [("LEAN_PATH", lp)],
    ) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    visiting.remove(mname)
    done[mname] = true
    Ok(())
  }

  for target in ["MarsQuintSpec", "MarsQuintProof", "MarsQuintExpected"] {
    match build_veil_mod(target) {
      Err(e) => {
        host_rm_rf(work)
        return Err(e)
      }
      Ok(_) => ()
    }
  }

  let run_res = run_tool_strict(
    [
      "lake",
      "env",
      "lean",
      "-DwarningAsError=true",
      "--run",
      auditor_path,
      "MarsQuintProof",
      "MarsQuintExpected",
      work + "/audit.json",
    ],
    workspace,
    [("LEAN_PATH", lp)],
  )
  host_rm_rf(work)
  match run_res {
    Err(e) => Err(e)
    Ok(_) => {
      let confirmed : Array[String] = []
      for b in bindings {
        confirmed.push(b.0)
      }
      Ok(confirmed)
    }
  }
}

///|
/// Execute real Lean 4.35.0 elaboration (`-DwarningAsError=true`), ordinary
/// `MarsAudit.lean --ordinary` verification, and (when `full_audit` is true)
/// independent Veil proof verification + non-vacuity witness observation!
/// Returns `Ok((audited_row_ids, audit_log))` or `Err(error_message)`.
fn run_lean_and_veil_audit(
  mars_file : String,
  mod_dirs : Map[String, String],
  res : @checker.CheckResult,
  full_audit : Bool,
  ordinary_audit : Bool,
) -> Result[(Array[String], String), String] {
  let (generated_lean, manifest_json, bound_top_rows) = @emit.emit_lean_bundle(
    res,
    full_audit || ordinary_audit,
  )

  // Determine whether ordinary Lean elaboration is required (matches `lean_emit.py:437-445`)
  let mut has_ordinary = false
  for rb in res.resolved_blocks {
    let b = rb.block
    if b.kind == "statement" || b.kind == "assumption" || b.kind == "policy" {
      has_ordinary = true
      break
    }
    if b.kind == "requirement" {
      let mut is_veil = false
      let mut has_formal_part = false
      for f in b.fields {
        if f.key == "proof" && f.raw_args.length() > 0 && f.raw_args[0] == "veil" {
          is_veil = true
        }
        if f.key == "THE" || f.key == "subject" || f.key == "WHERE" {
          has_formal_part = true
        }
      }
      if !is_veil && has_formal_part {
        has_ordinary = true
        break
      }
    }
  }

  // Check whether any Veil bindings exist when `full_audit` is requested
  let veil_groups : Map[String, Array[(String, String, String)]] = Map([])
  let veil_group_order : Array[String] = []
  let rblock_map : Map[String, @checker.ResolvedBlock] = Map([])
  for rb in res.resolved_blocks {
    rblock_map[rb.qualified_id] = rb
    if rb.block.kind == "requirement" {
      for f in rb.block.fields {
        if f.key == "proof" &&
           f.raw_args.length() >= 7 &&
           f.raw_args[0] == "veil" &&
           f.raw_args[3] == "quint" &&
           f.raw_args[5] == "invariant" {
          let qid = rb.prefix + f.raw_args[4]
          let decl = f.raw_args[1]
          let inv = f.raw_args[6]
          match veil_groups.get(qid) {
            Some(arr) => arr.push((rb.qualified_id, decl, inv))
            None => {
              veil_group_order.push(qid)
              veil_groups[qid] = [(rb.qualified_id, decl, inv)]
            }
          }
        }
      }
    }
  }

  let needs_auditor = has_ordinary || (full_audit && !veil_group_order.is_empty())
  if !needs_auditor {
    return Ok(([], ""))
  }
  let auditor_path = match find_mars_audit_lean(mars_file) {
    Some(p) => p
    None => return Err("MarsAudit.lean is missing (set MARS_AUDIT or run within repository)")
  }

  // Collect all pinned `lean-import` files across root + imported modules
  let lean_files : Map[String, String] = Map([]) // mod_name -> abs_src_path
  let lean_pins : Map[String, String] = Map([]) // abs_src_path -> sha256
  let lean_mod_names : Array[String] = []
  let all_mod_dirs : Array[(String, Array[@syntax.Directive])] = [("", res.doc.directives)]
  for im in res.imported_modules {
    all_mod_dirs.push((im.prefix, im.doc.directives))
  }
  for pair in all_mod_dirs {
    let pref = pair.0
    let mdir = mod_dirs.get(pref).unwrap_or(path_dirname(mars_file))
    for d in pair.1 {
      if d.kind == "lean-import" {
        let mname = d.alias_name
        let abs_src = host_realpath(resolve_rel_path(mdir, d.target_path))
        match lean_files.get(mname) {
          Some(prev) =>
            if prev != abs_src {
              return Err("Ambiguous Lean module " + mname)
            }
          None => {
            lean_files[mname] = abs_src
            lean_mod_names.push(mname)
          }
        }
        lean_pins[abs_src] = d.sha256
      }
    }
  }

  let logs : Array[String] = []
  let audited : Array[String] = []

  // 1. Ordinary Lean elaboration & audit
  if has_ordinary {
    let work = match host_mkdtemp("mars-lean-") {
      Some(d) => d
      None => return Err("failed to create Lean scratch directory")
    }
    let mut cwd = work
    let mut lean_cmd : Array[String] = [
      "lean",
      "+leanprover/lean4:v4.35.0",
      "-DwarningAsError=true",
      "--root",
      work,
    ]
    let mut lean_path = work

    // If any ordinary row USES a Veil model row, prepare its MarsModel<hex> .olean first!
    for rb in res.resolved_blocks {
      if rb.block.kind == "quint" {
        let mmod = "MarsModel" + utf8_hex_cmd(rb.qualified_id)
        if generated_lean.contains("import " + mmod + "\n") {
          let qdir = mod_dirs.get(rb.prefix).unwrap_or(path_dirname(mars_file))
          match prepare_veil_model_for_lean(qdir, rb.block, work, mmod) {
            Ok(ws) => {
              cwd = ws
              lean_cmd = [
                "lake",
                "env",
                "lean",
                "-DwarningAsError=true",
                "--root",
                work,
              ]
              let existing_lp = host_getenv("LEAN_PATH")
              lean_path = if existing_lp.length() > 0 {
                work + ":" + existing_lp
              } else {
                work
              }
            }
            Err(e) => {
              host_rm_rf(work)
              return Err(e)
            }
          }
        }
      }
    }

    let all_src_files : Map[String, String] = Map([])
    lean_files.each(fn(k, v) { all_src_files[k] = v })
    all_src_files["MarsAudit"] = auditor_path
    let compile_order : Array[String] = ["MarsAudit"]
    for m in lean_mod_names {
      compile_order.push(m)
    }

    let built : Map[String, Bool] = Map([])
    let visiting : Map[String, Bool] = Map([])

    fn compile_lean_mod(mname : String) -> Result[Unit, String] {
      if built.contains(mname) {
        return Ok(())
      }
      if visiting.contains(mname) {
        return Err("Cyclic pinned Lean imports at " + mname)
      }
      visiting[mname] = true
      let src_path = match all_src_files.get(mname) {
        Some(p) => p
        None => return Ok(())
      }
      let raw_bytes = @fs.read_file_to_bytes(src_path) catch {
        _ => return Err("Cannot read Lean source: " + src_path)
      }
      match lean_pins.get(src_path) {
        Some(expected_sha) => {
          let actual_sha = @crypto.bytes_to_hex_string(@crypto.sha256(raw_bytes))
          if actual_sha != expected_sha {
            return Err("Pinned Lean source changed during compilation: " + src_path)
          }
        }
        None => ()
      }
      let dst_lean = work + "/" + module_to_rel_path(mname, ".lean")
      let dst_olean = work + "/" + module_to_rel_path(mname, ".olean")
      ignore(host_mkdir_p(path_dirname(dst_lean)))
      @fs.write_bytes_to_file(dst_lean, raw_bytes) catch {
        _ => return Err("Failed to stage Lean file: " + mname)
      }
      for dep in extract_lean_import_deps(bytes_to_string_lossy(raw_bytes)) {
        if all_src_files.contains(dep) {
          match compile_lean_mod(dep) {
            Err(e) => return Err(e)
            Ok(_) => ()
          }
        }
      }
      let cmd = lean_cmd.copy()
      cmd.push("-o")
      cmd.push(dst_olean)
      cmd.push(dst_lean)
      match run_tool_strict(cmd, cwd, [("LEAN_PATH", lean_path)]) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      visiting.remove(mname)
      built[mname] = true
      Ok(())
    }

    for mname in compile_order {
      match compile_lean_mod(mname) {
        Err(e) => {
          host_rm_rf(work)
          return Err(e)
        }
        Ok(_) => ()
      }
    }

    let gen_lean_path = work + "/MarsGenerated.lean"
    let gen_olean_path = work + "/MarsGenerated.olean"
    @fs.write_string_to_file(gen_lean_path, generated_lean) catch {
      _ => {
        host_rm_rf(work)
        return Err("Failed to write MarsGenerated.lean")
      }
    }
    let gen_cmd = lean_cmd.copy()
    gen_cmd.push("-o")
    gen_cmd.push(gen_olean_path)
    gen_cmd.push(gen_lean_path)
    let mut step_out = match run_tool_strict(gen_cmd, cwd, [("LEAN_PATH", lean_path)]) {
      Ok(s) => s
      Err(e) => {
        host_rm_rf(work)
        return Err(e)
      }
    }
    if (full_audit || ordinary_audit) && manifest_json != "[]" {
      let man_path = work + "/mars-manifest.json"
      @fs.write_string_to_file(man_path, manifest_json) catch {
        _ => {
          host_rm_rf(work)
          return Err("Failed to write mars-manifest.json")
        }
      }
      let audit_cmd = lean_cmd.copy()
      audit_cmd.push("--run")
      audit_cmd.push(auditor_path)
      audit_cmd.push("--ordinary")
      audit_cmd.push("MarsGenerated")
      audit_cmd.push(man_path)
      for m in lean_mod_names {
        audit_cmd.push(m)
      }
      step_out = match run_tool_strict(audit_cmd, cwd, [("LEAN_PATH", lean_path)]) {
        Ok(s) => s
        Err(e) => {
          host_rm_rf(work)
          return Err(e)
        }
      }
      if full_audit {
        for r in bound_top_rows {
          audited.push(r)
        }
      }
    }
    host_rm_rf(work)
    if trim_str(step_out).length() > 0 {
      logs.push(trim_str(step_out))
    }
  }

  // 2. Veil model proof audit (only when `full_audit` is true!)
  if full_audit {
    for qid in veil_group_order {
      let entries = veil_groups[qid]
      let qrb = match rblock_map.get(qid) {
        Some(r) => r
        None => return Err("Unknown quint block for Veil audit: " + qid)
      }
      let qdir = mod_dirs.get(qrb.prefix).unwrap_or(path_dirname(mars_file))
      let nonwaived : Array[String] = []
      for ent in entries {
        let mut is_triv = false
        match rblock_map.get(ent.0) {
          Some(erb) =>
            for f in erb.block.fields {
              if f.key == "trivial" {
                is_triv = true
              }
            }
          None => ()
        }
        if !is_triv {
          nonwaived.push(ent.2)
        }
      }
      if !nonwaived.is_empty() {
        match verify_model_witness_live(qdir, qrb.block, nonwaived) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
      }
      let confirmed = match verify_veil_group(
        qdir, qrb.block, entries, res, auditor_path, lean_pins,
      ) {
        Ok(c) => c
        Err(e) => return Err(e)
      }
      if confirmed.length() != entries.length() {
        return Err("Incomplete model audit")
      }
      for ent in entries {
        audited.push(ent.0)
        logs.push("CHECKED " + ent.0 + " " + ent.1)
      }
    }
  }

  Ok((audited, join_sep(logs, "\n")))
}

///|
priv struct MoonProveTargetReport {
  row_id : String
  target : String
  pkg_rel : String
  declared_status : String
  live_status : String
  goals_proved : Int
}

///|
fn find_moon_exe() -> String {
  let w = host_which("moon")
  if w.length() > 0 {
    return w
  }
  let home = host_getenv("HOME")
  if home.length() > 0 {
    let cand = home + "/.moon/bin/moon"
    if (@fs.is_file(cand) catch { _ => false }) {
      return cand
    }
  }
  ""
}

///|
fn find_enclosing_moon_mod(start_dir : String) -> String? {
  let mut cur = host_realpath(start_dir)
  for _ in 0..<16 {
    let cand = (if cur == "/" { "" } else { cur }) + "/moon.mod"
    if (@fs.is_file(cand) catch { _ => false }) {
      return Some(cur)
    }
    let parent = path_dirname(cur)
    if parent == cur || parent.length() == 0 {
      break
    }
    cur = parent
  }
  None
}

///|
/// Execute live `moon prove` verification for every block carrying `x-moonprove.status`
/// and `x-moonprove.target`, producing a real `@receipts.ProofReceipt` from the emitted
/// `.mlw` + `.proof.json` artifacts and strictly validating it via
/// `@receipts.validate_proof_receipt` (including target symbol & expected goal ID checks).
fn verify_all_moonprove_blocks(
  mars_file : String,
  mod_dirs : Map[String, String],
  res : @checker.CheckResult,
) -> (Array[MoonProveTargetReport], Array[@syntax.Diagnostic]) {
  let reports : Array[MoonProveTargetReport] = []
  let errs : Array[@syntax.Diagnostic] = []
  if !host_is_native() {
    return (reports, errs)
  }
  let items : Array[(@checker.ResolvedBlock, String, String, String, @syntax.Span)] = []
  for rb in res.resolved_blocks {
    let mut mp_status = ""
    let mut mp_target = ""
    let mut mp_prelude = "default"
    let mut mp_span = rb.block.span
    for f in rb.block.fields {
      if f.key == "x-moonprove.status" && f.raw_args.length() > 0 {
        mp_status = f.raw_args[0]
        mp_span = f.span
      } else if f.key == "x-moonprove.target" && f.raw_args.length() > 0 {
        mp_target = f.raw_args[0]
        mp_span = f.span
      } else if f.key == "x-moonprove.prelude" && f.raw_args.length() > 0 {
        mp_prelude = f.raw_args[0]
      }
    }
    if mp_status.length() > 0 || mp_target.length() > 0 {
      items.push((rb, mp_status, mp_target, mp_prelude, mp_span))
    }
  }
  if items.is_empty() {
    return (reports, errs)
  }
  let moon_exe = find_moon_exe()
  if moon_exe == "" {
    let first = items[0]
    errs.push(
      make_cli_error(
        first.4.file,
        first.4.line,
        first.4.col,
        "MARS-E057",
        "moon executable not found on PATH for x-moonprove verification",
        first.0.qualified_id,
        "Install MoonBit (`moon`) on PATH or under $HOME/.moon/bin.",
      ),
    )
    return (reports, errs)
  }
  let receipt_cache : Map[String, Result[LiveProofReceiptOutput, String]] = Map([])
  let policy_cache : Map[String, Result[DerivedPolicyOutput, String]] = Map([])
  for item in items {
    let rb = item.0
    let decl_status = item.1
    let target = item.2
    let mp_prelude = item.3
    let sp = item.4
    if decl_status == "" || target == "" {
      errs.push(
        make_cli_error(
          sp.file,
          sp.line,
          sp.col,
          "MARS-E057",
          "incomplete x-moonprove metadata: require both x-moonprove.status and x-moonprove.target",
          rb.qualified_id,
          "Provide both x-moonprove.status and x-moonprove.target.",
        ),
      )
      continue
    }
    let (rel_path, sym_opt) = match target.split_once("::") {
      Some((p, s)) => (p.to_owned(), s.to_owned())
      None => (target, "")
    }
    let mdir = mod_dirs.get(rb.prefix).unwrap_or(path_dirname(mars_file))
    let abs_target = resolve_rel_path(mdir, rel_path)
    let is_f = @fs.is_file(abs_target) catch { _ => false }
    let is_d = @fs.is_dir(abs_target) catch { _ => false }
    if !is_f && !is_d {
      errs.push(
        make_cli_error(
          sp.file,
          sp.line,
          sp.col,
          "MARS-E057",
          "x-moonprove.target '" + target + "' does not exist at '" + abs_target + "'",
          rb.qualified_id,
          "Point x-moonprove.target to an existing MoonBit package or file::symbol.",
        ),
      )
      continue
    }
    if sym_opt.length() > 0 && is_f {
      let src_txt = @fs.read_file_to_string(abs_target) catch { _ => "" }
      if !@checker.source_contains_symbol(src_txt, sym_opt) {
        errs.push(
          make_cli_error(
            sp.file,
            sp.line,
            sp.col,
            "MARS-E057",
            "x-moonprove.target symbol '" +
            sym_opt +
            "' not found in '" +
            rel_path +
            "'",
            rb.qualified_id,
            "Verify the symbol name in x-moonprove.target matches the MoonBit source file.",
          ),
        )
        continue
      }
    }
    let pkg_dir = host_realpath(if is_f { path_dirname(abs_target) } else { abs_target })
    let mod_root = match find_enclosing_moon_mod(pkg_dir) {
      Some(r) => r
      None => {
        errs.push(
          make_cli_error(
            sp.file,
            sp.line,
            sp.col,
            "MARS-E057",
            "x-moonprove.target '" + target + "' has no enclosing moon.mod",
            rb.qualified_id,
            "Place the MoonBit proof target inside a MoonBit module with moon.mod.",
          ),
        )
        continue
      }
    }
    let rel_pkg = if pkg_dir == mod_root {
      ""
    } else if pkg_dir.has_prefix(mod_root + "/") {
      pkg_dir[mod_root.length() + 1:].to_owned()
    } else {
      relative_path_simple(pkg_dir, mod_root)
    }
    let cache_key = pkg_dir + "::" + mp_prelude
    let prod_res = match receipt_cache.get(cache_key) {
      Some(cached) => cached
      None => {
        let fresh_res = produce_live_proof_receipt(pkg_dir, mp_prelude, None, [])
        receipt_cache[cache_key] = fresh_res
        fresh_res
      }
    }
    let derived_res = match policy_cache.get(cache_key) {
      Some(cached) => cached
      None => {
        let fresh_pol = derive_independent_proof_policy(pkg_dir, mp_prelude)
        policy_cache[cache_key] = fresh_pol
        fresh_pol
      }
    }
    let (live_status, goals, detail) = match (prod_res, derived_res) {
      (Err(e), _) => ("tool-error", 0, e)
      (_, Err(e)) => ("tool-error", 0, e)
      (Ok(live_out), Ok(derived)) => {
        let req_syms : Array[String] = if sym_opt.length() > 0 {
          [sym_opt]
        } else {
          derived.policy.required_symbols
        }
        let exp_gids : Array[String] = if sym_opt.length() > 0 {
          [sym_opt + "'vc"]
        } else {
          derived.policy.expected_goal_ids
        }
        let pol : @receipts.ProofGatePolicy = {
          ..derived.policy,
          required_symbols: req_syms,
          expected_goal_ids: exp_gids,
        }
        let vres = @receipts.validate_proof_receipt(live_out.receipt, pol)
        if vres.ok && live_out.prove_exit_code == 0 {
          ("proved", vres.proved_goal_count, "")
        } else {
          let mut derived_st = "failed"
          for g in live_out.receipt.goals {
            if sym_opt == "" || g.symbol == sym_opt {
              match g.verdict {
                @receipts.Timeout => derived_st = "timeout"
                @receipts.Disproved => derived_st = "counterexample"
                @receipts.ToolError =>
                  if derived_st == "failed" {
                    derived_st = "tool-error"
                  }
                @receipts.Unknown =>
                  if derived_st == "failed" {
                    derived_st = "unknown"
                  }
                _ => ()
              }
            }
          }
          let det = if vres.rejections.length() > 0 {
            pr_rejection_code_str(vres.rejections[0].code) +
            ": " +
            vres.rejections[0].message
          } else {
            trim_str(live_out.raw_log)
          }
          (derived_st, vres.proved_goal_count, det)
        }
      }
    }
    reports.push({
      row_id: rb.qualified_id,
      target,
      pkg_rel: if rel_pkg == "" { "." } else { rel_pkg },
      declared_status: decl_status,
      live_status,
      goals_proved: goals,
    })
    if decl_status != live_status {
      errs.push(
        make_cli_error(
          sp.file,
          sp.line,
          sp.col,
          "MARS-E057",
          "x-moonprove.status mismatch for '" +
          target +
          "': declared '" +
          decl_status +
          "' != live moon prove '" +
          live_status +
          "' (goals=" +
          goals.to_string() +
          ")" +
          (if detail.length() > 0 { " — " + detail } else { "" }),
          rb.qualified_id,
          "Fix the failing moon prove goals or update x-moonprove.status to match live moon prove.",
        ),
      )
    }
  }
  (reports, errs)
}
