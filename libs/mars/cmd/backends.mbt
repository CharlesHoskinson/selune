///| Live Quint IR compilation/exercise/ITF backend and Lean 4.36.0 + Veil +
/// MarsAudit.lean verification backend for native MARS 1.0 CLI.

///|
fn run_capture(
  argv : Array[String],
  cwd : String,
  extra_env : Array[(String, String)],
) -> (Int32, Bytes, String) {
  if !host_is_native() {
    return (
      127,
      Bytes::makei(0, fn(_) { b'\x00' }),
      "native subprocess backend unavailable",
    )
  }
  let tmp = match host_mkdtemp("mars-cmd-") {
    Some(d) => d
    None =>
      return (
        127,
        Bytes::makei(0, fn(_) { b'\x00' }),
        "failed to create temp directory",
      )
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
      if !((c >= 65 && c <= 90) ||
        (c >= 97 && c <= 122) ||
        (c >= 48 && c <= 57) ||
        c == 95) {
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
      if !((c >= 65 && c <= 90) ||
        (c >= 97 && c <= 122) ||
        (c >= 48 && c <= 57) ||
        c == 95 ||
        c == 39) {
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
fn parse_quint_bounds(blk : @syntax.Block) -> Array[(String, Int32)] {
  let out : Array[(String, Int32)] = []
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
fn quint_stdout_fd(
  argv : Array[String],
  base_dir : String,
) -> Result[Bytes, String] {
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
            (
              qual == "val" ||
              qual == "pureval" ||
              qual == "def" ||
              qual == "puredef"
            )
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
          let op = json_str_field(em, "opcode")
          if ek == "app" && (op == "and" || op == "actionAll") {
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
      None =>
        return Err("compiled " + cname + " is not the declared conjunction")
    }
    let obs_set : Map[String, Bool] = Map([])
    for o in observed {
      obs_set[o] = true
    }
    if observed.length() != comps.length() ||
      obs_set.length() != target_ids.length() {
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
  override_main~ : String = "",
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
  let main_mod = if override_main != "" {
    override_main
  } else {
    block_one_scalar(blk, "main")
  }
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
/// Parse a Quint `mutant` field's canonical tokens into
/// `(label, file_path, sha256, explicit_main_or_empty, expected_violated_invs)`.
/// Supports optional `main <module_name>` either before `file` or before `expect`.
fn parse_mutant_decl(
  mtoks : Array[String],
) -> Result[(String, String, String, String, Array[String]), String] {
  if mtoks.length() < 5 {
    return Err("invalid mutant declaration")
  }
  let mlabel = mtoks[0]
  let mut idx = 1
  let mut explicit_main = ""
  if idx + 1 < mtoks.length() && mtoks[idx] == "main" {
    explicit_main = mtoks[idx + 1]
    idx = idx + 2
  }
  let mpath = if idx + 1 < mtoks.length() && mtoks[idx] == "file" {
    let p = mtoks[idx + 1]
    idx = idx + 2
    p
  } else if idx < mtoks.length() {
    let p = mtoks[idx]
    idx = idx + 1
    p
  } else {
    return Err("invalid mutant declaration " + mlabel)
  }
  let msha = if idx + 1 < mtoks.length() && mtoks[idx] == "sha256" {
    let s = mtoks[idx + 1]
    idx = idx + 2
    s
  } else if idx < mtoks.length() {
    let s = mtoks[idx]
    idx = idx + 1
    s
  } else {
    return Err("invalid mutant declaration " + mlabel)
  }
  if idx + 1 < mtoks.length() && mtoks[idx] == "main" {
    if explicit_main != "" {
      return Err("invalid mutant declaration " + mlabel + ": duplicate main")
    }
    explicit_main = mtoks[idx + 1]
    idx = idx + 2
  }
  if idx < mtoks.length() && mtoks[idx] == "expect" {
    idx = idx + 1
  }
  if idx >= mtoks.length() || mtoks[idx] != "violates" {
    return Err("invalid mutant declaration " + mlabel)
  }
  idx = idx + 1
  let invs : Array[String] = []
  while idx < mtoks.length() {
    if mtoks[idx] != "," && mtoks[idx] != "" {
      invs.push(mtoks[idx])
    }
    idx = idx + 1
  }
  if invs.is_empty() {
    return Err("invalid mutant declaration " + mlabel + ": empty violates list")
  }
  Ok((mlabel, mpath, msha, explicit_main, invs))
}

///|
/// Strip Quint `//` and `/* ... */` comments and extract all `module <Name> {` declarations.
fn detect_quint_module_name(
  qnt_source : String,
  fallback_main : String,
) -> String {
  let n = qnt_source.length()
  let sb = StringBuilder(capacity=n)
  let mut i = 0
  while i < n {
    let c = qnt_source.code_unit_at(i).to_int()
    if c == 47 && i + 1 < n && qnt_source.code_unit_at(i + 1).to_int() == 47 {
      while i < n && qnt_source.code_unit_at(i).to_int() != 10 {
        i = i + 1
      }
      continue
    }
    if c == 47 && i + 1 < n && qnt_source.code_unit_at(i + 1).to_int() == 42 {
      i = i + 2
      while i < n {
        if qnt_source.code_unit_at(i).to_int() == 42 &&
          i + 1 < n &&
          qnt_source.code_unit_at(i + 1).to_int() == 47 {
          i = i + 2
          break
        }
        if qnt_source.code_unit_at(i).to_int() == 10 {
          sb.write_char('\n')
        }
        i = i + 1
      }
      continue
    }
    sb.write_char(c.unsafe_to_char())
    i = i + 1
  }
  let stripped = sb.to_string()
  let found : Array[String] = []
  for raw_line in split_lines_lf(stripped) {
    let line = trim_str(raw_line)
    if line.has_prefix("module ") {
      let rest = trim_str(line[7:].to_owned())
      let mut end = 0
      while end < rest.length() {
        let cc = rest.code_unit_at(end).to_int()
        let is_id = (cc >= 65 && cc <= 90) ||
          (cc >= 97 && cc <= 122) ||
          (cc >= 48 && cc <= 57) ||
          cc == 95
        if is_id {
          end = end + 1
        } else {
          break
        }
      }
      if end > 0 {
        let mod_name = rest[0:end].to_owned()
        let tail = trim_str(rest[end:].to_owned())
        if tail.has_prefix("{") || tail == "" {
          found.push(mod_name)
        }
      }
    }
  }
  if found.is_empty() {
    return fallback_main
  }
  for m in found {
    if m == fallback_main {
      return fallback_main
    }
  }
  if found.length() == 1 {
    found[0]
  } else {
    found[found.length() - 1]
  }
}

///|
fn resolve_mutant_main_module(
  abs_file : String,
  explicit_main : String,
  fallback_main : String,
) -> String {
  if explicit_main != "" {
    return explicit_main
  }
  let src = @fs.read_file_to_string(abs_file) catch {
    _ => return fallback_main
  }
  detect_quint_module_name(src, fallback_main)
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
    let (mlabel, mpath, _, _, _) = match parse_mutant_decl(mtoks) {
      Ok(v) => v
      Err(e) => {
        errs.push(e)
        continue
      }
    }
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
      None =>
        return Err("closed-prop: " + inv + " has a closed result or conjunct")
      Some(decl) =>
        match decl.get("expr") {
          Some(rexpr) => {
            let sym = eval_tree(rexpr, Map([]), Map([]))
            if !qsym_meaningful(sym) {
              return Err(
                "closed-prop: " + inv + " has a closed result or conjunct",
              )
            }
          }
          None =>
            return Err(
              "closed-prop: " + inv + " has a closed result or conjunct",
            )
        }
    }
  }
  Ok(())
}

///|
fn find_bound_val_local(
  bounds : Array[(String, Int32)],
  key : String,
) -> Int32? {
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
  bounds : Array[(String, Int32)],
) -> String {
  let rel_no_ext = relative_path_simple(
    strip_qnt_suffix(abs_qnt_path),
    host_realpath(scratch_dir),
  )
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

///|
/// Extract invariant names reported as violated after `[violation]` in Quint output
/// (e.g. `  ❌ invSingleDigestPerNonce`).
fn quint_extract_violated_invariants(log : String) -> Array[String] {
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  for raw_line in split_lines_lf(log) {
    let line = trim_str(raw_line)
    if line.has_prefix("❌") {
      let rest = trim_str(line[1:].to_owned())
      let mut end = 0
      while end < rest.length() {
        let cc = rest.code_unit_at(end).to_int()
        let is_id = (cc >= 65 && cc <= 90) ||
          (cc >= 97 && cc <= 122) ||
          (cc >= 48 && cc <= 57) ||
          cc == 95
        if is_id {
          end = end + 1
        } else {
          break
        }
      }
      if end > 0 {
        let name = rest[0:end].to_owned()
        if !seen.contains(name) {
          seen[name] = true
          out.push(name)
        }
      }
    }
  }
  out
}

///|
fn quint_log_is_tool_error(rc : Int32, log : String) -> Bool {
  rc == 127 ||
  log.contains("error: [QNT") ||
  log.contains("error: Argument error") ||
  log.contains("does not exist") ||
  log.contains("Main module ")
}

///|
/// Classify a Quint run's `(rc, log)` output for invariant or witness checking (`C1`).
/// - Any `error: [QNT...` / argument / missing-module error is strictly `Err("tool-error: ...")`
///   and NEVER counted as a violation/kill.
/// - `rc == 0` with `[ok] No violation found` returns `Ok("holds")`.
/// - `rc == 1` with `[violation] Found an issue` checks `expected_inv` when violated invariant
///   names are listed, returning `Ok("violated")` iff `expected_inv` was actually violated.
fn classify_quint_output(
  rc : Int32,
  log : String,
  expected_inv : String,
  witness : String,
) -> Result[String, String] {
  let clipped = if log.length() > 900 {
    log[log.length() - 900:].to_owned()
  } else {
    log
  }
  if quint_log_is_tool_error(rc, log) {
    return Err("tool-error: " + trim_str(clipped))
  }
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
    return Err(
      "tool-error: witness '" + witness + "' not observed: " + trim_str(clipped),
    )
  }
  if rc == 0 {
    for line in lines {
      if line.has_prefix("[ok] No violation found") {
        return Ok("holds")
      }
    }
    return Err("tool-error: unexpected rc=0 output: " + trim_str(clipped))
  }
  if rc == 1 {
    let mut saw_violation = false
    for line in lines {
      if line.has_prefix("[violation]") {
        saw_violation = true
        break
      }
    }
    if !saw_violation {
      return Err(
        "tool-error: non-zero exit without [violation]: " + trim_str(clipped),
      )
    }
    if expected_inv != "" {
      let viols = quint_extract_violated_invariants(log)
      if !viols.is_empty() {
        let mut matched_inv = false
        for v in viols {
          if v == expected_inv {
            matched_inv = true
            break
          }
        }
        if !matched_inv {
          return Ok("holds")
        }
      }
    }
    return Ok("violated")
  }
  Err("tool-error: Quint exited " + rc.to_string() + ": " + trim_str(clipped))
}

///|
/// Evaluate a single Quint mutant run against its declared violated invariant list (`C1`):
/// - `error: [QNT...` -> `Err("tool-error: ...")` (never a kill)
/// - clean run (`rc == 0` / `[ok]`) -> `Err("survived: ...")`
/// - real violation (`rc == 1` + `[violation]` + every declared invariant present) -> `Ok("killed")`
///   (default "at least" semantics; rejects extra violations when `strict_exact = true`).
pub fn evaluate_mutant_exercise_output(
  rc : Int32,
  log : String,
  declared_invs : Array[String],
  strict_exact : Bool,
) -> Result[String, String] {
  if quint_log_is_tool_error(rc, log) {
    return Err("tool-error: " + trim_str(log))
  }
  if rc == 0 {
    for line in split_lines_lf(log) {
      if line.has_prefix("[ok] No violation found") {
        return Err("survived: no invariant violation found")
      }
    }
    return Err("tool-error: unexpected rc=0 output")
  }
  if rc != 1 {
    return Err("tool-error: Quint exited " + rc.to_string())
  }
  let mut saw_violation = false
  for line in split_lines_lf(log) {
    if line.has_prefix("[violation]") {
      saw_violation = true
      break
    }
  }
  if !saw_violation {
    return Err("tool-error: exit 1 without [violation] banner")
  }
  let viols = quint_extract_violated_invariants(log)
  for exp in declared_invs {
    let mut found = false
    for v in viols {
      if v == exp {
        found = true
        break
      }
    }
    if !found && viols.is_empty() && log.contains(exp) {
      found = true
    }
    if !found {
      return Err("survived: declared invariant '" + exp + "' not violated")
    }
  }
  if strict_exact {
    for v in viols {
      let mut is_decl = false
      for exp in declared_invs {
        if exp == v {
          is_decl = true
          break
        }
      }
      if !is_decl {
        return Err("mutant matrix mismatch: unexpected violation '" + v + "'")
      }
    }
  }
  Ok("killed")
}

///|
fn quint_observe_once(
  args : Array[String],
  witness : String,
  expected_inv : String,
) -> Result[String, (Int32, String, Bool)] {
  let cmd : Array[String] = ["quint"]
  for a in args {
    cmd.push(a)
  }
  let (rc, out_b, err_s) = run_capture(cmd, "", [])
  if rc == 127 {
    return Err((127, "tool-error: could not execute 'quint'", true))
  }
  let log = bytes_to_string_lossy(out_b) + "\n" + err_s
  let is_qnt_err = quint_log_is_tool_error(rc, log)
  match classify_quint_output(rc, log, expected_inv, witness) {
    Ok(outcome) => Ok(outcome)
    Err(msg) => Err((rc, msg, is_qnt_err))
  }
}

///|
fn quint_observe(
  args : Array[String],
  witness : String,
  expected_inv~ : String = "",
) -> Result[String, String] {
  match quint_observe_once(args, witness, expected_inv) {
    Ok(outcome) => Ok(outcome)
    Err((rc, msg, is_qnt_err)) => {
      if rc == 127 {
        return Err(
          "tool-error: Quint search incomplete: could not execute 'quint'",
        )
      }
      if is_qnt_err {
        return Err(msg)
      }
      // Clean fallback from `--backend rust` to `--backend typescript` ONLY if the Rust backend
      // fails/is unsupported on this Quint build (genuine violations already returned Ok("violated"),
      // and QNT parse/typecheck/module errors never fall back).
      if rc != 0 {
        match quint_args_fallback_to_typescript(args) {
          Some(ts_args) =>
            match quint_observe_once(ts_args, witness, expected_inv) {
              Ok(outcome) => return Ok(outcome)
              Err(_) => ()
            }
          None => ()
        }
      }
      Err("Quint search incomplete: " + msg)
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
  bounds : Array[(String, Int32)],
) -> Result[(Array[String], Map[String, String]), String] {
  let simulation = mode == "simulation"
  let args : Array[String] = [
    if simulation {
      "run"
    } else {
      "verify"
    },
    abs_qnt,
    "--main",
    main_mod,
    "--backend",
    if simulation {
      "rust"
    } else {
      "veil"
    },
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
  if mode != "bounded" &&
    !(constraints.length() > 0 && simulation) &&
    !has_params {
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
    lines.push(
      "  action " + tag + "Init = all { init, " + tag + "Prefix' = true }",
    )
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
        _ =>
          return Err("cannot read Quint file for x-witness.main verification")
      }
      if !qsrc.contains("module " + wm) ||
        !qsrc.contains("import " + main_mod + "(") {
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
    scratch,
    abs_qnt,
    witness_main,
    [],
    witness,
    constraints,
    mode,
    bounds,
  )
  let outcome : Result[Unit, String] = match drv {
    Err(e) => Err(e)
    Ok((args, lookup)) => {
      let obs = lookup
        .get("#observation")
        .unwrap_or(lookup.get(witness).unwrap_or(witness))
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
    Number(n, repr~) => {
      let digits = repr.unwrap_or(n.to_string())
      let magnitude = digits.strip_prefix("-").unwrap_or(digits[:])
      if magnitude.is_empty() ||
        !magnitude.iter().all(fn(c) { c >= '0' && c <= '9' }) {
        return Err("ITF numbers must be integers")
      }
      Ok(digits)
    }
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
          Some(String(s)) => {
            let digits = s.strip_prefix("-").unwrap_or(s[:])
            if digits.is_empty() ||
              !digits.iter().all(fn(c) { c >= '0' && c <= '9' }) {
              return Err("invalid ITF integer")
            }
            return Ok(s)
          }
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
          Some(Object(vm)) if vm.length() == 1 &&
            vm.get("#tup") == Some(Json::array([])) => return Ok(tag)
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
struct TraceMiss {
  index : Int32
  reason : String
  sha256 : String
}

///|
/// Match the terminal message of an exhausted Veil observation. Other nonzero exits
/// (including partial exploration and tool failures) do not disprove a prefix.
fn exhausted_trace_observation(
  rc : Int32,
  msg : String,
  tool_error : Bool,
  witness : String,
) -> Bool {
  if rc != 1 || tool_error {
    return false
  }
  let lines = split_lines_lf(msg)
  let marker = "[not observed] No reachable state satisfies " + witness + " ("
  lines.any(fn(line) { line.has_prefix(marker) }) &&
  lines.any(fn(line) { line.trim() == "error: Observation not reached" })
}

///|
/// Only Veil's explicit exhausted search certifies an unreachable prefix.
/// An absent witness from a timeout or broken backend is an incident.
fn trace_prefix_observed(
  args : Array[String],
  witness : String,
) -> Result[Bool, String] {
  let query = args.copy()
  query.push("--observation")
  query.push(witness)
  match quint_observe_once(query, witness, "") {
    Ok(_) => Ok(true)
    Err((rc, msg, tool_error)) =>
      if exhausted_trace_observation(rc, msg, tool_error, witness) {
        Ok(false)
      } else {
        Err(msg)
      }
  }
}

///|
fn replay_itf_live(
  base_dir : String,
  qblk : @syntax.Block,
  trace_path : String,
  invariant_opt : String?,
  pairs~ : Map[String, Json]? = None,
  misses~ : Array[TraceMiss]? = None,
) -> Result[(Int32, String), String] {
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
  let text = @utf8.decode(raw) catch {
    _ => return Err("invalid ITF UTF-8: " + trace_path)
  }
  let doc = @json.parse(
    text,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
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
  let flat_raw = match
    quint_stdout_fd(
      [
        "compile", "--target", "json", "--flatten=true", "--main", main_mod, abs_qnt,
      ],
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
  let tag = "mars" + trace_sha[0:10].to_owned()
  let model_step = match pairs {
    None => "step"
    Some(inventory) =>
      match paired_quint_step(inventory, states, main_mod, tag + "Index") {
        Ok(step) => step
        Err(e) => return Err(e)
      }
  }
  let scratch = match host_mkdtemp("mars-itf-") {
    Some(d) => d
    None => return Err("failed to create temp dir")
  }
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
    ", " +
    model_step +
    ", " +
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
              return Err(
                "ITF state " +
                si.to_string() +
                " differs from declared variables",
              )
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
  if misses is Some(_) {
    for i in 0..<states.length() {
      lines.push(
        "  val " +
        tag +
        "At" +
        i.to_string() +
        " = " +
        tag +
        "Index == " +
        i.to_string(),
      )
    }
  }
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
  defer host_rm_rf(scratch)
  let final_name = tag + "Final"
  if misses is Some(out) {
    match trace_prefix_observed(vargs, final_name) {
      Ok(true) => return Ok((states.length(), trace_sha))
      Err(e) => return Err(e)
      Ok(false) => ()
    }
    // Index advances exactly once per step. Reaching i implies reaching every earlier prefix.
    let mut lo = 0
    let mut hi = states.length() - 1
    while lo < hi {
      let mid = lo + (hi - lo) / 2
      match trace_prefix_observed(vargs, tag + "At" + mid.to_string()) {
        Ok(true) => lo = mid + 1
        Ok(false) => hi = mid
        Err(e) => return Err(e)
      }
    }
    let action = match states[lo] {
      Object(m) => json_str_field(m, "mbt::actionTaken")
      _ => ""
    }
    let relation = if pairs is Some(_) {
      "named model action failed"
    } else {
      "model step failed"
    }
    let reason = "first incompatible event " +
      lo.to_string() +
      " (" +
      action +
      "): " +
      relation
    out.push({ index: lo, reason, sha256: trace_sha, })
    return Err(reason)
  }
  vargs.push("--observation")
  vargs.push(final_name)
  match quint_observe(vargs, final_name) {
    Ok(_) => Ok((states.length(), trace_sha))
    Err(e) => Err(e)
  }
}

///|
/// A complete ITF state identifies one valuation. Both transition relations
/// must admit the sequence. Diagnose the earliest failure on the same trace bytes.
fn replay_paired_trace(
  base : String,
  model : @syntax.Block,
  path : String,
  pairs : Map[String, Json],
) -> Result[(Int32, String), String] {
  let misses : Array[TraceMiss] = []
  let generic = replay_itf_live(base, model, path, None, misses=Some(misses))
  if generic is Err(e) && misses.is_empty() {
    return Err(e)
  }
  let count = misses.length()
  let named = replay_itf_live(
    base,
    model,
    path,
    None,
    pairs=Some(pairs),
    misses=Some(misses),
  )
  if named is Err(e) && misses.length() == count {
    return Err(e)
  }
  let first_hash = match generic {
    Ok(v) => v.1
    Err(_) => misses[0].sha256
  }
  let second_hash = match named {
    Ok(v) => v.1
    Err(_) => misses[count].sha256
  }
  if first_hash != second_hash {
    return Err("trace changed between model replays")
  }
  if !misses.is_empty() {
    misses.sort_by((a, b) => a.index.compare(b.index))
    return Err(misses[0].reason)
  }
  named
}

///|
/// Execute `--exercise` across all Quint blocks (and ITF refutes/conforms evidence)
/// returning a JSON fragment (`"exercise":{...}` and optional `,"replays":{...}`).
fn run_quint_exercise(
  mod_dirs : Map[String, String],
  res : @checker.CheckResult,
  adapter_opts : Array[String],
  trace_dirs~ : Map[String, String] = Map([]),
  strict_mutants~ : Bool = false,
) -> Result[String, String] {
  let adapters : Map[String, String] = Map([])
  for opt in adapter_opts {
    match opt.split_once("=") {
      Some((label_v, path_v)) => {
        let label = label_v.to_owned()
        let path = path_v.to_owned()
        let is_f = @fs.is_file(path) catch { _ => false }
        if label.length() == 0 || adapters.contains(label) || !is_f {
          return Err(
            "Adapter requires a unique NAME=PATH to a local executable.",
          )
        }
        adapters[label] = host_realpath(path)
      }
      None =>
        return Err("Adapter requires a unique NAME=PATH to a local executable.")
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

  for row, _ in trace_dirs {
    if !res.resolved_blocks.any(fn(rb) {
        rb.qualified_id == row &&
        rb.block.kind == "evidence" &&
        !block_field_toks(rb.block, "conforms").is_empty()
      }) {
      return Err("--trace-dir names an unknown conformance row: " + row)
    }
  }
  // Handle ITF evidence replays (`refutes` and `conforms`)
  let refuted_map : Map[String, Map[String, Bool]] = Map([])
  let dialects = Map([("", res.doc.lang_version)])
  for m in res.imported_modules {
    dialects[m.prefix] = m.doc.lang_version
  }
  let differential_reports : Map[String, Json] = Map([])
  let replay_entries : Array[(String, Array[(Int32, String)])] = []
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
    let measurements : Array[(Int32, String)] = []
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
      match
        replay_itf_live(
          qbase,
          qrb.block,
          resolve_rel_path(base_dir, itf_rel),
          Some(inv),
        ) {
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
      let strict_transfer = dialects.get(rb.prefix) == Some("1.1")
      let cf = conf_rows[0]
      if cf.length() < 5 {
        return Err("Malformed conforms field")
      }
      let qid = rb.prefix + cf[0]
      let qrb = match qmap.get(qid) {
        Some(q) => q
        None => return Err("Unknown quint model in conforms: " + qid)
      }
      let trace_dir = trace_dirs
        .get(rb.qualified_id)
        .unwrap_or(resolve_rel_path(base_dir, cf[2]))
      let runner_name = cf[4]
      let adapter_exe = match adapters.get(runner_name) {
        Some(exe) => exe
        None =>
          return Err(
            "Conformance needs ITF files and an authorized --adapter NAME=PATH.",
          )
      }
      let entries = @fs.read_dir(trace_dir) catch {
        _ =>
          return Err(
            "Conformance needs ITF files and an authorized --adapter NAME=PATH.",
          )
      }
      let traces : Array[String] = []
      for ent in entries {
        if ent.has_suffix(".json") {
          traces.push(ent)
        }
      }
      traces.sort()
      if traces.is_empty() {
        return Err(
          "Conformance needs ITF files and an authorized --adapter NAME=PATH.",
        )
      }
      let qbase = mod_dirs.get(qrb.prefix).unwrap_or(".")
      let mut killed = false
      let reports : Array[Json] = []
      let mut inventory : Map[String, Json] = Map([])
      if strict_transfer {
        let (inv, path) = match differential_artifact(base_dir, b) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if check_pair_inventory(inv, path_dirname(path)) is Err(e) {
          return Err(e)
        }
        inventory = inv
      }
      let adapter_hash = if strict_transfer {
        match sha256_file_hex(adapter_exe) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
      } else {
        ""
      }
      for tname in traces {
        let tpath = resolve_rel_path(trace_dir, tname)
        let verified = if strict_transfer {
          replay_paired_trace(qbase, qrb.block, tpath, inventory)
        } else {
          replay_itf_live(qbase, qrb.block, tpath, None)
        }
        let m = match verified {
          Ok(v) => v
          Err(e) => return Err(tname + ": " + e)
        }
        if strict_transfer {
          let raw = @fs.read_file_to_bytes(tpath) catch {
            _ => return Err("missing trace " + tname)
          }
          if sha256_bytes_hex(raw) != m.1 {
            return Err("trace changed after model replay")
          }
          let trace = @json.parse(
            bytes_to_string_lossy(raw),
            reject_duplicate_keys=true,
          ) catch {
            _ => return Err("invalid ITF")
          }
          guard trace is Object(states) else { return Err("invalid ITF") }
          let tmp = match host_mkdtemp("mars-pair-") {
            Some(t) => t
            None => return Err("cannot stage trace")
          }
          let checked = compare_trace(states, inventory, adapter_exe, tmp)
          host_rm_rf(tmp)
          let (n, detected, report) = match checked {
            Ok(v) => v
            Err(e) => return Err(tname + ": " + e)
          }
          if n != m.0 {
            return Err("trace observation count mismatch")
          }
          killed = killed || detected
          reports.push(
            Json::object({
              "file": Json::string(tname),
              "sha256": Json::string(m.1),
              "comparison": report,
            }),
          )
        } else {
          let (rc, _, _) = run_capture([adapter_exe, tpath], base_dir, [])
          if rc != 0 {
            return Err("Conformance adapter rejected " + tname)
          }
        }
        measurements.push(m)
      }
      if strict_transfer {
        if !killed {
          return Err("no trace detected the planted control")
        }
        let digest = match sha256_file_hex(adapter_exe) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if digest != adapter_hash {
          return Err("adapter changed during conformance")
        }
        differential_reports[rb.qualified_id] = Json::object({
          "inventory": Json::object(inventory),
          "adapter_sha256": Json::string(digest),
          "model": Json::string(qid),
          "scope": "empirical",
          "model_sha256": Json::string(
            block_artifact_pin(qrb.block, "file").unwrap().1,
          ),
          "ir_sha256": Json::string(
            block_artifact_pin(qrb.block, "ir").unwrap_or(("", "")).1,
          ),
          "traces": Json::array(reports),
        })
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
    let (ir_hash, main_mod, checks) = match
      verify_quint_live(base_dir, blk, None) {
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
    let orig_expected : Map[String, Bool] = refuted_map
      .get(qrb.qualified_id)
      .unwrap_or(Map([]))
    // models: (label_opt, rel_path, eff_main_mod, expected_violated_set)
    let models : Array[(String?, String, String, Map[String, Bool])] = [
      (None, orig_file, main_mod, orig_expected),
    ]
    let seen_labels : Map[String, Bool] = Map([])
    for mtoks in block_field_toks(blk, "mutant") {
      let (mlabel, mpath, msha, explicit_main, inv_list) = match
        parse_mutant_decl(mtoks) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if seen_labels.contains(mlabel) {
        return Err("invalid mutant declaration " + mlabel)
      }
      seen_labels[mlabel] = true
      let exp_set : Map[String, Bool] = Map([])
      for inv_name in inv_list {
        if exp_set.contains(inv_name) {
          return Err("invalid mutant declaration " + mlabel)
        }
        let mut in_checks = false
        for c in checks {
          if c == inv_name {
            in_checks = true
          }
        }
        if !in_checks {
          return Err("invalid mutant declaration " + mlabel)
        }
        exp_set[inv_name] = true
      }
      let abs_mfile = host_realpath(resolve_rel_path(base_dir, mpath))
      let mut_main = resolve_mutant_main_module(
        abs_mfile, explicit_main, main_mod,
      )
      match
        verify_quint_live(
          base_dir,
          blk,
          Some((mpath, msha)),
          override_main=mut_main,
        ) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      models.push((Some(mlabel), mpath, mut_main, exp_set))
    }

    let matrix : Array[(String?, String, String)] = []
    let scratch = match host_mkdtemp("mars-exploration-") {
      Some(d) => d
      None => return Err("failed to create temp dir")
    }
    for mdl in models {
      let (label_opt, rel_path, eff_main, expected_set) = mdl
      let abs_path = host_realpath(resolve_rel_path(base_dir, rel_path))
      let obs_w = match label_opt {
        None => witness
        Some(_) => ""
      }
      let (drv_args, lookup) = match
        build_quint_driver(
          scratch, abs_path, eff_main, checks, obs_w, constraints, mode, bounds,
        ) {
        Ok(pair) => pair
        Err(e) => {
          host_rm_rf(scratch)
          return Err(e)
        }
      }
      for cname in checks {
        let lookup_name = lookup.get(cname).unwrap_or(cname)
        let iargs = drv_args.copy()
        iargs.push("--invariants")
        iargs.push(lookup_name)
        let outcome = match quint_observe(iargs, "", expected_inv=lookup_name) {
          Ok(o) => o
          Err(e) => {
            host_rm_rf(scratch)
            return Err(e)
          }
        }
        let is_viol = outcome == "violated"
        let exp_viol = expected_set.contains(cname)
        match label_opt {
          None =>
            if is_viol != exp_viol {
              host_rm_rf(scratch)
              return Err(
                "original: " +
                cname +
                " " +
                outcome +
                "; mutant matrix mismatch",
              )
            }
          Some(mlabel) =>
            if exp_viol && !is_viol {
              host_rm_rf(scratch)
              return Err(
                mlabel + ": " + cname + " survived (expected violated)",
              )
            } else if !exp_viol && is_viol && strict_mutants {
              host_rm_rf(scratch)
              return Err(
                mlabel +
                ": " +
                cname +
                " " +
                outcome +
                "; mutant matrix mismatch",
              )
            }
        }
        matrix.push((label_opt, cname, outcome))
      }
      if obs_w.length() > 0 {
        let obs_name = lookup
          .get("#observation")
          .unwrap_or(lookup.get(obs_w).unwrap_or(obs_w))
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

  if !differential_reports.is_empty() {
    sb.write_string(",\"differential\":")
    sb.write_string(Json::object(differential_reports).stringify())
  }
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
  // Pass 4: user local share installation fallback (`$HOME/.local/share/mars1/...`)
  let home_p = host_getenv("HOME")
  if home_p.length() > 0 {
    let installed = home_p +
      "/.local/share/mars1/root/libs/mars/lean/MarsAudit.lean"
    if (@fs.is_file(installed) catch { _ => false }) {
      return Some(host_realpath(installed))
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
    return Err(
      clip_tool_failure(
        argv[0],
        rc,
        err_s + "\n" + out_s,
        mars_diagnostics_dir(),
      ),
    )
  }
  Ok(out_s)
}

///|
/// Longest tail of a failing tool's combined output kept inline in an error.
let tool_failure_tail_limit : Int32 = 5000

///|
/// Directory of the `.mars` ledger that the current subcommand works on, set by
/// `exec_mars_inproc`. Empty when the subcommand names no ledger.
let mars_ledger_dir_ref : Ref[String] = { val: "", }

///|
/// Directory for complete failing-tool output: `MARS_DIAGNOSTICS_DIR` when
/// set, else `mars-diagnostics/` next to the ledger, else
/// `$TMPDIR/mars-diagnostics` (`/tmp` when `TMPDIR` is unset).
fn mars_diagnostics_dir() -> String {
  let env_dir = trim_str(host_getenv("MARS_DIAGNOSTICS_DIR"))
  if env_dir.length() > 0 {
    return env_dir
  }
  if mars_ledger_dir_ref.val.length() > 0 {
    return mars_ledger_dir_ref.val + "/mars-diagnostics"
  }
  let tmp = trim_str(host_getenv("TMPDIR"))
  (if tmp.length() > 0 { tmp } else { "/tmp" }) + "/mars-diagnostics"
}

///|
/// Error text for a tool that exited `rc` with combined output `full`
/// (stderr, a newline, then stdout). Output of at most
/// `tool_failure_tail_limit` characters after trimming is returned as before.
/// Longer output keeps only its tail inline, preceded by a marker that gives
/// the number of omitted characters and the path and SHA-256 of a file in
/// `diag_dir` that holds the complete untrimmed output.
fn clip_tool_failure(
  tool : String,
  rc : Int32,
  full : String,
  diag_dir : String,
) -> String {
  let combined = trim_str(full)
  if combined.length() == 0 {
    return tool + " exited " + rc.to_string()
  }
  if combined.length() <= tool_failure_tail_limit {
    return combined
  }
  let omitted = combined.length() - tool_failure_tail_limit
  let tail = combined[omitted:].to_owned()
  let raw = @utf8.encode(full)
  let digest = @crypto.bytes_to_hex_string(@crypto.sha256(raw))
  let file_note = match write_tool_failure_file(tool, diag_dir, digest, raw) {
    Ok(path) =>
      "complete output (" +
      raw.length().to_string() +
      " bytes) in " +
      path +
      " sha256 " +
      digest
    Err(e) => "complete output sha256 " + digest + " could not be written: " + e
  }
  "[mars: " +
  tool +
  " output truncated: " +
  omitted.to_string() +
  " leading characters omitted; " +
  file_note +
  "]\n" +
  tail
}

///|
fn write_tool_failure_file(
  tool : String,
  diag_dir : String,
  digest : String,
  raw : Bytes,
) -> Result[String, String] {
  if !host_mkdir_p(diag_dir) {
    return Err("cannot create directory " + diag_dir)
  }
  let sb = StringBuilder()
  let base = match tool.rev_find("/") {
    Some(i) => tool[i + 1:].to_owned()
    None => tool
  }
  for ch in base {
    let cp = ch.to_int()
    if (cp >= 65 && cp <= 90) ||
      (cp >= 97 && cp <= 122) ||
      (cp >= 48 && cp <= 57) ||
      cp == 45 ||
      cp == 95 ||
      cp == 46 {
      sb.write_char(ch)
    } else {
      sb.write_char('_')
    }
  }
  let name = (if sb.to_string().length() > 0 { sb.to_string() } else { "tool" }) +
    "-" +
    digest[0:16].to_owned() +
    ".log"
  let path = host_realpath(diag_dir) + "/" + name
  @fs.write_bytes_to_file(path, raw) catch {
    _ => return Err("cannot write " + path)
  }
  Ok(path)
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
  let (ir_hash, main_mod, checks) = match
    verify_quint_live(base_dir, qblk, None) {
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
  match
    run_tool_strict(
      [
        "lake", "env", "lean", "-DwarningAsError=true", "--root", work_dir, "-o",
        olean_path, src_path,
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
  let (ir_hash, main_mod, checks) = match
    verify_quint_live(base_dir, qblk, None) {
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

  let gen_out = match
    run_tool_strict(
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
    match
      run_tool_strict(
        [
          "lake", "env", "lean", "-DwarningAsError=true", "--root", work, "-o", opath,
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
fn impl_strip_delims(s : String) -> String {
  let t = trim_str(s)
  if t.length() >= 2 {
    let first = t[0]
    let last = t[t.length() - 1]
    if (first == '`' && last == '`') || (first == '"' && last == '"') {
      return trim_str(t[1:t.length() - 1].to_owned())
    }
  }
  t
}

///|
fn impl_is_ident_char(cp : Int32) -> Bool {
  (cp >= 65 && cp <= 90) ||
  (cp >= 97 && cp <= 122) ||
  (cp >= 48 && cp <= 57) ||
  cp == 95 ||
  cp == 39
}

///|
fn impl_lean_expr_mentions_var(expr : String, v : String) -> Bool {
  let chars = expr.to_array()
  let needle = v.to_array()
  let n = chars.length()
  let m = needle.length()
  if m == 0 || m > n {
    return false
  }
  for i = 0; i + m <= n; i = i + 1 {
    let mut matched = true
    for j = 0; j < m; j = j + 1 {
      if chars[i + j] != needle[j] {
        matched = false
        break
      }
    }
    if matched {
      let before_ok = if i == 0 {
        true
      } else {
        !impl_is_ident_char(chars[i - 1].to_int())
      }
      let after_ok = if i + m >= n {
        true
      } else {
        !impl_is_ident_char(chars[i + m].to_int())
      }
      if before_ok && after_ok {
        return true
      }
    }
  }
  false
}

///|
fn impl_lean_str_lit(s : String) -> String {
  let sb = StringBuilder()
  sb.write_char('"')
  for ch in s.to_array() {
    if ch == '\\' {
      sb.write_string("\\\\")
    } else if ch == '"' {
      sb.write_string("\\\"")
    } else if ch == '\n' {
      sb.write_string("\\n")
    } else if ch == '\r' {
      sb.write_string("\\r")
    } else {
      sb.write_char(ch)
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
fn impl_lean_conjunction(parts : Array[String]) -> String {
  if parts.is_empty() {
    "True"
  } else {
    let wrapped : Array[String] = []
    for p in parts {
      wrapped.push("(" + p + ")")
    }
    join_sep(wrapped, " ∧ ")
  }
}

///|
fn impl_lean_implication_chain(
  premises : Array[String],
  goal : String,
) -> String {
  if premises.is_empty() {
    goal
  } else {
    let items : Array[String] = []
    for p in premises {
      items.push("(" + p + ")")
    }
    items.push("(" + goal + ")")
    join_sep(items, " → ")
  }
}

///|
fn impl_extract_named_colon_pairs(
  block : @syntax.Block,
  key : String,
) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  for f in block.fields {
    if f.key == key {
      let args = f.raw_args
      if args.length() >= 3 && args[1] == ":" {
        out.push((impl_strip_delims(args[0]), impl_strip_delims(args[2])))
      } else if args.length() >= 2 {
        out.push((impl_strip_delims(args[0]), impl_strip_delims(args[1])))
      }
    }
  }
  out
}

///|
fn impl_apply_quantifiers(
  block : @syntax.Block,
  expression : String,
  existential : Bool,
  include_subjects : Bool,
) -> String {
  let mut value = expression
  let fors : Array[@syntax.FieldEntry] = []
  for f in block.fields {
    if f.key == "FOR" {
      fors.push(f)
    }
  }
  for i = fors.length() - 1; i >= 0; i = i - 1 {
    let args = fors[i].raw_args
    if args.length() < 3 {
      continue
    }
    let quant = args[0]
    let var_name = impl_strip_delims(args[1])
    let has_colon = args[2] == ":"
    let ty = if has_colon && args.length() >= 4 {
      impl_strip_delims(args[3])
    } else {
      impl_strip_delims(args[2])
    }
    let tail_start = if has_colon { 4 } else { 3 }
    if existential || quant == "ALL" {
      let qsym = if existential { "∃" } else { "∀" }
      value = "\{qsym} (\{var_name} : \{ty}), \{value}"
    } else if quant == "SOME" {
      if tail_start < args.length() && args[tail_start] == "INEFFECTIVE" {
        value = "∃ (\{var_name} : \{ty}), \{value}"
      } else if tail_start + 1 < args.length() && args[tail_start] == ":=" {
        let witness_expr = impl_strip_delims(args[tail_start + 1])
        value = "∀ (\{var_name} : \{ty}), \{var_name} = (\{witness_expr}) → (\{value})"
      } else if tail_start + 1 < args.length() &&
        (
          args[tail_start + 1] == "EFFECTIVE" ||
          args[tail_start + 1] == "EXPLICIT"
        ) {
        let witness_expr = impl_strip_delims(args[tail_start])
        value = "∀ (\{var_name} : \{ty}), \{var_name} = (\{witness_expr}) → (\{value})"
      } else {
        value = "∃ (\{var_name} : \{ty}), \{value}"
      }
    } else if quant == "EVENTUALLY" || quant == "FREQUENTLY" {
      let filter_term = if tail_start + 1 < args.length() &&
        args[tail_start] == "IN" {
        impl_strip_delims(args[tail_start + 1])
      } else if tail_start < args.length() {
        impl_strip_delims(args[tail_start])
      } else {
        "Filter.atTop"
      }
      let qsym = if quant == "EVENTUALLY" { "∀ᶠ" } else { "∃ᶠ" }
      value = "\{qsym} (\{var_name} : \{ty}) in (\{filter_term}), \{value}"
    }
  }
  if include_subjects {
    let subjs = impl_extract_named_colon_pairs(block, "subject")
    for i = subjs.length() - 1; i >= 0; i = i - 1 {
      let raw_var = subjs[i].0
      let ty = subjs[i].1
      let binder = if impl_lean_expr_mentions_var(value, raw_var) {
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
fn impl_parse_the_clause(f : @syntax.FieldEntry) -> (String, String, Bool) {
  let args = f.raw_args
  let mut shall_idx = -1
  for i = 0; i < args.length(); i = i + 1 {
    if args[i] == "SHALL" {
      shall_idx = i
      break
    }
  }
  if shall_idx < 0 || shall_idx + 1 >= args.length() {
    return ("PROVE", "", false)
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
  let exact_only = !rest.is_empty() && rest[rest.length() - 1] == "ONLY"
  let goal = if !rest.is_empty() { impl_strip_delims(rest[0]) } else { "" }
  (verb, goal, exact_only)
}

///|
fn impl_is_trivial_true(s : String) -> Bool {
  let t = trim_str(s)
  t == "" || t == "True" || t == "(True)"
}

///|
fn impl_is_allowed_standard_axiom(ax : String) -> Bool {
  ax == "propext" || ax == "Classical.choice" || ax == "Quot.sound"
}

///|
fn impl_check_bracketed_axioms(
  text : String,
  context : String,
) -> Result[Unit, String] {
  let chars = text.to_array()
  let mut lb = -1
  let mut rb = -1
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == '[' && lb < 0 {
      lb = i
    } else if chars[i] == ']' && lb >= 0 {
      rb = i
      break
    }
  }
  if lb >= 0 && rb > lb {
    let sb = StringBuilder()
    for i = lb + 1; i < rb; i = i + 1 {
      sb.write_char(chars[i])
    }
    let inner = trim_str(sb.to_string())
    if inner != "" {
      let cur = StringBuilder()
      for ch in inner.to_array() {
        if ch == ',' {
          let ax = trim_str(cur.to_string())
          if ax != "" && !impl_is_allowed_standard_axiom(ax) {
            return Err(
              context +
              ": forbidden axiom '" +
              ax +
              "' (only [propext, Classical.choice, Quot.sound] permitted)",
            )
          }
          cur.reset()
        } else {
          cur.write_char(ch)
        }
      }
      let last_ax = trim_str(cur.to_string())
      if last_ax != "" && !impl_is_allowed_standard_axiom(last_ax) {
        return Err(
          context +
          ": forbidden axiom '" +
          last_ax +
          "' (only [propext, Classical.choice, Quot.sound] permitted)",
        )
      }
    }
  }
  Ok(())
}

///|
fn impl_check_print_axioms_stdout(out : String) -> Result[Unit, String] {
  for raw_line in split_lines_lf(out) {
    let line = trim_str(raw_line)
    if line.contains("depends on axioms:") {
      if line.contains("sorryAx") ||
        line.contains("_native.bv_decide") ||
        line.contains("_native.native_decide") ||
        line.contains("Lean.ofReduceBool") ||
        line.contains("Lean.trustCompiler") {
        return Err(
          "strict axiom allow-list violation in #print axioms output: " + line,
        )
      }
      match impl_check_bracketed_axioms(line, "strict #print axioms audit") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    }
  }
  Ok(())
}

///|
fn impl_check_axioms_audit_str(
  audit_str : String,
  decl : String,
) -> Result[Unit, String] {
  if audit_str == "" {
    return Ok(())
  }
  if audit_str.contains("sorryAx") ||
    audit_str.contains("_native.bv_decide") ||
    audit_str.contains("_native.native_decide") ||
    audit_str.contains("Lean.ofReduceBool") ||
    audit_str.contains("Lean.trustCompiler") ||
    audit_str.contains("rejected") ||
    audit_str.contains("custom-axiom") {
    return Err(
      "L3 axiom audit violation in receipt '" + decl + "': " + audit_str,
    )
  }
  impl_check_bracketed_axioms(
    audit_str,
    "L3 receipt axioms_audit for '" + decl + "'",
  )
}

///|
fn impl_resolve_target_on_disk(mdir : String, target_path : String) -> String? {
  if target_path == "" {
    return None
  }
  let c0 = resolve_rel_path(mdir, target_path)
  if (@fs.is_file(c0) catch { _ => false }) {
    return Some(host_realpath(c0))
  }
  let mut cur = host_realpath(mdir)
  for _ in 0..<10 {
    let cand = (if cur == "/" { "" } else { cur }) + "/" + target_path
    if (@fs.is_file(cand) catch { _ => false }) {
      return Some(host_realpath(cand))
    }
    let parent = path_dirname(cur)
    if parent == cur || parent == "" {
      break
    }
    cur = parent
  }
  if (@fs.is_file(target_path) catch { _ => false }) {
    return Some(host_realpath(target_path))
  }
  None
}

///|
priv struct ImplReceiptEntry {
  evidence_level : String
  expected_outcome : String
  upgradable_to_l3 : Bool
  ir_only : Bool
  axioms_audit : String
  backend : String
  obligation_id : String
  theorem_name : String
  target_symbol : String
  property_kind : String
  status : String
  target_path : String
  target_sha256 : String
}

///|
fn impl_extract_entry(item : Json) -> ImplReceiptEntry? {
  match item {
    Object(m) => {
      let ev_level = json_str_field(m, "evidence_level")
      let exp_out = json_str_field(m, "expected_outcome")
      let upg = pr_json_bool_field(m, "upgradable_to_l3", false)
      let ir_flag = pr_json_bool_field(m, "ir_only", false)
      let ax_audit = json_str_field(m, "axioms_audit")
      let top_sym = json_str_field(m, "target_symbol")
      let top_pk = json_str_field(m, "property_kind")
      let rec_map = match m.get("receipt") {
        Some(Object(rm)) => rm
        _ => m
      }
      let ev_final = if ev_level != "" {
        ev_level
      } else {
        json_str_field(rec_map, "evidence_level")
      }
      let exp_final = if exp_out != "" {
        exp_out
      } else {
        json_str_field(rec_map, "expected_outcome")
      }
      let upg_final = upg ||
        pr_json_bool_field(rec_map, "upgradable_to_l3", false)
      let ir_final = ir_flag || pr_json_bool_field(rec_map, "ir_only", false)
      let ax_final = if ax_audit != "" {
        ax_audit
      } else {
        json_str_field(rec_map, "axioms_audit")
      }
      let sym_final = if top_sym != "" {
        top_sym
      } else {
        json_str_field(rec_map, "target_symbol")
      }
      let rec_pk = json_str_field(rec_map, "property_kind")
      let pk_final = if rec_pk != "" { rec_pk } else { top_pk }
      Some({
        evidence_level: ev_final,
        expected_outcome: exp_final,
        upgradable_to_l3: upg_final,
        ir_only: ir_final,
        axioms_audit: ax_final,
        backend: json_str_field(rec_map, "backend"),
        obligation_id: json_str_field(rec_map, "obligation_id"),
        theorem_name: json_str_field(rec_map, "theorem_name"),
        target_symbol: sym_final,
        property_kind: pk_final,
        status: json_str_field(rec_map, "status"),
        target_path: json_str_field(rec_map, "target_path"),
        target_sha256: json_str_field(rec_map, "target_sha256"),
      })
    }
    _ => None
  }
}

///|
fn impl_find_entry_in_array(
  root : Map[String, Json],
  arr_key : String,
  target_id : String,
) -> ImplReceiptEntry? {
  match root.get(arr_key) {
    Some(Array(items)) =>
      for it in items {
        match impl_extract_entry(it) {
          Some(ent) =>
            if ent.obligation_id == target_id ||
              (ent.theorem_name != "" && ent.theorem_name == target_id) {
              return Some(ent)
            }
          None => ()
        }
      }
    _ => ()
  }
  None
}

///|
fn impl_find_positive_entry(
  root : Map[String, Json],
  target_id : String,
) -> ImplReceiptEntry? {
  match impl_find_entry_in_array(root, "positive_proofs", target_id) {
    Some(e) => return Some(e)
    None => ()
  }
  match impl_find_entry_in_array(root, "obligations", target_id) {
    Some(e) => return Some(e)
    None => ()
  }
  match impl_find_entry_in_array(root, "proofs", target_id) {
    Some(e) => return Some(e)
    None => ()
  }
  match impl_extract_entry(Json::object(root)) {
    Some(ent) =>
      if ent.obligation_id == target_id ||
        (ent.theorem_name != "" && ent.theorem_name == target_id) {
        return Some(ent)
      }
    None => ()
  }
  None
}

///|
fn impl_stage_lean_workspace(
  auditor_path : String,
  mod_name : String,
  abs_src : String,
) -> Result[(String, String), String] {
  if auditor_path == "" {
    return Err(
      "MarsAudit.lean is missing (required for Lean 4.36.0 implementation-proof audit)",
    )
  }
  let work = match host_mkdtemp("mars-impl-lean-") {
    Some(d) => d
    None =>
      return Err("failed to create Lean implementation-audit scratch directory")
  }
  let mut lean_path = work
  let mut lake_ws_dir = ""
  let seed_map : Map[String, String] = Map([(mod_name, abs_src)])
  let lake_disc = match
    discover_lake_workspace(
      seed_map,
      lake_search_bound(host_realpath(path_dirname(abs_src))),
    ) {
    Ok(d) => d
    Err(e) => {
      host_rm_rf(work)
      return Err(e)
    }
  }
  if lake_disc.root != "" {
    lake_ws_dir = lake_disc.root
    lean_path = work + ":" + lake_disc.lean_path
  }
  let all_src_files : Map[String, String] = Map([
    ("MarsAudit", auditor_path),
    (mod_name, abs_src),
  ])
  let built : Map[String, Bool] = Map([])
  let visiting : Map[String, Bool] = Map([])

  fn compile_mod(mname : String) -> Result[Unit, String] {
    if built.contains(mname) {
      return Ok(())
    }
    if visiting.contains(mname) {
      return Err("cyclic Lean imports while staging " + mname)
    }
    visiting[mname] = true
    let src_p = match all_src_files.get(mname) {
      Some(p) => p
      None => return Ok(())
    }
    let raw_bytes = @fs.read_file_to_bytes(src_p) catch {
      _ => return Err("cannot read Lean source: " + src_p)
    }
    let dst_lean = work + "/" + module_to_rel_path(mname, ".lean")
    let dst_olean = work + "/" + module_to_rel_path(mname, ".olean")
    ignore(host_mkdir_p(path_dirname(dst_lean)))
    @fs.write_bytes_to_file(dst_lean, raw_bytes) catch {
      _ => return Err("failed to stage Lean module: " + mname)
    }
    let src_dir = path_dirname(src_p)
    let raw_text = bytes_to_string_lossy(raw_bytes)
    for dep in extract_lean_import_deps(raw_text) {
      if all_src_files.contains(dep) {
        match compile_mod(dep) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
      } else {
        let prebuilt_in_lake = lake_ws_dir != "" &&
          (@fs.is_file(
            lake_ws_dir +
            "/.lake/build/lib/lean/" +
            module_to_rel_path(dep, ".olean"),
          ) catch {
            _ => false
          })
        if !prebuilt_in_lake {
          let sib = src_dir + "/" + module_to_rel_path(dep, ".lean")
          if (@fs.is_file(sib) catch { _ => false }) {
            all_src_files[dep] = host_realpath(sib)
            match compile_mod(dep) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
          }
        }
      }
    }
    let cmd = [
      "lean", "+leanprover/lean4:v4.36.0", "-DwarningAsError=true", "--root", work,
      "-o", dst_olean, dst_lean,
    ]
    match run_tool_strict(cmd, work, [("LEAN_PATH", lean_path)]) {
      Err(e) => return Err(lean_missing_dir_hint(e, lake_disc))
      Ok(_) => ()
    }
    visiting.remove(mname)
    built[mname] = true
    Ok(())
  }

  for m in ["MarsAudit", mod_name] {
    match compile_mod(m) {
      Err(e) => {
        host_rm_rf(work)
        return Err(e)
      }
      Ok(_) => ()
    }
  }
  Ok((work, lean_path))
}

///|
fn impl_parse_the_subject_symbol(block : @syntax.Block) -> String {
  for f in block.fields {
    if f.key == "THE" && !f.raw_args.is_empty() {
      let first = impl_strip_delims(f.raw_args[0])
      if first != "" && first != "SHALL" {
        return first
      }
    }
  }
  ""
}

///|
fn impl_lambda_binders(
  subjs : Array[(String, String)],
  body : String,
) -> String {
  let parts : Array[String] = []
  for s in subjs {
    let binder = if impl_lean_expr_mentions_var(body, s.0) {
      s.0
    } else {
      "_" + s.0
    }
    parts.push("(" + binder + " : " + s.1 + ")")
  }
  join_sep(parts, " ")
}

///|
fn impl_build_expected_prop_and_depends(
  rb : @checker.ResolvedBlock,
  decl_status : String,
) -> Result[(String, Array[String]), String] {
  if rb.block.kind == "statement" {
    let mut lean_prop = ""
    for f in rb.block.fields {
      if f.key == "lean" && !f.raw_args.is_empty() {
        lean_prop = impl_strip_delims(f.raw_args[0])
      }
    }
    if impl_is_trivial_true(lean_prop) {
      return Err(
        "statement '" +
        rb.qualified_id +
        "' missing non-trivial `lean` proposition for exact-type audit",
      )
    }
    let expected_main = if decl_status == "refuted" {
      "¬ (" + lean_prop + ")"
    } else {
      lean_prop
    }
    return Ok((expected_main, []))
  }

  let subjs = impl_extract_named_colon_pairs(rb.block, "subject")
  let wheres = impl_extract_named_colon_pairs(rb.block, "WHERE")
  let mut verb = "PROVE"
  let mut goal = ""
  let mut exact_only = false
  for f in rb.block.fields {
    if f.key == "THE" {
      let parsed = impl_parse_the_clause(f)
      verb = parsed.0
      goal = parsed.1
      exact_only = parsed.2
    }
  }
  if impl_is_trivial_true(goal) {
    return Err(
      "requirement '" +
      rb.qualified_id +
      "' missing non-trivial THE goal for exact-type Lean audit",
    )
  }
  let conds : Array[String] = []
  for wpair in wheres {
    conds.push(wpair.1)
  }
  let body = if exact_only {
    impl_lean_conjunction(conds) + " ↔ (" + goal + ")"
  } else {
    goal
  }
  let prems = if exact_only { [] } else { conds }
  let family = if verb == "REFUTE" {
    let inner_refute = impl_apply_quantifiers(
      rb.block,
      impl_lean_implication_chain(conds, goal),
      false,
      false,
    )
    "¬ (" + inner_refute + ")"
  } else {
    impl_apply_quantifiers(
      rb.block,
      impl_lean_implication_chain(prems, body),
      false,
      false,
    )
  }
  let mut full_stmt = family
  for i = subjs.length() - 1; i >= 0; i = i - 1 {
    full_stmt = "∀ (" + subjs[i].0 + " : " + subjs[i].1 + "), " + full_stmt
  }

  let dep_lines : Array[String] = []
  if !subjs.is_empty() && verb != "REFUTE" {
    let pred_lam = impl_lambda_binders(subjs, goal)
    dep_lines.push(
      "def marsImplPredicate := fun " + pred_lam + " => (" + goal + " : Prop)",
    )
    let prem_refs : Array[String] = []
    for wi = 0; wi < conds.length(); wi = wi + 1 {
      let pname = "marsImplPremise" + wi.to_string()
      prem_refs.push(pname)
      let plam = impl_lambda_binders(subjs, conds[wi])
      dep_lines.push(
        "def " + pname + " := fun " + plam + " => (" + conds[wi] + " : Prop)",
      )
    }
    let prem_clause = if !prem_refs.is_empty() {
      " premises [" + join_sep(prem_refs, ", ") + "]"
    } else {
      ""
    }
    dep_lines.push(
      "#mars_depends " +
      impl_lean_str_lit(rb.qualified_id) +
      " marsImplPredicate" +
      prem_clause,
    )
  }
  Ok((full_stmt, dep_lines))
}

///|
/// Live Lean 4.36.0 exact-type, non-triviality, origin, subject-dependency, and
/// kernel-axiom verification for an L3 `.lean` target referenced by a JSON
/// implementation receipt: verifies `target_symbol` originates in `MarsImplTarget`,
/// matches the ledger row's exact `SHALL PROVE`/`lean` proposition via
/// `#mars_audit_impl` (`Kernel.isDefEqGuarded`), rejects trivial `True` / reflexive /
/// closed-prop theorems, enforces `#mars_no_axioms_in [MarsImplTarget]`, and
/// restricts EVERY theorem to `[propext, Classical.choice, Quot.sound]`.
fn impl_verify_lean_l3_target(
  auditor_path : String,
  rb : @checker.ResolvedBlock,
  target_symbol : String,
  abs_target : String,
  target_path : String,
  decl_status : String,
) -> Result[Unit, String] {
  if target_symbol == "" {
    return Err(
      "receipt-backed L3 Lean target '" +
      target_path +
      "' missing target_symbol for exact-type audit",
    )
  }
  let (expected_main, dep_lines) = match
    impl_build_expected_prop_and_depends(rb, decl_status) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let (work, lean_path) = match
    impl_stage_lean_workspace(auditor_path, "MarsImplTarget", abs_target) {
    Ok(p) => p
    Err(e) =>
      return Err(
        "Lean 4.36.0 L3 target compilation failed for '" +
        target_path +
        "': " +
        e,
      )
  }
  let lines : Array[String] = [
    "import Lean",
    "import MarsAudit",
    "import MarsImplTarget",
    "",
    "set_option autoImplicit false",
    "",
    "def marsImplExpected : Prop := " + expected_main,
    "#mars_origin " +
    impl_lean_str_lit(rb.qualified_id) +
    " " +
    target_symbol +
    " [MarsImplTarget]",
    "#mars_signature " +
    impl_lean_str_lit(rb.qualified_id) +
    " marsImplExpected",
    "#mars_audit_impl " +
    impl_lean_str_lit(rb.qualified_id) +
    " " +
    target_symbol +
    " against marsImplExpected",
  ]
  for dl in dep_lines {
    lines.push(dl)
  }
  lines.push("#print axioms " + target_symbol)
  lines.push("#mars_no_axioms_in [MarsImplTarget]")
  lines.push("")
  lines.push("open Lean in")
  lines.push("run_meta do")
  lines.push("  let env ← getEnv")
  lines.push("  let some idx := env.getModuleIdx? `MarsImplTarget")
  lines.push("    | throwError \"missing MarsImplTarget module\"")
  lines.push(
    "  let allowed : List Name := [``propext, ``Classical.choice, ``Quot.sound]",
  )
  lines.push("  let mut checked := 0")
  lines.push("  for info in env.header.moduleData[idx.toNat]!.constants do")
  lines.push("    if info matches .thmInfo _ then")
  lines.push("      checked := checked + 1")
  lines.push("      let axioms ← collectAxioms info.name")
  lines.push("      for ax in axioms do")
  lines.push("        unless allowed.contains ax do")
  lines.push(
    "          throwError \"MARS impl L3 target violation: theorem {info.name} uses forbidden axiom {ax}\"",
  )
  lines.push("  if checked == 0 then")
  lines.push(
    "    throwError \"MARS impl L3 target violation: no theorems found in MarsImplTarget\"",
  )

  let check_path = work + "/MarsImplTargetCheck.lean"
  @fs.write_string_to_file(check_path, join_sep(lines, "\n") + "\n") catch {
    _ => {
      host_rm_rf(work)
      return Err("failed to write Lean L3 target audit driver")
    }
  }
  let res = run_tool_strict(
    [
      "lean", "+leanprover/lean4:v4.36.0", "-DwarningAsError=true", "--root", work,
      check_path,
    ],
    work,
    [("LEAN_PATH", lean_path)],
  )
  host_rm_rf(work)
  match res {
    Err(e) =>
      Err(
        "Lean 4.36.0 L3 semantic audit failed for '" + target_path + "': " + e,
      )
    Ok(out) => impl_check_print_axioms_stdout(out)
  }
}

///|
/// Live Lean 4.36.0 refutation check for a `.lean` negative-control artifact:
/// requires Lean to FAIL to prove the mutated/premise-dropped theorem (rejecting
/// any weakened `: True := trivial` negative control that unexpectedly succeeds).
fn impl_verify_lean_negative_control_refuted(
  abs_neg : String,
  neg_path : String,
  neg_id : String,
) -> Result[Unit, String] {
  match
    run_tool_strict(
      ["lean", "+leanprover/lean4:v4.36.0", "-DwarningAsError=true", abs_neg],
      path_dirname(abs_neg),
      [],
    ) {
    Ok(_) =>
      Err(
        "drop negative control '" +
        neg_id +
        "' Lean artifact '" +
        neg_path +
        "' unexpectedly proved instead of refuting",
      )
    Err(e) =>
      if e.contains("no such file") ||
        e.contains("failed to read") ||
        e.contains("unknown module prefix") {
        Err(
          "drop negative control '" +
          neg_id +
          "' Lean artifact '" +
          neg_path +
          "' failed to load: " +
          e,
        )
      } else {
        Ok(())
      }
  }
}

///|
/// Full Lean 4.36.0 semantic verification for a pinned `.lean` implementation-proof
/// artifact: emits `#mars_audit` exact-type check (`checkType env actual target`),
/// `#mars_no_axioms_in [MarsImplArtifact]`, `#print axioms` strict allow-list
/// (`propext`, `Classical.choice`, `Quot.sound` ONLY — zero `sorryAx`, zero
/// `_native.bv_decide.ax_*`), AND verifies declared `witness` and premise-removal
/// `drop` declarations directly in Lean 4.36.0.
fn impl_verify_lean_artifact(
  auditor_path : String,
  rb : @checker.ResolvedBlock,
  decl : String,
  art_path : String,
  abs_art : String,
  decl_status : String,
  witnesses : Array[String],
  drops : Array[(String, String)],
) -> Result[(String, Bool), String] {
  for w in witnesses {
    if w == decl {
      return Err(
        "witness declaration '" +
        w +
        "' cannot alias primary proof declaration '" +
        decl +
        "'",
      )
    }
  }
  for dp in drops {
    if dp.1 == decl {
      return Err(
        "drop declaration '" +
        dp.1 +
        "' cannot alias primary proof declaration '" +
        decl +
        "'",
      )
    }
  }

  let lines : Array[String] = [
    "import Lean", "import MarsAudit", "import MarsImplArtifact", "", "set_option autoImplicit false",
    "",
  ]

  if rb.block.kind == "statement" {
    let mut lean_prop = ""
    for f in rb.block.fields {
      if f.key == "lean" && !f.raw_args.is_empty() {
        lean_prop = impl_strip_delims(f.raw_args[0])
      }
    }
    if impl_is_trivial_true(lean_prop) {
      return Err(
        "statement '" +
        rb.qualified_id +
        "' missing non-trivial `lean` proposition for exact-type audit",
      )
    }
    let expected_main = if decl_status == "refuted" {
      "¬ (" + lean_prop + ")"
    } else {
      lean_prop
    }
    lines.push("def marsImplExpected : Prop := " + expected_main)
    lines.push(
      "#mars_origin " +
      impl_lean_str_lit(rb.qualified_id) +
      " " +
      decl +
      " [MarsImplArtifact]",
    )
    lines.push(
      "#mars_signature " +
      impl_lean_str_lit(rb.qualified_id) +
      " marsImplExpected",
    )
    lines.push(
      "#mars_audit_impl " +
      impl_lean_str_lit(rb.qualified_id) +
      " " +
      decl +
      " against marsImplExpected",
    )
    lines.push("#print axioms " + decl)
    lines.push("")
    lines.push("open Lean in")
    lines.push(
      "private def marsImplCheckPropDecl (label : String) (n : Name) (forbidExpected? : Option Name) : MetaM Unit := do",
    )
    lines.push("  let env ← getEnv")
    lines.push("  let some info := env.checked.get.find? n")
    lines.push(
      "    | throwError \"MARS impl {label}: missing declaration {n}\"",
    )
    lines.push(
      "  let ty := info.instantiateTypeLevelParams (info.levelParams.map fun _ => Level.zero)",
    )
    lines.push("  let sort ← Meta.whnf (← Meta.inferType ty)")
    lines.push("  unless sort == .sort .zero do")
    lines.push(
      "    throwError \"MARS impl {label}: declaration {n} is not a Prop proof\"",
    )
    lines.push("  let tyWhnf ← Meta.whnf ty")
    lines.push("  if ← Meta.isDefEq tyWhnf (mkConst ``True) then")
    lines.push(
      "    throwError \"MARS impl {label}: declaration {n} proves trivial True\"",
    )
    lines.push(
      "  if tyWhnf.isAppOfArity ``Eq 3 || tyWhnf.isAppOfArity ``Iff 2 then",
    )
    lines.push("    let args := tyWhnf.getAppArgs")
    lines.push("    if ← Meta.isDefEq args[args.size - 2]! args.back! then")
    lines.push(
      "      throwError \"MARS impl {label}: declaration {n} proves trivial reflexive identity\"",
    )
    lines.push("  if let some expName := forbidExpected? then")
    lines.push(
      "    let some (.defnInfo expInfo) := env.checked.get.find? expName",
    )
    lines.push(
      "      | throwError \"MARS impl {label}: missing expected definition {expName}\"",
    )
    lines.push("    if ← Meta.isDefEq ty expInfo.value then")
    lines.push(
      "      throwError \"MARS impl {label}: drop declaration {n} duplicates primary statement type\"",
    )
    lines.push("    unless tyWhnf.isAppOf ``Exists || tyWhnf.isAppOf ``Not do")
    lines.push(
      "      throwError \"MARS impl {label}: drop declaration {n} must be an existential counterexample (∃) or negation (¬)\"",
    )
    lines.push("  let axioms ← collectAxioms n")
    lines.push(
      "  let allowed : List Name := [``propext, ``Classical.choice, ``Quot.sound]",
    )
    lines.push("  for ax in axioms do")
    lines.push("    unless allowed.contains ax do")
    lines.push(
      "      throwError \"MARS impl {label}: declaration {n} uses forbidden axiom {ax}\"",
    )
    lines.push("")
    for w in witnesses {
      lines.push(
        "run_meta marsImplCheckPropDecl " +
        impl_lean_str_lit(rb.qualified_id + "/witness") +
        " ``" +
        w +
        " none",
      )
      lines.push("#print axioms " + w)
    }
    for dp in drops {
      lines.push(
        "run_meta marsImplCheckPropDecl " +
        impl_lean_str_lit(rb.qualified_id + "/drop/" + dp.0) +
        " ``" +
        dp.1 +
        " (some ``marsImplExpected)",
      )
      lines.push("#print axioms " + dp.1)
    }
  } else {
    // Requirement block: verify exact main theorem, exact existential witness,
    // and exact premise-removal `drop` counter-witnesses in Lean 4.36.0.
    let subjs = impl_extract_named_colon_pairs(rb.block, "subject")
    let wheres = impl_extract_named_colon_pairs(rb.block, "WHERE")
    let mut verb = "PROVE"
    let mut goal = ""
    let mut exact_only = false
    for f in rb.block.fields {
      if f.key == "THE" {
        let parsed = impl_parse_the_clause(f)
        verb = parsed.0
        goal = parsed.1
        exact_only = parsed.2
      }
    }
    if impl_is_trivial_true(goal) {
      return Err(
        "requirement '" +
        rb.qualified_id +
        "' missing non-trivial THE goal for exact-type Lean audit",
      )
    }
    if wheres.is_empty() {
      return Err(
        "requirement '" +
        rb.qualified_id +
        "' has no WHERE premises to discharge declared drop controls in Lean",
      )
    }
    let dropped_map : Map[String, String] = Map([])
    for dp in drops {
      dropped_map[dp.0] = dp.1
    }
    let where_names : Map[String, Bool] = Map([])
    for wpair in wheres {
      where_names[wpair.0] = true
      if !dropped_map.contains(wpair.0) {
        return Err(
          "requirement '" +
          rb.qualified_id +
          "' missing drop declaration for WHERE premise '" +
          wpair.0 +
          "'",
        )
      }
    }
    for dp in drops {
      if !where_names.contains(dp.0) {
        return Err(
          "drop premise '" +
          dp.0 +
          "' does not match any declared WHERE premise on '" +
          rb.qualified_id +
          "'",
        )
      }
    }

    let conds : Array[String] = []
    for wpair in wheres {
      conds.push(wpair.1)
    }
    let body = if exact_only {
      impl_lean_conjunction(conds) + " ↔ (" + goal + ")"
    } else {
      goal
    }
    let prems = if exact_only { [] } else { conds }
    let family = if verb == "REFUTE" {
      let inner_refute = impl_apply_quantifiers(
        rb.block,
        impl_lean_implication_chain(conds, goal),
        false,
        false,
      )
      "¬ (" + inner_refute + ")"
    } else {
      impl_apply_quantifiers(
        rb.block,
        impl_lean_implication_chain(prems, body),
        false,
        false,
      )
    }
    let mut full_stmt = family
    for i = subjs.length() - 1; i >= 0; i = i - 1 {
      full_stmt = "∀ (" + subjs[i].0 + " : " + subjs[i].1 + "), " + full_stmt
    }
    lines.push("def marsImplExpected : Prop := " + full_stmt)
    lines.push(
      "#mars_origin " +
      impl_lean_str_lit(rb.qualified_id) +
      " " +
      decl +
      " [MarsImplArtifact]",
    )
    lines.push(
      "#mars_signature " +
      impl_lean_str_lit(rb.qualified_id) +
      " marsImplExpected",
    )
    lines.push(
      "#mars_audit_impl " +
      impl_lean_str_lit(rb.qualified_id) +
      " " +
      decl +
      " against marsImplExpected",
    )
    if !subjs.is_empty() && verb != "REFUTE" {
      let pred_lam = impl_lambda_binders(subjs, goal)
      lines.push(
        "def marsImplPredicate := fun " + pred_lam + " => (" + goal + " : Prop)",
      )
      let prem_refs : Array[String] = []
      for wi = 0; wi < conds.length(); wi = wi + 1 {
        let pname = "marsImplPremise" + wi.to_string()
        prem_refs.push(pname)
        let plam = impl_lambda_binders(subjs, conds[wi])
        lines.push(
          "def " + pname + " := fun " + plam + " => (" + conds[wi] + " : Prop)",
        )
      }
      let prem_clause = if !prem_refs.is_empty() {
        " premises [" + join_sep(prem_refs, ", ") + "]"
      } else {
        ""
      }
      lines.push(
        "#mars_depends " +
        impl_lean_str_lit(rb.qualified_id) +
        " marsImplPredicate" +
        prem_clause,
      )
    }
    lines.push("#print axioms " + decl)

    let wit_ty = impl_apply_quantifiers(
      rb.block,
      impl_lean_conjunction(conds),
      true,
      true,
    )
    lines.push("def marsImplWitnessExpected : Prop := " + wit_ty)
    for w in witnesses {
      lines.push(
        "#mars_audit_impl " +
        impl_lean_str_lit(rb.qualified_id + "/witness") +
        " " +
        w +
        " against marsImplWitnessExpected",
      )
      lines.push("#print axioms " + w)
    }

    for wi = 0; wi < wheres.length(); wi = wi + 1 {
      let pname = wheres[wi].0
      let omitted = wheres[wi].1
      let dterm = dropped_map[pname]
      let parts : Array[String] = []
      for wj = 0; wj < wheres.length(); wj = wj + 1 {
        if wj != wi {
          parts.push(wheres[wj].1)
        }
      }
      parts.push("¬ (" + omitted + ")")
      parts.push("¬ (" + goal + ")")
      let drop_ty = impl_apply_quantifiers(
        rb.block,
        impl_lean_conjunction(parts),
        true,
        true,
      )
      let exp_name = "marsImplDropExpected" + wi.to_string()
      lines.push("def " + exp_name + " : Prop := " + drop_ty)
      lines.push(
        "#mars_audit_impl " +
        impl_lean_str_lit(rb.qualified_id + "/drop/" + pname) +
        " " +
        dterm +
        " against " +
        exp_name,
      )
      lines.push("#print axioms " + dterm)
    }
  }

  lines.push("")
  lines.push("#mars_no_axioms_in [MarsImplArtifact]")

  let (work, lean_path) = match
    impl_stage_lean_workspace(auditor_path, "MarsImplArtifact", abs_art) {
    Ok(p) => p
    Err(e) =>
      return Err("Lean 4.36.0 compilation failed for '" + art_path + "': " + e)
  }
  let check_path = work + "/MarsImplCheck.lean"
  @fs.write_string_to_file(check_path, join_sep(lines, "\n") + "\n") catch {
    _ => {
      host_rm_rf(work)
      return Err(
        "failed to write Lean semantic audit driver for '" + art_path + "'",
      )
    }
  }
  let res = run_tool_strict(
    [
      "lean", "+leanprover/lean4:v4.36.0", "-DwarningAsError=true", "--root", work,
      check_path,
    ],
    work,
    [("LEAN_PATH", lean_path)],
  )
  host_rm_rf(work)
  match res {
    Err(e) =>
      Err("Lean 4.36.0 semantic audit failed for '" + art_path + "': " + e)
    Ok(out) =>
      match impl_check_print_axioms_stdout(out) {
        Err(e) => Err(e)
        Ok(_) => Ok(("L3", true))
      }
  }
}

///|
fn impl_verify_single_row(
  mdir : String,
  auditor_path : String,
  rb : @checker.ResolvedBlock,
  lane : String,
  decl : String,
  art_path : String,
  art_sha : String,
  decl_status : String,
  lean_compiled_cache : Map[String, Result[Unit, String]],
) -> Result[(String, Bool), String] {
  // 1. Pinned artifact/receipt exists on disk & matches SHA-256
  let abs_art = host_realpath(resolve_rel_path(mdir, art_path))
  let art_bytes = @fs.read_file_to_bytes(abs_art) catch {
    _ =>
      return Err(
        "cannot read pinned implementation-proof artifact: " + art_path,
      )
  }
  let actual_art_sha = @crypto.bytes_to_hex_string(@crypto.sha256(art_bytes))
  if actual_art_sha != art_sha {
    return Err(
      "pinned artifact sha256 mismatch for '" +
      art_path +
      "' (pinned=" +
      art_sha +
      " disk=" +
      actual_art_sha +
      ")",
    )
  }

  // 2. Collect witness, drop, and code_pin controls from the row.
  // BOTH non-empty witness AND non-empty drop are UNCONDITIONALLY required for
  // EVERY implementation-proof row (requirement OR statement).
  let witnesses : Array[String] = []
  let drops : Array[(String, String)] = []
  let code_pins : Array[(String, String)] = []
  for f in rb.block.fields {
    if f.key == "witness" && !f.raw_args.is_empty() {
      let w = impl_strip_delims(f.raw_args[0])
      if w != "" {
        witnesses.push(w)
      }
    } else if f.key == "drop" && f.raw_args.length() >= 2 {
      let prem = impl_strip_delims(f.raw_args[0])
      let neg = impl_strip_delims(f.raw_args[1])
      if prem != "" && neg != "" {
        drops.push((prem, neg))
      }
    } else if f.key == "code_pin" && f.raw_args.length() >= 2 {
      let cp_path = impl_strip_delims(f.raw_args[0])
      let cp_sha = impl_strip_delims(f.raw_args[1])
      if cp_path != "" && is_hex64_str(cp_sha) {
        code_pins.push((cp_path, cp_sha))
      }
    }
  }
  if witnesses.is_empty() {
    return Err("missing non-empty witness control on implementation-proof row")
  }
  if drops.is_empty() {
    return Err(
      "missing non-empty drop negative-control on implementation-proof row",
    )
  }
  for cp in code_pins {
    let abs_cp = host_realpath(resolve_rel_path(mdir, cp.0))
    let cp_bytes = @fs.read_file_to_bytes(abs_cp) catch {
      _ => return Err("code_pin file does not exist on disk: " + cp.0)
    }
    let cp_actual = @crypto.bytes_to_hex_string(@crypto.sha256(cp_bytes))
    if cp_actual != cp.1 {
      return Err(
        "code_pin sha256 mismatch on disk for '" +
        cp.0 +
        "' (pinned=" +
        cp.1 +
        " disk=" +
        cp_actual +
        ")",
      )
    }
  }

  // 3. Verify artifact content according to format (.json receipt vs .lean proof)
  if art_path.has_suffix(".json") {
    let txt = bytes_to_string_lossy(art_bytes)
    let parsed = @json.parse(txt) catch {
      _ =>
        return Err(
          "invalid JSON in pinned implementation-proof receipt: " + art_path,
        )
    }
    let root = match parsed {
      Object(m) => m
      _ =>
        return Err(
          "expected JSON object in implementation-proof receipt: " + art_path,
        )
    }
    let entry = match impl_find_positive_entry(root, decl) {
      Some(e) => e
      None =>
        return Err(
          "obligation '" + decl + "' not found in receipt '" + art_path + "'",
        )
    }
    if entry.backend == "" || entry.backend != lane {
      return Err(
        "receipt backend '" +
        entry.backend +
        "' does not match declared proof lane '" +
        lane +
        "'",
      )
    }
    if entry.status != "proved" {
      return Err(
        "receipt obligation '" +
        decl +
        "' is not proved (status='" +
        entry.status +
        "')",
      )
    }
    if entry.upgradable_to_l3 {
      return Err(
        "non-upgradable lattice violation: receipt sets upgradable_to_l3=true",
      )
    }
    // Fail closed on missing or invalid explicit evidence_level (NEVER default to L3!)
    let valid_ev_level = entry.evidence_level == "L0" ||
      entry.evidence_level == "L1" ||
      entry.evidence_level == "L2" ||
      entry.evidence_level == "L3"
    if !valid_ev_level {
      return Err(
        "receipt entry '" +
        decl +
        "' missing or invalid explicit evidence_level '" +
        entry.evidence_level +
        "' (must be explicit L0, L1, L2, or L3; never defaults to L3)",
      )
    }
    if @checker.is_smt_capped_impl_lane(lane) {
      if entry.evidence_level == "L3" {
        return Err(
          "non-upgradable lattice violation: SMT/BMC lane '" +
          lane +
          "' is capped at L2 and cannot claim evidence_level L3",
        )
      }
      if decl_status == "proved" {
        return Err(
          "non-upgradable lattice violation: SMT/BMC lane '" +
          lane +
          "' is capped at L2 and cannot discharge 'status proved'",
        )
      }
    }
    if entry.ir_only {
      if entry.evidence_level == "L3" {
        return Err(
          "non-upgradable lattice violation: ir_only receipt '" +
          decl +
          "' is capped at L2 and cannot claim L3",
        )
      }
      if decl_status == "proved" {
        return Err(
          "non-upgradable lattice violation: ir_only receipt '" +
          decl +
          "' cannot discharge 'status proved'",
        )
      }
    }
    if entry.evidence_level == "L3" {
      if lane != "lean_bv_decide" {
        return Err(
          "non-upgradable lattice violation: only pure-kernel Lean 4 may claim L3, not lane '" +
          lane +
          "'",
        )
      }
      match impl_check_axioms_audit_str(entry.axioms_audit, decl) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    }
    if entry.target_path == "" {
      return Err("receipt entry '" + decl + "' missing target_path")
    }
    if !is_hex64_str(entry.target_sha256) {
      return Err(
        "receipt entry '" + decl + "' missing valid 64-hex target_sha256",
      )
    }
    let abs_target = match
      impl_resolve_target_on_disk(mdir, entry.target_path) {
      Some(p) => p
      None =>
        return Err(
          "referenced target_path does not exist on disk: " + entry.target_path,
        )
    }
    let tgt_bytes = @fs.read_file_to_bytes(abs_target) catch {
      _ =>
        return Err("cannot read referenced target_path: " + entry.target_path)
    }
    let live_tgt_sha = @crypto.bytes_to_hex_string(@crypto.sha256(tgt_bytes))
    if live_tgt_sha != entry.target_sha256 {
      return Err(
        "target_sha256 mismatch on disk for '" +
        entry.target_path +
        "' (receipt=" +
        entry.target_sha256 +
        " disk=" +
        live_tgt_sha +
        ")",
      )
    }
    // For L3 Lean targets referenced by JSON receipts, run live Lean 4.36.0
    // exact-type, non-triviality, origin, dependency, and strict-axiom audit!
    if entry.evidence_level == "L3" && entry.target_path.has_suffix(".lean") {
      let target_sym = if entry.target_symbol != "" {
        entry.target_symbol
      } else if entry.theorem_name != "" {
        entry.theorem_name
      } else {
        impl_parse_the_subject_symbol(rb.block)
      }
      if target_sym == "" {
        return Err(
          "receipt entry '" +
          decl +
          "' for L3 Lean target '" +
          entry.target_path +
          "' missing target_symbol / theorem_name",
        )
      }
      let cache_key = abs_target +
        "\u0000" +
        target_sym +
        "\u0000" +
        rb.qualified_id
      let cached = match lean_compiled_cache.get(cache_key) {
        Some(prev) => prev
        None => {
          let r = impl_verify_lean_l3_target(
            auditor_path,
            rb,
            target_sym,
            abs_target,
            entry.target_path,
            decl_status,
          )
          lean_compiled_cache[cache_key] = r
          r
        }
      }
      match cached {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    }

    // Strictly verify EVERY witness resolves in receipt positive proofs / witnesses with valid disk hash
    let has_dedicated_witnesses = match root.get("witnesses") {
      Some(Array(items)) => !items.is_empty()
      _ => false
    }
    for w in witnesses {
      if has_dedicated_witnesses && w == decl {
        return Err(
          "witness '" +
          w +
          "' cannot alias primary proof obligation '" +
          decl +
          "' when receipt supplies dedicated witnesses",
        )
      }
      let w_entry = if has_dedicated_witnesses {
        impl_find_entry_in_array(root, "witnesses", w)
      } else {
        impl_find_positive_entry(root, w)
      }
      match w_entry {
        Some(we) => {
          if we.status != "proved" {
            return Err(
              "witness obligation '" +
              w +
              "' is not proved (status='" +
              we.status +
              "')",
            )
          }
          if we.target_path == "" {
            return Err("witness obligation '" + w + "' missing target_path")
          }
          if !is_hex64_str(we.target_sha256) {
            return Err(
              "witness obligation '" +
              w +
              "' missing valid 64-hex target_sha256",
            )
          }
          match impl_resolve_target_on_disk(mdir, we.target_path) {
            Some(wp) => {
              let wb = @fs.read_file_to_bytes(wp) catch {
                _ =>
                  return Err(
                    "cannot read witness target_path: " + we.target_path,
                  )
              }
              let wsha = @crypto.bytes_to_hex_string(@crypto.sha256(wb))
              if wsha != we.target_sha256 {
                return Err(
                  "witness target_sha256 mismatch on disk for '" +
                  we.target_path +
                  "'",
                )
              }
            }
            None =>
              return Err(
                "witness target_path does not exist on disk: " + we.target_path,
              )
          }
        }
        None =>
          return Err(
            "witness obligation '" +
            w +
            "' not found in receipt '" +
            art_path +
            "'",
          )
      }
    }

    // For requirement blocks, verify 1-to-1 coverage between WHERE premises and `drop` controls
    if rb.block.kind == "requirement" {
      let wheres = impl_extract_named_colon_pairs(rb.block, "WHERE")
      let where_names : Map[String, Bool] = Map([])
      let drop_names : Map[String, Bool] = Map([])
      for dp in drops {
        drop_names[dp.0] = true
      }
      for wp in wheres {
        where_names[wp.0] = true
        if !drop_names.contains(wp.0) {
          return Err(
            "requirement '" +
            rb.qualified_id +
            "' missing drop negative-control for WHERE premise '" +
            wp.0 +
            "'",
          )
        }
      }
      for dp in drops {
        if !where_names.contains(dp.0) {
          return Err(
            "drop premise '" +
            dp.0 +
            "' does not match any declared WHERE premise on '" +
            rb.qualified_id +
            "'",
          )
        }
      }
    }

    // Strictly require non-empty negative_controls and verify EVERY drop control
    // is a genuine distinct negative control with status == "refuted", matching disk
    // SHA-256, and live Lean refutation when pointing to a `.lean` artifact!
    let has_nonempty_neg = match root.get("negative_controls") {
      Some(Array(items)) => !items.is_empty()
      _ => false
    }
    if !has_nonempty_neg {
      return Err(
        "receipt '" +
        art_path +
        "' missing non-empty negative_controls array required to discharge drop controls",
      )
    }
    for dp in drops {
      if dp.1 == decl {
        return Err(
          "drop negative control '" +
          dp.1 +
          "' cannot alias primary proof obligation '" +
          decl +
          "'",
        )
      }
      match impl_find_entry_in_array(root, "negative_controls", dp.1) {
        Some(ne) => {
          if ne.obligation_id == entry.obligation_id {
            return Err(
              "drop negative control '" +
              dp.1 +
              "' cannot share primary obligation_id '" +
              entry.obligation_id +
              "'",
            )
          }
          if ne.target_symbol != "" &&
            entry.target_symbol != "" &&
            ne.target_symbol == entry.target_symbol {
            return Err(
              "drop negative control '" +
              dp.1 +
              "' cannot share primary target_symbol '" +
              entry.target_symbol +
              "'",
            )
          }
          if ne.backend != "" && ne.backend != lane {
            return Err(
              "drop negative control '" +
              dp.1 +
              "' backend '" +
              ne.backend +
              "' does not match lane '" +
              lane +
              "'",
            )
          }
          if ne.property_kind != "" &&
            !ne.property_kind.contains("negative_control") {
            return Err(
              "drop negative control '" +
              dp.1 +
              "' has non-negative property_kind '" +
              ne.property_kind +
              "'",
            )
          }
          let status_is_refuted = ne.status == "refuted" ||
            ne.status == "counterexample" ||
            ne.status == "disproved"
          let expected_is_refuted = ne.expected_outcome == "" ||
            ne.expected_outcome == "refuted" ||
            ne.expected_outcome == "counterexample" ||
            ne.expected_outcome == "disproved"
          if !status_is_refuted || !expected_is_refuted {
            return Err(
              "drop negative control '" +
              dp.1 +
              "' for premise '" +
              dp.0 +
              "' is not refuted (status='" +
              ne.status +
              "')",
            )
          }
          if ne.target_path == "" {
            return Err(
              "drop negative control '" +
              dp.1 +
              "' for premise '" +
              dp.0 +
              "' missing target_path",
            )
          }
          if ne.target_path == entry.target_path {
            return Err(
              "drop negative control '" +
              dp.1 +
              "' must reference a distinct mutated/premise-dropped artifact (cannot reuse '" +
              entry.target_path +
              "')",
            )
          }
          if !is_hex64_str(ne.target_sha256) {
            return Err(
              "drop negative control '" +
              dp.1 +
              "' for premise '" +
              dp.0 +
              "' missing valid 64-hex target_sha256",
            )
          }
          let abs_neg = match
            impl_resolve_target_on_disk(mdir, ne.target_path) {
            Some(np) => np
            None =>
              return Err(
                "drop negative control target_path does not exist on disk: " +
                ne.target_path,
              )
          }
          let neg_bytes = @fs.read_file_to_bytes(abs_neg) catch {
            _ =>
              return Err(
                "cannot read drop negative control target_path: " +
                ne.target_path,
              )
          }
          let neg_sha = @crypto.bytes_to_hex_string(@crypto.sha256(neg_bytes))
          if neg_sha != ne.target_sha256 {
            return Err(
              "drop negative control target_sha256 mismatch on disk for '" +
              ne.target_path +
              "' (receipt=" +
              ne.target_sha256 +
              " disk=" +
              neg_sha +
              ")",
            )
          }
          if entry.evidence_level == "L3" && ne.target_path.has_suffix(".lean") {
            let neg_key = "NEG_REFUTE\u0000" + abs_neg
            let neg_res = match lean_compiled_cache.get(neg_key) {
              Some(prev) => prev
              None => {
                let r = impl_verify_lean_negative_control_refuted(
                  abs_neg,
                  ne.target_path,
                  dp.1,
                )
                lean_compiled_cache[neg_key] = r
                r
              }
            }
            match neg_res {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
          }
        }
        None =>
          return Err(
            "drop negative control '" +
            dp.1 +
            "' for premise '" +
            dp.0 +
            "' not found in receipt negative_controls",
          )
      }
    }

    if @checker.is_smt_capped_impl_lane(lane) ||
      entry.ir_only ||
      entry.evidence_level != "L3" {
      if decl_status == "proved" {
        return Err(
          "receipt entry '" +
          decl +
          "' at evidence_level '" +
          entry.evidence_level +
          "' cannot discharge 'status proved' (pure-kernel L3 Lean 4 proof required)",
        )
      }
      return Ok((entry.evidence_level, false))
    }
    Ok(("L3", true))
  } else if art_path.has_suffix(".lean") {
    if lane != "lean_bv_decide" {
      return Err(
        "pinned .lean artifact is only valid for lane 'lean_bv_decide', not '" +
        lane +
        "'",
      )
    }
    impl_verify_lean_artifact(
      auditor_path, rb, decl, art_path, abs_art, decl_status, witnesses, drops,
    )
  } else {
    Err("unsupported implementation-proof artifact format: " + art_path)
  }
}

///|
/// Bound for the Lake-root ancestor walk: the git toplevel holding `dir` when
/// one exists, else `dir` itself (realpath in both cases).
fn lake_search_bound(dir : String) -> String {
  match
    run_tool_strict(["git", "-C", dir, "rev-parse", "--show-toplevel"], dir, []) {
    Ok(out) => {
      let t = trim_str(out)
      if t.length() > 0 {
        host_realpath(t)
      } else {
        host_realpath(dir)
      }
    }
    Err(_) => host_realpath(dir)
  }
}

///|
/// A directory is a built Lake root when it holds `lakefile.toml` or
/// `lakefile.lean` AND a `.lake/` build directory.
fn is_built_lake_root(dir : String) -> Bool {
  let has_toml = @fs.is_file(dir + "/lakefile.toml") catch { _ => false }
  let has_lean = @fs.is_file(dir + "/lakefile.lean") catch { _ => false }
  let has_dot_lake = @fs.is_dir(dir + "/.lake") catch { _ => false }
  (has_toml || has_lean) && has_dot_lake
}

///|
/// Walk ancestors of `start_dir` (inclusive) up to `bound` (inclusive) and return
/// the nearest built Lake root, plus every directory searched. The bound is
/// enforced before any probe: a `start_dir` outside `bound` is never probed.
fn find_lake_root(
  start_dir : String,
  bound : String,
) -> (String?, Array[String]) {
  let searched : Array[String] = []
  let inside = bound == "/" ||
    start_dir == bound ||
    start_dir.has_prefix(bound + "/")
  if !inside {
    return (None, searched)
  }
  let mut cur = start_dir
  for _ in 0..<256 {
    searched.push(cur)
    if is_built_lake_root(cur) {
      return (Some(cur), searched)
    }
    if cur == bound || cur == "/" || cur == "." {
      break
    }
    cur = path_dirname(cur)
  }
  (None, searched)
}

///|
/// argv used to resolve a Lake root's `LEAN_PATH`. Inherited `LEAN_PATH` is
/// removed first so the answer depends only on the Lake project, never on the
/// caller's environment.
fn lake_env_lean_path_argv() -> Array[String] {
  ["env", "-u", "LEAN_PATH", "lake", "env", "printenv", "LEAN_PATH"]
}

///|
/// Outcome of Lake workspace discovery for pinned `lean-import` files.
priv struct LakeDiscovery {
  root : String // "" when no usable built Lake root was found
  lean_path : String
  searched : Array[String]
}

///|
/// Resolve the single Lake root for ALL pinned `lean-import` files: each file's
/// directory is walked up to `bound`. Files with no root are fine; two files
/// that resolve to different roots fail (the audit uses one workspace).
/// Returns `(root, searched)` with root "" when none was found.
fn select_lake_root(
  lean_files : Map[String, String],
  bound : String,
) -> Result[(String, Array[String]), String] {
  let searched : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  let mut lake_ws = ""
  let mut lake_ws_src = ""
  let mut conflict = ""
  lean_files.each(fn(_mname, abs_src) {
    let (hit, dirs) = find_lake_root(
      host_realpath(path_dirname(abs_src)),
      bound,
    )
    for d in dirs {
      if !seen.contains(d) {
        seen[d] = true
        searched.push(d)
      }
    }
    match hit {
      Some(r) =>
        if lake_ws == "" {
          lake_ws = r
          lake_ws_src = abs_src
        } else if r != lake_ws && conflict == "" {
          conflict = "conflicting Lake roots: " +
            lake_ws +
            " (for " +
            lake_ws_src +
            ") and " +
            r +
            " (for " +
            abs_src +
            "); the audit uses one Lake workspace"
        }
      None => ()
    }
  })
  if conflict != "" {
    return Err(conflict)
  }
  Ok((lake_ws, searched))
}

///|
/// Resolve a Lake workspace `LEAN_PATH` for the root chosen by `select_lake_root`.
fn discover_lake_workspace(
  lean_files : Map[String, String],
  bound : String,
) -> Result[LakeDiscovery, String] {
  let (lake_ws, searched) = match select_lake_root(lean_files, bound) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if lake_ws == "" {
    return Ok({ root: "", lean_path: "", searched, })
  }
  match run_tool_strict(lake_env_lean_path_argv(), lake_ws, []) {
    Ok(out) => {
      let lp = trim_str(out)
      if lp.length() > 0 {
        Ok({ root: lake_ws, lean_path: lp, searched, })
      } else {
        Ok({ root: "", lean_path: "", searched, })
      }
    }
    Err(_) => Ok({ root: "", lean_path: "", searched, })
  }
}

///|
/// Receipt line naming the Lake root used and the digests of its lock and toolchain.
fn lake_root_receipt_line(root : String) -> String {
  let digest = fn(p : String) -> String {
    match sha256_file_hex(root + "/" + p) {
      Ok(h) => h
      Err(_) => "absent"
    }
  }
  "LAKE-ROOT " +
  root +
  " lake-manifest.json sha256=" +
  digest("lake-manifest.json") +
  " lean-toolchain sha256=" +
  digest("lean-toolchain")
}

///|
/// Append an actionable hint when Lean cannot find a module directory.
fn lean_missing_dir_hint(err : String, disc : LakeDiscovery) -> String {
  if !err.contains("No directory '") {
    return err
  }
  let roots = if disc.searched.is_empty() {
    "(none)"
  } else {
    join_sep(disc.searched, ", ")
  }
  let used = if disc.root == "" {
    "no built Lake root found"
  } else {
    "Lake root used: " + disc.root
  }
  err +
  "\nhint: " +
  used +
  "; searched: " +
  roots +
  ". Add a built Lake project (lakefile.toml or lakefile.lean plus .lake/, e.g. run lake build) at or above the imported Lean file."
}

///|
/// Execute real Lean 4.36.0 elaboration (`-DwarningAsError=true`), ordinary
/// `MarsAudit.lean --ordinary` verification, independent Veil proof verification
/// + non-vacuity witness observation, and implementation-proof lane receipt &
/// non-upgradable lattice verification!
/// Returns `Ok((audited_row_ids, audit_log))` or `Err(error_message)`.
///|
fn lean_failed_row_ids(
  res : @checker.CheckResult,
  msg : String,
) -> Array[String] {
  let out : Array[String] = []
  for rb in res.resolved_blocks {
    if rb.block.kind != "statement" && rb.block.kind != "requirement" {
      continue
    }
    let mut has_binding = false
    for f in rb.block.fields {
      if f.key == "proof" {
        has_binding = true
      }
    }
    if !has_binding {
      continue
    }
    if msg.contains("MARS " + rb.qualified_id + ":") ||
      msg.contains("MARS " + rb.block.id + ":") {
      if !out.contains(rb.qualified_id) {
        out.push(rb.qualified_id)
      }
    }
  }
  out
}

///|
fn encode_lean_failed_rows(ids : Array[String], msg : String) -> String {
  if ids.is_empty() {
    msg
  } else {
    "MARS-FAILED-ROWS:" + join_sep(ids, ",") + "\n" + msg
  }
}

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

  // Determine whether ordinary Lean elaboration is required (exclude veil and impl-proof rows)
  let mut has_ordinary = false
  for rb in res.resolved_blocks {
    let b = rb.block
    if b.kind == "statement" || b.kind == "assumption" || b.kind == "policy" {
      let mut stmt_is_impl = false
      for f in b.fields {
        if f.key == "proof" &&
          f.raw_args.length() > 0 &&
          @checker.is_impl_proof_lane(f.raw_args[0]) {
          stmt_is_impl = true
        }
      }
      if !stmt_is_impl {
        has_ordinary = true
        break
      }
    }
    if b.kind == "requirement" {
      let mut is_veil = false
      let mut is_impl = false
      let mut has_formal_part = false
      for f in b.fields {
        if f.key == "proof" && f.raw_args.length() > 0 {
          if f.raw_args[0] == "veil" {
            is_veil = true
          } else if @checker.is_impl_proof_lane(f.raw_args[0]) {
            is_impl = true
          }
        }
        if f.key == "THE" || f.key == "subject" || f.key == "WHERE" {
          has_formal_part = true
        }
      }
      if !is_veil && !is_impl && has_formal_part {
        has_ordinary = true
        break
      }
    }
  }

  // Collect Veil bindings AND implementation-proof lane bindings
  let veil_groups : Map[String, Array[(String, String, String)]] = Map([])
  let veil_group_order : Array[String] = []
  let impl_rows : Array[
    (@checker.ResolvedBlock, String, String, String, String, String),
  ] = []
  let rblock_map : Map[String, @checker.ResolvedBlock] = Map([])
  for rb in res.resolved_blocks {
    rblock_map[rb.qualified_id] = rb
    if rb.block.kind == "requirement" || rb.block.kind == "statement" {
      let mut decl_status = ""
      for f in rb.block.fields {
        if f.key == "status" && f.raw_args.length() > 0 {
          decl_status = f.raw_args[0]
        }
      }
      for f in rb.block.fields {
        if rb.block.kind == "requirement" &&
          f.key == "proof" &&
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
        } else if f.key == "proof" &&
          f.raw_args.length() >= 6 &&
          @checker.is_impl_proof_lane(f.raw_args[0]) &&
          f.raw_args[2] == "artifact" &&
          f.raw_args[4] == "sha256" {
          impl_rows.push(
            (
              rb,
              f.raw_args[0],
              impl_strip_delims(f.raw_args[1]),
              impl_strip_delims(f.raw_args[3]),
              impl_strip_delims(f.raw_args[5]),
              decl_status,
            ),
          )
        }
      }
    }
  }

  let needs_lean_auditor = has_ordinary ||
    (full_audit && !veil_group_order.is_empty())
  let needs_impl_audit = (full_audit || ordinary_audit) && !impl_rows.is_empty()
  if !needs_lean_auditor && !needs_impl_audit {
    return Ok(([], ""))
  }
  let auditor_path = if needs_lean_auditor || needs_impl_audit {
    match find_mars_audit_lean(mars_file) {
      Some(p) => p
      None =>
        if needs_lean_auditor {
          return Err(
            "MarsAudit.lean is missing (set MARS_AUDIT or run within repository)",
          )
        } else {
          ""
        }
    }
  } else {
    ""
  }

  // Collect all pinned `lean-import` files across root + imported modules
  let lean_files : Map[String, String] = Map([]) // mod_name -> abs_src_path
  let lean_pins : Map[String, String] = Map([]) // abs_src_path -> sha256
  let lean_mod_names : Array[String] = []
  let all_mod_dirs : Array[(String, Array[@syntax.Directive])] = [
    ("", res.doc.directives),
  ]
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
      "lean", "+leanprover/lean4:v4.36.0", "-DwarningAsError=true", "--root", work,
    ]
    let mut lean_path = work
    let mut lake_ws_dir = ""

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
                "lake", "env", "lean", "-DwarningAsError=true", "--root", work,
              ]
              // NOTE (council F2b): this Veil-model branch still appends the
              // ambient LEAN_PATH after `work`; the ordinary audit path below
              // never does. Left unchanged on purpose; see docs/MARS.md.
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

    // If pinned lean-import files live inside a Lake workspace (e.g., spec/),
    // prepend `work` BEFORE the Lake workspace LEAN_PATH so staged SHA-256-pinned modules
    // always take precedence while transitive Lake dependencies resolve cleanly.
    // The Lake root is the nearest built Lake project at or above each pinned
    // import, bounded at the .mars file's repo root (git toplevel, else its dir).
    // Discovery clears inherited LEAN_PATH; ambient LEAN_PATH is never used here.
    let lake_disc : LakeDiscovery = if cwd == work {
      match
        discover_lake_workspace(
          lean_files,
          lake_search_bound(host_realpath(path_dirname(mars_file))),
        ) {
        Ok(d) => d
        Err(e) => {
          host_rm_rf(work)
          return Err(e)
        }
      }
    } else {
      { root: "", lean_path: "", searched: [], }
    }
    if lake_disc.root != "" {
      lake_ws_dir = lake_disc.root
      lean_path = work + ":" + lake_disc.lean_path
      logs.push(lake_root_receipt_line(lake_disc.root))
    }

    let all_src_files : Map[String, String] = Map([])
    let path_to_alias : Map[String, String] = Map([])
    lean_files.each(fn(k, v) {
      all_src_files[k] = v
      path_to_alias[v] = k
    })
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
          let actual_sha = @crypto.bytes_to_hex_string(
            @crypto.sha256(raw_bytes),
          )
          if actual_sha != expected_sha {
            return Err(
              "Pinned Lean source changed during compilation: " + src_path,
            )
          }
        }
        None => ()
      }
      let dst_lean = work + "/" + module_to_rel_path(mname, ".lean")
      let dst_olean = work + "/" + module_to_rel_path(mname, ".olean")
      ignore(host_mkdir_p(path_dirname(dst_lean)))
      let src_dir = path_dirname(src_path)
      let raw_text = bytes_to_string_lossy(raw_bytes)
      // If an import in this Lean file targets a sibling `.lean` file that is
      // already pinned under a MARS `lean-import` alias (e.g., `ecdsa_algebra_proofs.lean`
      // pinned as `EcdsaAlgebraProofs`), rewrite the staged import to the pinned alias so
      // Lean never imports the same declarations twice under two module names!
      let rewrite_map : Map[String, String] = Map([])
      for dep in extract_lean_import_deps(raw_text) {
        if !all_src_files.contains(dep) {
          let sibling_lean = src_dir + "/" + module_to_rel_path(dep, ".lean")
          if (@fs.is_file(sibling_lean) catch { _ => false }) {
            let sib_real = host_realpath(sibling_lean)
            match path_to_alias.get(sib_real) {
              Some(alias_mod) =>
                if alias_mod != dep {
                  rewrite_map[dep] = alias_mod
                }
              None => ()
            }
          }
        }
      }
      if rewrite_map.is_empty() {
        @fs.write_bytes_to_file(dst_lean, raw_bytes) catch {
          _ => return Err("Failed to stage Lean file: " + mname)
        }
      } else {
        let out_lines : Array[String] = []
        for raw_line in split_lines_lf(raw_text) {
          let trimmed = trim_str(raw_line)
          let mut replaced = raw_line
          if trimmed.has_prefix("import ") {
            let dep_tok = trim_str(trimmed[7:].to_owned())
            match rewrite_map.get(dep_tok) {
              Some(alias_mod) => replaced = "import " + alias_mod
              None => ()
            }
          } else if trimmed.has_prefix("public import ") {
            let dep_tok = trim_str(trimmed[14:].to_owned())
            match rewrite_map.get(dep_tok) {
              Some(alias_mod) => replaced = "public import " + alias_mod
              None => ()
            }
          }
          out_lines.push(replaced)
        }
        @fs.write_string_to_file(dst_lean, join_sep(out_lines, "\n") + "\n") catch {
          _ => return Err("Failed to stage rewritten Lean file: " + mname)
        }
      }
      for raw_dep in extract_lean_import_deps(raw_text) {
        let dep = rewrite_map.get(raw_dep).unwrap_or(raw_dep)
        if all_src_files.contains(dep) {
          match compile_lean_mod(dep) {
            Err(e) => return Err(e)
            Ok(_) => ()
          }
        } else {
          // Stage transitive sibling Lean dependencies from the same workspace
          // when not already satisfied by a prebuilt Lake workspace `.olean`.
          let prebuilt_in_lake = lake_ws_dir != "" &&
            (@fs.is_file(
              lake_ws_dir +
              "/.lake/build/lib/lean/" +
              module_to_rel_path(dep, ".olean"),
            ) catch {
              _ => false
            })
          if !prebuilt_in_lake {
            let sibling_lean = src_dir + "/" + module_to_rel_path(dep, ".lean")
            if (@fs.is_file(sibling_lean) catch { _ => false }) {
              all_src_files[dep] = host_realpath(sibling_lean)
              match compile_lean_mod(dep) {
                Err(e) => return Err(e)
                Ok(_) => ()
              }
            }
          }
        }
      }
      let cmd = lean_cmd.copy()
      cmd.push("-o")
      cmd.push(dst_olean)
      cmd.push(dst_lean)
      match run_tool_strict(cmd, cwd, [("LEAN_PATH", lean_path)]) {
        Err(e) => return Err(lean_missing_dir_hint(e, lake_disc))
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
    let mut step_out = match
      run_tool_strict(gen_cmd, cwd, [("LEAN_PATH", lean_path)]) {
      Ok(s) => s
      Err(e) => {
        host_rm_rf(work)
        return Err(
          encode_lean_failed_rows(
            lean_failed_row_ids(res, e),
            lean_missing_dir_hint(e, lake_disc),
          ),
        )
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
      step_out = match
        run_tool_strict(audit_cmd, cwd, [("LEAN_PATH", lean_path)]) {
        Ok(s) => s
        Err(e) => {
          host_rm_rf(work)
          return Err(
            encode_lean_failed_rows(
              lean_failed_row_ids(res, e),
              lean_missing_dir_hint(e, lake_disc),
            ),
          )
        }
      }
      if full_audit {
        for r in bound_top_rows {
          audited.push(r)
        }
        // Role-level entries (witness, drop, sanity) that the ordinary audit
        // checked: manifest entries `"row":"<role>","status":"bound"`.
        for chunk_view in manifest_json.split("\"row\":\"") {
          let chunk = chunk_view.to_owned()
          match chunk.split_once("\"") {
            Some((row_id, rest)) =>
              if rest.contains("\"status\":\"bound\"") &&
                !audited.contains(row_id.to_owned()) {
                audited.push(row_id.to_owned())
              }
            None => ()
          }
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
      let confirmed = match
        verify_veil_group(
          qdir,
          qrb.block,
          entries,
          res,
          auditor_path,
          lean_pins,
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

  // 3. Implementation-proof lane receipt, disk-hash, witness/drop & non-upgradable lattice audit
  if needs_impl_audit {
    let lean_compiled_cache : Map[String, Result[Unit, String]] = Map([])
    for item in impl_rows {
      let rb = item.0
      let lane = item.1
      let decl = item.2
      let art_path = item.3
      let art_sha = item.4
      let decl_status = item.5
      let mdir = mod_dirs.get(rb.prefix).unwrap_or(path_dirname(mars_file))
      match
        impl_verify_single_row(
          mdir, auditor_path, rb, lane, decl, art_path, art_sha, decl_status, lean_compiled_cache,
        ) {
        Ok((level, grant_l3)) =>
          if grant_l3 {
            if full_audit {
              audited.push(rb.qualified_id)
            }
            logs.push(
              "CHECKED-IMPL " +
              rb.qualified_id +
              " lane=" +
              lane +
              " level=" +
              level +
              " target=" +
              decl,
            )
          } else {
            // SMT/BMC lane verified at L2: strictly non-upgradable to L3 (0 L3 proof credit!)
            logs.push(
              "VERIFIED-IMPL-L2 " +
              rb.qualified_id +
              " lane=" +
              lane +
              " level=" +
              level +
              " target=" +
              decl +
              " (SMT capped at L2; non-upgradable to L3)",
            )
          }
        Err(reason) =>
          return Err(
            "implementation-proof audit failed for " +
            rb.qualified_id +
            " (" +
            lane +
            "): " +
            reason,
          )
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
  reason_code : String
  witness_input : String?
  witness_replay_confirmed : Bool
  goals_proved : Int32
  outcomes : Array[@checker.MoonProveGoalOutcome]
}

///|
struct MoonProveWitnessReplay {
  goal_id : String
  task_pretty : String
  witness_input : String?
  replay_reproduced_violation : Bool
}

///|
struct MoonProveRunnerVerdict {
  live_status : String
  reason_code : String
  witness_input : String?
  witness_replay_confirmed : Bool
  goals_proved : Int32
  detail : String
  outcomes : Array[@checker.MoonProveGoalOutcome]
}

///|
fn mp_verdict_priority(v : @checker.EvidenceVerdict) -> Int {
  match v {
    @checker.Counterexample => 7
    @checker.Timeout => 6
    @checker.Failed => 5
    @checker.Disproved => 4
    @checker.Unsupported => 3
    @checker.Unknown => 2
    @checker.Cancelled => 1
    @checker.ToolError => 0
    @checker.Proved | @checker.Passed => -1
  }
}

///|
fn mp_lookup_failure_task_pretty(
  failure_task_pretty_by_goal : Map[String, String],
  goal_id : String,
  symbol : String,
) -> String {
  match failure_task_pretty_by_goal.get(goal_id) {
    Some(tp) if tp.length() > 0 => return tp
    _ => ()
  }
  let parent_id = match goal_id.split_once(".") {
    Some((p, _)) => p.to_owned()
    None => goal_id
  }
  let mut best_len = -1
  let mut best_tp = ""
  failure_task_pretty_by_goal.each(fn(k, tp) {
    if k.length() == 0 || tp.length() == 0 {
      return
    }
    let matched = goal_id.has_prefix(k + ".") ||
      k.has_suffix("." + goal_id) ||
      (parent_id.length() > 0 &&
        (k == parent_id || k.has_suffix("." + parent_id)))
    if matched && k.length() > best_len {
      best_len = k.length()
      best_tp = tp
    }
  })
  if best_tp.length() > 0 {
    return best_tp
  }
  if symbol.length() > 0 {
    match failure_task_pretty_by_goal.get(symbol + "'vc") {
      Some(tp) if tp.length() > 0 => return tp
      _ => ()
    }
  }
  ""
}

///|
fn mp_is_goal_id_char(code : Int) -> Bool {
  (code >= 48 && code <= 57) || // 0-9
  (code >= 65 && code <= 90) || // A-Z
  (code >= 97 && code <= 122) || // a-z
  code == 95 || // _
  code == 39 || // '
  code == 46 // .
}

///|
fn mp_line_mentions_exact_goal_id(line : String, goal_id : String) -> Bool {
  let glen = goal_id.length()
  let llen = line.length()
  if glen == 0 || glen > llen {
    return false
  }
  let mut i = 0
  while i + glen <= llen {
    if line[i:i + glen].to_owned() == goal_id {
      let left_ok = i == 0 || !mp_is_goal_id_char(line[i - 1].to_int())
      let right_ok = i + glen == llen ||
        !mp_is_goal_id_char(line[i + glen].to_int())
      if left_ok && right_ok {
        return true
      }
    }
    i = i + 1
  }
  false
}

///|
fn mp_is_ws_char(code : Int) -> Bool {
  code == 32 || code == 9 || code == 13
}

///|
/// Split a single diagnostic piece at repeated word-bounded `goal <id>` headers
/// so concatenated multi-goal single-line diagnostics are attributed per goal.
fn mp_split_on_goal_headers(piece : String) -> Array[String] {
  let n = piece.length()
  let starts : Array[Int] = []
  let mut i = 0
  while i + 5 <= n {
    let left_ok = i == 0 || !mp_is_goal_id_char(piece[i - 1].to_int())
    if left_ok {
      let kw = piece[i:i + 4].to_owned().to_lower()
      if kw == "goal" && mp_is_ws_char(piece[i + 4].to_int()) {
        let mut j = i + 4
        while j < n && mp_is_ws_char(piece[j].to_int()) {
          j = j + 1
        }
        if j < n && mp_is_goal_id_char(piece[j].to_int()) {
          starts.push(i)
          i = j
          continue
        }
      }
    }
    i = i + 1
  }
  if starts.length() <= 1 {
    return [piece]
  }
  let out : Array[String] = []
  for k = 0; k < starts.length(); k = k + 1 {
    let seg_start = if k == 0 { 0 } else { starts[k] }
    let seg_end = if k + 1 < starts.length() { starts[k + 1] } else { n }
    let seg = piece[seg_start:seg_end].to_owned().trim().to_owned()
    if seg.length() > 0 {
      out.push(seg)
    }
  }
  out
}

///|
/// Split raw diagnostic text into per-goal diagnostic segments on newlines,
/// record separators (`|`, `;`), and repeated `goal <id>` headers (`W1-04`).
fn mp_split_diag_segments(raw_log : String) -> Array[String] {
  let segments : Array[String] = []
  for line_v in raw_log.split("\n") {
    let line = line_v.to_owned()
    let n = line.length()
    let mut start = 0
    for i = 0; i <= n; i = i + 1 {
      let is_sep = i == n ||
        line[i].to_int() == 124 || // '|'
        line[i].to_int() == 59 // ';'
      if is_sep {
        let piece = line[start:i].to_owned().trim().to_owned()
        if piece.length() > 0 {
          for seg in mp_split_on_goal_headers(piece) {
            if seg.length() > 0 {
              segments.push(seg)
            }
          }
        }
        start = i + 1
      }
    }
  }
  segments
}

///|
/// Return `true` iff `seg` mentions any distinct goal identifier other than
/// `goal_id` (either another known goal ID from the receipt or any distinct
/// `'vc` goal token in `seg`). Such unsplittable multi-goal segments are
/// ambiguous and MUST be discarded (`W1-04`, `Q02-56`).
fn mp_segment_mentions_other_goal(
  seg : String,
  goal_id : String,
  known_goal_ids : Array[String],
) -> Bool {
  for other in known_goal_ids {
    if other.length() > 0 &&
      other != goal_id &&
      mp_line_mentions_exact_goal_id(seg, other) {
      return true
    }
  }
  let n = seg.length()
  let mut i = 0
  while i < n {
    if mp_is_goal_id_char(seg[i].to_int()) {
      let start = i
      while i < n && mp_is_goal_id_char(seg[i].to_int()) {
        i = i + 1
      }
      let mut tok_end = i
      while tok_end > start && seg[tok_end - 1].to_int() == 46 {
        tok_end = tok_end - 1
      }
      if tok_end > start {
        let tok = seg[start:tok_end].to_owned()
        if tok.contains("'vc") && tok != goal_id {
          return true
        }
      }
    } else {
      i = i + 1
    }
  }
  false
}

///|
/// Extract a single unambiguous per-goal diagnostic segment from `raw_log` that
/// uniquely belongs to `goal_id` (mentions `goal_id` at token boundaries and
/// mentions NO other goal ID) AND names `in_bounds`. Splits multi-record lines
/// on `|`, `;`, and repeated `goal <id>` headers, and discards ambiguous
/// multi-goal segments (`W1-04`, `Q02-56`).
fn mp_extract_goal_tied_diag_line(
  raw_log : String,
  goal_id : String,
  known_goal_ids? : Array[String] = [],
) -> String {
  if raw_log.length() == 0 || goal_id.length() == 0 {
    return ""
  }
  for seg in mp_split_diag_segments(raw_log) {
    if seg.contains("in_bounds") &&
      mp_line_mentions_exact_goal_id(seg, goal_id) &&
      !mp_segment_mentions_other_goal(seg, goal_id, known_goal_ids) {
      return seg
    }
  }
  ""
}

///|
fn mp_default_witness_replay(
  goal_id : String,
  symbol : String,
  raw_log : String,
  failure_task_pretty_by_goal : Map[String, String],
  known_goal_ids? : Array[String] = [],
) -> MoonProveWitnessReplay {
  let json_tp = mp_lookup_failure_task_pretty(
    failure_task_pretty_by_goal, goal_id, symbol,
  )
  let task_pretty = if json_tp.length() > 0 {
    json_tp
  } else if goal_id.contains("in_bounds") {
    goal_id
  } else {
    mp_extract_goal_tied_diag_line(
      raw_log,
      goal_id,
      known_goal_ids~,
    )
  }
  {
    goal_id,
    task_pretty,
    witness_input: None,
    replay_reproduced_violation: false,
  }
}

///|
fn mp_find_witness_replay(
  replays : Array[MoonProveWitnessReplay],
  goal_id : String,
  symbol : String,
  raw_log : String,
  failure_task_pretty_by_goal : Map[String, String],
  known_goal_ids? : Array[String] = [],
) -> MoonProveWitnessReplay {
  for r in replays {
    if r.goal_id == goal_id {
      return r
    }
  }
  mp_default_witness_replay(
    goal_id,
    symbol,
    raw_log,
    failure_task_pretty_by_goal,
    known_goal_ids~,
  )
}

///|
/// Convert a live `moon prove` receipt + exit code + optional replay evidence
/// into a gate-conformant runner verdict strictly via
/// `@checker.classify_moon_prove_goal_output` and
/// `@checker.validate_moon_prove_runner_outcome` (`Q02-55`, `Q02-56`).
fn convert_moon_prove_runner_outcome(
  live_out : LiveProofReceiptOutput,
  pol : @receipts.ProofGatePolicy,
  sym_opt : String,
  witness_replays? : Array[MoonProveWitnessReplay] = [],
) -> MoonProveRunnerVerdict {
  let vres = @receipts.validate_proof_receipt(live_out.receipt, pol)
  let matching_goals : Array[@receipts.GoalVerdictRecord] = []
  let all_goal_ids : Array[String] = []
  for g in live_out.receipt.goals {
    all_goal_ids.push(g.goal_id)
    if sym_opt == "" || g.symbol == sym_opt {
      matching_goals.push(g)
    }
  }
  let outcomes : Array[@checker.MoonProveGoalOutcome] = []
  let conformance_errs : Array[String] = []
  // Q14-28: Detect pinned `moon prove` Bool-lowering type errors or empty
  // prover exits without goals BEFORE falling back to `failed`, governed
  // directly by `@proofs.classify_bool_lowering_verdict_code`.
  let diag_buf = StringBuilder()
  diag_buf.write_string(live_out.raw_log)
  match live_out.failure_task_pretty_by_goal.get("__harness_error__") {
    Some(hm) => {
      diag_buf.write_char('\n')
      diag_buf.write_string(hm)
    }
    None => ()
  }
  let combined_diag = diag_buf.to_string()
  let is_bool_lowering = @checker.is_moon_prove_bool_lowering_error(combined_diag)
  let empty_exit_without_goals = matching_goals.is_empty() &&
    (live_out.prove_exit_code != 0 || !vres.ok)
  if is_bool_lowering || empty_exit_without_goals {
    let target_goal_id = if sym_opt != "" {
      sym_opt + "'vc"
    } else {
      live_out.receipt.package_name + "'vc"
    }
    let bl_outcome = @checker.classify_moon_prove_bool_lowering_outcome(
      target_goal_id,
      combined_diag,
      empty_exit_without_goals,
      @checker.Failed,
    )
    let _ = match
      @checker.validate_moon_prove_runner_outcome(bl_outcome, combined_diag) {
      Ok(_) => ()
      Err(err_msg) => conformance_errs.push(err_msg)
    }
    let bl_outcomes : Array[@checker.MoonProveGoalOutcome] = [bl_outcome]
    let detail_prefix = if bl_outcome.reason_code != "" {
      "reason_code=" + bl_outcome.reason_code + "; "
    } else {
      ""
    }
    return {
      live_status: bl_outcome.verdict.to_wire_string(),
      reason_code: bl_outcome.reason_code,
      witness_input: None,
      witness_replay_confirmed: false,
      goals_proved: 0,
      detail: detail_prefix + trim_str(combined_diag),
      outcomes: bl_outcomes,
    }
  }

  for g in matching_goals {
    let replay = mp_find_witness_replay(
      witness_replays,
      g.goal_id,
      g.symbol,
      live_out.raw_log,
      live_out.failure_task_pretty_by_goal,
      known_goal_ids=all_goal_ids,
    )
    let raw_outcome = @checker.classify_moon_prove_goal_output(
      g.goal_id,
      g.verdict.to_wire_string(),
      replay.task_pretty,
      replay.witness_input,
      replay.replay_reproduced_violation,
    )
    let checked_outcome = match
      @checker.validate_moon_prove_runner_outcome(
        raw_outcome,
        replay.task_pretty,
      ) {
      Ok(_) => raw_outcome
      Err(err_msg) => {
        conformance_errs.push(err_msg)
        {
          goal_id: g.goal_id,
          verdict: @checker.Failed,
          reason_code: "runner-conformance-error",
          witness_input: None,
          witness_replay_confirmed: false,
        }
      }
    }
    outcomes.push(checked_outcome)
  }

  if vres.ok && live_out.prove_exit_code == 0 && conformance_errs.is_empty() {
    let mut all_proved = true
    for o in outcomes {
      if o.verdict != @checker.Proved {
        all_proved = false
        break
      }
    }
    if all_proved {
      return {
        live_status: "proved",
        reason_code: "",
        witness_input: None,
        witness_replay_confirmed: false,
        goals_proved: vres.proved_goal_count,
        detail: "",
        outcomes,
      }
    }
  }

  let mut has_winner = false
  let mut win_verdict : @checker.EvidenceVerdict = @checker.Failed
  let mut win_reason = ""
  let mut win_witness : String? = None
  let mut win_replay_confirmed = false
  for o in outcomes {
    if o.verdict == @checker.Proved || o.verdict == @checker.Passed {
      continue
    }
    let prio = mp_verdict_priority(o.verdict)
    let cur_prio = if has_winner { mp_verdict_priority(win_verdict) } else { -2 }
    if !has_winner ||
      prio > cur_prio ||
      (prio == cur_prio && win_reason == "" && o.reason_code != "") {
      has_winner = true
      win_verdict = o.verdict
      win_reason = o.reason_code
      win_witness = o.witness_input
      win_replay_confirmed = o.witness_replay_confirmed
    }
  }
  let base_det = if !conformance_errs.is_empty() {
    join_sep(conformance_errs, "; ")
  } else if vres.rejections.length() > 0 {
    pr_rejection_code_str(vres.rejections[0].code) +
    ": " +
    vres.rejections[0].message
  } else {
    trim_str(live_out.raw_log)
  }
  let det = if win_reason != "" {
    if base_det != "" {
      "reason_code=" + win_reason + "; " + base_det
    } else {
      "reason_code=" + win_reason
    }
  } else {
    base_det
  }
  {
    live_status: win_verdict.to_wire_string(),
    reason_code: win_reason,
    witness_input: win_witness,
    witness_replay_confirmed: win_replay_confirmed,
    goals_proved: vres.proved_goal_count,
    detail: det,
    outcomes,
  }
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
  let items : Array[
    (@checker.ResolvedBlock, String, String, String, @syntax.Span),
  ] = []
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
  let lang_by_prefix : Map[String, String] = Map([("", res.doc.lang_version)])
  for im in res.imported_modules {
    lang_by_prefix[im.prefix] = im.doc.lang_version
  }
  let receipt_cache : Map[String, Result[LiveProofReceiptOutput, String]] = Map([],
  )
  let policy_cache : Map[String, Result[DerivedPolicyOutput, String]] = Map([])
  for item in items {
    let rb = item.0
    let decl_status = item.1
    let target = item.2
    let mp_prelude = item.3
    let sp = item.4
    let mod11 = lang_by_prefix.get(rb.prefix) == Some("1.1")
    if (!mod11 && (decl_status == "" || target == "")) ||
      (mod11 && target == "") {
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
          "x-moonprove.target '" +
          target +
          "' does not exist at '" +
          abs_target +
          "'",
          rb.qualified_id,
          "Point x-moonprove.target to an existing MoonBit package or file::symbol.",
        ),
      )
      continue
    }
    if sym_opt.length() > 0 && is_f {
      let src_txt = @fs.read_file_to_string(abs_target) catch { _ => "" }
      match @checker.verify_source_symbol_in_file(rel_path, src_txt, sym_opt) {
        Matched(_) => ()
        NotFound => {
          errs.push(
            make_cli_error(
              sp.file,
              sp.line,
              sp.col,
              "MARS-E057",
              "x-moonprove.target symbol '" +
              sym_opt +
              "' not found as a declaration in '" +
              rel_path +
              "'",
              rb.qualified_id,
              "Verify the symbol name in x-moonprove.target matches an actual MoonBit declaration.",
            ),
          )
          continue
        }
        Ambiguous(cands) => {
          errs.push(
            make_cli_error(
              sp.file,
              sp.line,
              sp.col,
              "MARS-E057",
              "x-moonprove.target symbol '" +
              sym_opt +
              "' is ambiguous in '" +
              rel_path +
              "' (matches: " +
              join_sep(cands, ", ") +
              ")",
              rb.qualified_id,
              "Disambiguate using a qualified `Type::method` symbol name.",
            ),
          )
          continue
        }
      }
    }
    let pkg_dir = host_realpath(
      if is_f {
        path_dirname(abs_target)
      } else {
        abs_target
      },
    )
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
    let runner_verdict : MoonProveRunnerVerdict = match (prod_res, derived_res) {
      (Err(e), _) => {
        let g_id = if sym_opt != "" { sym_opt + "'vc" } else { target }
        let bl = @checker.classify_moon_prove_bool_lowering_outcome(
          g_id, e, false, @checker.ToolError,
        )
        {
          live_status: bl.verdict.to_wire_string(),
          reason_code: bl.reason_code,
          witness_input: None,
          witness_replay_confirmed: false,
          goals_proved: 0,
          detail: e,
          outcomes: if bl.reason_code != "" { [bl] } else { [] },
        }
      }
      (Ok(live_out), Err(e)) => {
        let combined = live_out.raw_log +
          "\n" +
          live_out.failure_task_pretty_by_goal
            .get("__harness_error__")
            .unwrap_or("") +
          "\n" +
          e
        let g_id = if sym_opt != "" { sym_opt + "'vc" } else { target }
        let bl = @checker.classify_moon_prove_bool_lowering_outcome(
          g_id, combined, false, @checker.ToolError,
        )
        {
          live_status: bl.verdict.to_wire_string(),
          reason_code: bl.reason_code,
          witness_input: None,
          witness_replay_confirmed: false,
          goals_proved: 0,
          detail: if bl.reason_code != "" {
            "reason_code=" + bl.reason_code + "; " + trim_str(combined)
          } else {
            e
          },
          outcomes: if bl.reason_code != "" { [bl] } else { [] },
        }
      }
      (Ok(live_out), Ok(derived)) => {
        let req_syms = derived.policy.required_symbols.copy()
        if sym_opt.length() > 0 {
          let mut has_sym = false
          for s in req_syms {
            if s == sym_opt {
              has_sym = true
            }
          }
          if !has_sym {
            req_syms.push(sym_opt)
          }
        }
        let pol : @receipts.ProofGatePolicy = {
          ..derived.policy,
          required_symbols: req_syms,
        }
        convert_moon_prove_runner_outcome(live_out, pol, sym_opt)
      }
    }
    let live_status = runner_verdict.live_status
    let goals = runner_verdict.goals_proved
    let detail = runner_verdict.detail
    reports.push({
      row_id: rb.qualified_id,
      target,
      pkg_rel: if rel_pkg == "" {
        "."
      } else {
        rel_pkg
      },
      declared_status: decl_status,
      live_status,
      reason_code: runner_verdict.reason_code,
      witness_input: runner_verdict.witness_input,
      witness_replay_confirmed: runner_verdict.witness_replay_confirmed,
      goals_proved: goals,
      outcomes: runner_verdict.outcomes,
    })
    if mod11 && live_status != "proved" {
      errs.push(
        make_cli_error(
          sp.file,
          sp.line,
          sp.col,
          "MARS-E083",
          "computed x-moonprove verdict for '" +
          target +
          "' is '" +
          live_status +
          "'; the row is failed, not owed" +
          (if detail.length() > 0 { " — " + detail } else { "" }),
          rb.qualified_id,
          "fix the prover target so a fresh run reports proved",
        ),
      )
    }
    if !mod11 && decl_status != live_status {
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
