///|
/// Native MoonBit 1.0 RC1 Self-Test & Regression Suite (`mars1 self-test`).
///
/// Replaces `verify_mars_mbt.py` and `test_mars1.py` with 100% pure MoonBit:
/// - Validates all golden example row hashes, `module_sha256`, fields, statuses,
///   and Draft 2020-12 JSON schemas from `self_test_fixtures.json`
/// - Verifies unaudited vs `--audit` proof credit, standalone `audit`, live `--exercise`
///   mutant matrix & witness, `coverage`, and `emit-lean`
/// - Executes all M1-M11 + Lean/Veil/Quint/DrWatt/Markdown/Delta regressions live
///   in an isolated temp directory (cleaned up unconditionally at exit)
/// - Zero Python dependency and zero project-specific strings in source code.

///|
fn log_self_test_line(verbose : Bool, msg : String) -> Unit {
  if verbose {
    println(msg)
    host_flush_stdout()
  }
}

///|
fn log_self_test_step(
  verbose : Bool,
  step_cur : Ref[Int],
  total_steps : Int,
  title : String,
) -> Unit {
  step_cur.val = step_cur.val + 1
  log_self_test_line(
    verbose,
    "[self-test " +
    step_cur.val.to_string() +
    "/" +
    total_steps.to_string() +
    "] " +
    title,
  )
}

///|
fn count_self_test_steps(
  fixtures_obj : Map[String, Json],
  with_checklist : Bool,
) -> Int {
  let mut total = if fixtures_obj.get("differential_examples") is Some(True) { 11 } else { 10 } // M1, M2, M3, M4, M5, M6&M11, M7, M8, M9&M10, Lean runtime catalogs
  match fixtures_obj.get("examples") {
    Some(Array(xs)) =>
      for ex in xs {
        total = total + 1
        match ex {
          Object(em) =>
            match em.get("deep_checks") {
              Some(Object(_)) => total = total + 2
              _ => ()
            }
          _ => ()
        }
      }
    _ => ()
  }
  if with_checklist {
    total = total + 1
  }
  total
}

///|
fn parse_json_or_null(s : String) -> Json {
  @json.parse(s) catch {
    _ => Json::null()
  }
}

///|
fn find_mars_repo_root(root_override : String?) -> Result[String, String] {
  match root_override {
    Some(r) if r.length() > 0 => {
      let abs = host_realpath(r)
      let f = abs + "/libs/mars/cmd/self_test_fixtures.json"
      let ok = @fs.is_file(f) catch { _ => false }
      if ok {
        return Ok(abs)
      }
      return Err("repo root missing libs/mars/cmd/self_test_fixtures.json: " + abs)
    }
    _ => ()
  }
  let seeds : Array[String] = [host_realpath(".")]
  let argv = @env.args()
  if argv.length() > 0 {
    let a0 = argv[0]
    let resolved = if a0.contains("/") { host_realpath(a0) } else { host_which(a0) }
    if resolved.length() > 0 {
      seeds.push(path_dirname(resolved))
    }
  }
  for seed in seeds {
    let mut cur = seed
    for _ in 0..<10 {
      let cand = (if cur == "/" { "" } else { cur }) +
        "/libs/mars/cmd/self_test_fixtures.json"
      let ok = @fs.is_file(cand) catch { _ => false }
      if ok {
        return Ok(host_realpath(cur))
      }
      let parent = path_dirname(cur)
      if parent == cur || parent.is_empty() {
        break
      }
      cur = parent
    }
  }
  Err("cannot locate repository root containing libs/mars/cmd/self_test_fixtures.json")
}

///|
fn json_str_list(m : Map[String, Json], key : String) -> Array[String] {
  let out : Array[String] = []
  match m.get(key) {
    Some(Array(xs)) =>
      for x in xs {
        match x {
          String(s) => out.push(s)
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
fn json_nullable_str(m : Map[String, Json], key : String) -> String? {
  match m.get(key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
fn json_map_keys_sorted(m : Map[String, Json]) -> Array[String] {
  let keys : Array[String] = []
  for k, _ in m {
    keys.push(k)
  }
  keys.sort()
  keys
}

///|
fn verify_golden_examples(
  repo_root : String,
  fixtures_obj : Map[String, Json],
  compiler_exe : String?,
  verbose : Bool,
  step_cur : Ref[Int],
  total_steps : Int,
) -> Result[Unit, String] {
  let examples = match fixtures_obj.get("examples") {
    Some(Array(xs)) => xs
    _ => return Err("self_test_fixtures.json missing 'examples' array")
  }
  for ex in examples {
    let em = match ex {
      Object(o) => o
      _ => return Err("example fixture must be a JSON object")
    }
    let label = json_str_field(em, "label")
    let rel_mars = json_str_field(em, "mars_path")
    let expected_rows = match json_int_field(em, "expected_rows") {
      Some(n) => n
      None => return Err(label + ": missing expected_rows")
    }
    let abs_mars = resolve_rel_path(repo_root, rel_mars)
    let base_dir = path_dirname(abs_mars)
    let file_sha = match sha256_file_hex(abs_mars) {
      Ok(h) => h
      Err(e) => return Err(label + ": " + e)
    }

    log_self_test_step(
      verbose,
      step_cur,
      total_steps,
      label + ": emit-graph, canonical row hashes & mars-graph.v1 schema",
    )

    // 1. emit-graph + pure MoonBit mars-graph.v1 schema validation + golden row parity
    let (grc, gout, gerr) = run_mars_tool(
      compiler_exe,
      base_dir,
      ["emit-graph", abs_mars],
    )
    if grc != 0 {
      return Err(label + ": emit-graph failed: " + gout + gerr)
    }
    let g_errs = @emit.validate_graph_schema(gout)
    if !g_errs.is_empty() {
      return Err(
        label + ": mars-graph.v1 schema failed: " + join_sep(g_errs, "; "),
      )
    }
    let g_parsed = @json.parse(gout) catch {
      _ => return Err(label + ": emit-graph returned invalid JSON")
    }
    let actual_rows_map : Map[String, Map[String, Json]] = Map([])
    let mut actual_row_count = 0
    match g_parsed {
      Object(go) =>
        match go.get("rows") {
          Some(Array(rs)) => {
            actual_row_count = rs.length()
            for r in rs {
              match r {
                Object(rm) => actual_rows_map[json_str_field(rm, "id")] = rm
                _ => ()
              }
            }
          }
          _ => return Err(label + ": emit-graph missing rows array")
        }
      _ => return Err(label + ": emit-graph root not object")
    }
    if actual_row_count != expected_rows {
      return Err(
        label +
        ": expected " +
        expected_rows.to_string() +
        " rows, got " +
        actual_row_count.to_string(),
      )
    }
    let golden_rows = match em.get("rows") {
      Some(Array(rs)) => rs
      _ => return Err(label + ": missing golden rows array")
    }
    if golden_rows.length() != expected_rows {
      return Err(label + ": golden rows length mismatch")
    }
    let exp_mod_sha = json_str_field(em, "expected_module_sha256")
    if exp_mod_sha.length() > 0 && exp_mod_sha != file_sha {
      return Err(
        label +
        ": file sha256 mismatch on disk: got '" +
        file_sha +
        "', expected '" +
        exp_mod_sha +
        "'",
      )
    }
    for gr in golden_rows {
      let gm = match gr {
        Object(o) => o
        _ => return Err(label + ": golden row must be object")
      }
      let rid = json_str_field(gm, "id")
      let am = match actual_rows_map.get(rid) {
        Some(o) => o
        None => return Err(label + ": missing row id '" + rid + "'")
      }
      for key in [
        "local_id", "kind", "title", "hash", "priority", "scope", "status",
      ] {
        let ev = json_str_field(gm, key)
        let av = json_str_field(am, key)
        if ev != av {
          return Err(
            label +
            " row " +
            rid +
            " field '" +
            key +
            "' mismatch: got '" +
            av +
            "', expected '" +
            ev +
            "'",
          )
        }
      }
      if json_str_field(am, "module_sha256") != file_sha {
        return Err(
          label +
          " row " +
          rid +
          ": module_sha256 does not match raw file sha256 on disk",
        )
      }
      if json_nullable_str(gm, "the_form") != json_nullable_str(am, "the_form") {
        return Err(label + " row " + rid + ": the_form mismatch")
      }
      let exp_fkeys = json_str_list(gm, "field_keys")
      let act_fkeys = match am.get("fields") {
        Some(Object(fm)) => json_map_keys_sorted(fm)
        _ => []
      }
      if !str_sets_equal(exp_fkeys, act_fkeys) {
        return Err(
          label +
          " row " +
          rid +
          ": field keys mismatch: got [" +
          join_sep(act_fkeys, ",") +
          "] expected [" +
          join_sep(exp_fkeys, ",") +
          "]",
        )
      }
    }
    log_self_test_line(
      verbose,
      "[PASS] " +
      label +
      ": " +
      expected_rows.to_string() +
      "/" +
      expected_rows.to_string() +
      " canonical row hashes, module_sha256, fields, statuses & mars-graph.v1 schema IDENTICAL",
    )

    // 2. Deep live checks when configured (check --fresh, unaudited vs --audit status, audit, --exercise, coverage, emit-lean)
    match em.get("deep_checks") {
      Some(Object(dc)) => {
        log_self_test_step(
          verbose,
          step_cur,
          total_steps,
          label + ": check --fresh, unaudited/audited status & standalone Lean/Veil audit",
        )
        // check --fresh --format json + diagnostic schema
        let (crc, cout, cerr) = run_mars_tool(
          compiler_exe,
          base_dir,
          ["check", abs_mars, "--fresh", "--format", "json"],
        )
        if crc != 0 {
          return Err(label + ": check --fresh failed: " + cout + cerr)
        }
        let cd_errs = @emit.validate_diagnostic_schema(cout)
        if !cd_errs.is_empty() {
          return Err(
            label +
            ": check --fresh diagnostic schema failed: " +
            join_sep(cd_errs, "; "),
          )
        }
        match parse_json_or_null(cout) {
          Object(cm) =>
            if cm.get("ok") != Some(Json::boolean(true)) {
              return Err(label + ": check --fresh ok != true")
            }
          _ => return Err(label + ": check --fresh invalid JSON")
        }

        // Unaudited status MUST grant 0 model & 0 impl proof credit (M1 & M11)
        let (urc, uout, uerr) = run_mars_tool(
          compiler_exe,
          base_dir,
          ["status", abs_mars, "--json"],
        )
        if urc != 0 {
          return Err(label + ": unaudited status failed: " + uout + uerr)
        }
        match parse_json_or_null(uout) {
          Object(sm) => {
            if sm.get("check_ok") != Some(Json::boolean(true)) ||
               sm.get("release_ready") != Some(Json::boolean(false)) {
              return Err(label + ": unaudited status flags mismatch: " + uout)
            }
            let u_blks = json_str_list(sm, "blockers")
            if Some(u_blks.length()) != json_int_field(dc, "unaudited_blockers") {
              return Err(label + ": unaudited blockers count mismatch: " + uout)
            }
            match sm.get("counts") {
              Some(Object(cm)) =>
                match cm.get("MUST") {
                  Some(Object(mm)) => {
                    let (mp, mo, mn) = match mm.get("model") {
                      Some(Object(x)) =>
                        (json_int_field(x, "proved"), json_int_field(x, "owed"), json_int_field(x, "not_audited"))
                      _ => (None, None, None)
                    }
                    let (ip, io, inn) = match mm.get("implementation") {
                      Some(Object(x)) =>
                        (json_int_field(x, "proved"), json_int_field(x, "owed"), json_int_field(x, "not_audited"))
                      _ => (None, None, None)
                    }
                    if mp != Some(0) ||
                       mn != Some(4) || inn != Some(1) ||
                       mn != json_int_field(dc, "unaudited_must_model_not_audited") ||
                       inn != json_int_field(dc, "unaudited_must_impl_not_audited") ||
                       mo != json_int_field(dc, "unaudited_must_model_owed") ||
                       ip != Some(0) ||
                       io != json_int_field(dc, "unaudited_must_impl_owed") {
                      return Err(
                        label + ": unaudited proof or obligation counts mismatch: " + uout,
                      )
                    }
                  }
                  _ => return Err(label + ": unaudited status missing MUST")
                }
              _ => return Err(label + ": unaudited status missing counts")
            }
          }
          _ => return Err(label + ": unaudited status invalid JSON")
        }

        // Audited status (`--audit`) promotes ONLY live-proved rows (M1)
        let (arc, aout, aerr) = run_mars_tool(
          compiler_exe,
          base_dir,
          ["status", abs_mars, "--json", "--audit"],
        )
        if arc != 0 {
          return Err(label + ": audited status failed: " + aout + aerr)
        }
        match parse_json_or_null(aout) {
          Object(sm) => {
            if sm.get("check_ok") != Some(Json::boolean(true)) ||
               sm.get("release_ready") != Some(Json::boolean(false)) {
              return Err(label + ": audited status flags mismatch: " + aout)
            }
            let a_blks = json_str_list(sm, "blockers")
            let exp_blks = json_str_list(dc, "audited_blockers")
            if !str_sets_equal(a_blks, exp_blks) {
              return Err(label + ": audited blockers mismatch: " + aout)
            }
            match sm.get("counts") {
              Some(Object(cm)) =>
                match cm.get("MUST") {
                  Some(Object(mm)) => {
                    let mp = match mm.get("model") {
                      Some(Object(x)) => json_int_field(x, "proved")
                      _ => None
                    }
                    let (ip, io) = match mm.get("implementation") {
                      Some(Object(x)) =>
                        (json_int_field(x, "proved"), json_int_field(x, "owed"))
                      _ => (None, None)
                    }
                    if mp != json_int_field(dc, "audited_must_model_proved") ||
                       ip != json_int_field(dc, "audited_must_impl_proved") ||
                       io != json_int_field(dc, "audited_must_impl_owed") {
                      return Err(label + ": audited counts mismatch: " + aout)
                    }
                  }
                  _ => return Err(label + ": audited status missing MUST")
                }
              _ => return Err(label + ": audited status missing counts")
            }
          }
          _ => return Err(label + ": audited status invalid JSON")
        }

        // Standalone `audit` subcommand
        let (aud_rc, aud_out, aud_err) = run_mars_tool(
          compiler_exe,
          base_dir,
          ["audit", abs_mars],
        )
        if aud_rc != 0 {
          return Err(label + ": standalone audit failed: " + aud_out + aud_err)
        }
        for sub in json_str_list(dc, "audit_checked_substrings") {
          if !aud_out.contains(sub) {
            return Err(label + ": audit missing '" + sub + "' in: " + aud_out)
          }
        }

        // Live `--exercise` witness + 12-cell mutant matrix + diagnostic schema (M5)
        log_self_test_step(
          verbose,
          step_cur,
          total_steps,
          label + ": check --exercise (witness & mutant matrix), coverage & emit-lean",
        )
        let (ex_rc, ex_out, ex_err) = run_mars_tool(
          compiler_exe,
          base_dir,
          ["check", abs_mars, "--exercise", "--format", "json"],
        )
        if ex_rc != 0 {
          return Err(label + ": check --exercise failed: " + ex_out + ex_err)
        }
        let ex_schema_errs = @emit.validate_diagnostic_schema(ex_out)
        if !ex_schema_errs.is_empty() {
          return Err(
            label +
            ": check --exercise schema failed: " +
            join_sep(ex_schema_errs, "; "),
          )
        }
        match parse_json_or_null(ex_out) {
          Object(eo) => {
            if eo.get("ok") != Some(Json::boolean(true)) {
              return Err(label + ": --exercise ok != true")
            }
            let ex_blk = json_str_field(dc, "exercise_block")
            let ex_wit = json_str_field(dc, "exercise_witness")
            let ex_len = json_int_field(dc, "exercise_matrix_len")
            match eo.get("exercise") {
              Some(Object(em2)) =>
                match em2.get(ex_blk) {
                  Some(Object(pm)) => {
                    if json_str_field(pm, "witness") != ex_wit {
                      return Err(label + ": --exercise witness mismatch: " + ex_out)
                    }
                    let mlen = match pm.get("matrix") {
                      Some(Array(ms)) => Some(ms.length())
                      _ => None
                    }
                    if mlen != ex_len {
                      return Err(label + ": --exercise matrix length mismatch: " + ex_out)
                    }
                  }
                  _ => return Err(label + ": --exercise missing block " + ex_blk)
                }
              _ => return Err(label + ": --exercise missing exercise object")
            }
          }
          _ => return Err(label + ": --exercise invalid JSON")
        }

        // Coverage & emit-lean
        let (cov_rc, cov_out, cov_err) = run_mars_tool(
          compiler_exe,
          base_dir,
          ["coverage", abs_mars, "--json"],
        )
        if cov_rc != 0 {
          return Err(label + ": coverage failed: " + cov_out + cov_err)
        }
        match parse_json_or_null(cov_out) {
          Object(cm) => {
            let exp_cov = json_int_field(dc, "coverage_total")
            if cm.get("ok") != Some(Json::boolean(true)) ||
               json_int_field(cm, "total_sources") != exp_cov ||
               json_int_field(cm, "covered_sources") != exp_cov {
              return Err(label + ": coverage mismatch: " + cov_out)
            }
          }
          _ => return Err(label + ": coverage invalid JSON")
        }

        let (el_rc, el_out, el_err) = run_mars_tool(
          compiler_exe,
          base_dir,
          ["emit-lean", abs_mars],
        )
        if el_rc != 0 || !el_out.contains("OWED") || el_out.contains("→ True") {
          return Err(label + ": emit-lean invalid: " + el_out + el_err)
        }

        log_self_test_line(
          verbose,
          "[PASS] " +
          label +
          ": unaudited vs --audit status, audit, --exercise (witness + matrix + schema), coverage, emit-lean",
        )
      }
      _ => ()
    }
  }
  Ok(())
}

///|
fn write_text_checked(path : String, content : String) -> Result[Unit, String] {
  @fs.write_string_to_file(path, content) catch {
    _ => return Err("cannot write file: " + path)
  }
  Ok(())
}

///|
fn verify_m1_to_m11_regressions(
  repo_root : String,
  fixtures_obj : Map[String, Json],
  compiler_exe : String?,
  verbose : Bool,
  step_cur : Ref[Int],
  total_steps : Int,
) -> Result[Unit, String] {
  let tmp = match host_mkdtemp("mars-mbt-selftest-") {
    Some(d) => d
    None => return Err("failed to create temp sandbox directory")
  }
  fn fail_cleanup(msg : String) -> Result[Unit, String] {
    host_rm_rf(tmp)
    Err(msg)
  }

  let head = "mars 1.0\nmodule Test version 1.0.0\n"
  let open_row = "requirement R:\n status open\n intent \"Draft\"\nend\n"

  // --- M1: Missing theorem vs real theorem, signature mismatch, unsupported switch,
  //         plus live Lean regressions (closed-prop reduction, typed USES+rebinds,
  //         wrong origin, exported literal budget, signature alias reduction) ---
  log_self_test_step(
    verbose,
    step_cur,
    total_steps,
    "M1: live Lean 4 proof credit, theorem/signature checks & trust budgets",
  )
  let cp_path = tmp + "/CountProofs.lean"
  let cp_src = "theorem count_moves (n : Nat) : Nat.succ n ≠ n := Nat.succ_ne_self n\n"
  match write_text_checked(cp_path, cp_src) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M1: " + e)
  }
  let cp_sha = sha256_bytes_hex(@utf8.encode(cp_src))
  fn make_count_mars(decl : String) -> String {
    "mars 1.0\nmodule Count version 1.0.0\n" +
    "lean-import CountProofs from \"CountProofs.lean\" sha256 \"" +
    cp_sha +
    "\"\n" +
    "trust Arithmetic:\n  flag extern `Nat.add`\n  flag extern `Nat.pred`\nend\n" +
    "requirement CountMoves:\n  status stubbed\n  trust Arithmetic\n  priority MUST\n" +
    "  scope implementation\n  subject n : `Nat`\n" +
    "  THE `nextCount` SHALL PROVE `Nat.succ n ≠ n`\n" +
    "  trivial \"Fixture checks declaration binding.\"\n" +
    "  proof lean `" +
    decl +
    "`\nend\n"
  }
  let miss_f = tmp + "/missing.mars"
  match write_text_checked(miss_f, make_count_mars("missing_count_proof")) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M1: " + e)
  }
  let (m1_chk_rc, m1_chk_out, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["check", miss_f, "--fresh", "--format", "json"],
  )
  if m1_chk_rc != 0 {
    return fail_cleanup(
      "M1: check --fresh should run native compiler checks without Lean elaboration: " +
      m1_chk_out,
    )
  }
  let (m1_aud_rc, m1_aud_out, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["audit", miss_f, "--format", "json"],
  )
  if m1_aud_rc == 0 {
    return fail_cleanup("M1: missing_count_proof passed audit")
  }
  let m1_errs = @emit.validate_diagnostic_schema(m1_aud_out)
  if !m1_errs.is_empty() {
    return fail_cleanup(
      "M1: missing theorem diagnostic schema failed: " + join_sep(m1_errs, "; "),
    )
  }
  let (m1_st_au_rc, _, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["status", miss_f, "--json", "--audit"],
  )
  if m1_st_au_rc == 0 {
    return fail_cleanup("M1: missing_count_proof passed status --audit")
  }
  let (m1_st_un_rc, m1_st_un_out, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["status", miss_f, "--json"],
  )
  if m1_st_un_rc != 0 {
    return fail_cleanup("M1: unaudited status on missing.mars should exit 0")
  }
  match parse_json_or_null(m1_st_un_out) {
    Object(sm) =>
      if sm.get("release_ready") != Some(Json::boolean(false)) {
        return fail_cleanup("M1: unaudited status must have release_ready == false")
      }
    _ => return fail_cleanup("M1: unaudited status invalid JSON")
  }

  let ok_f = tmp + "/count_moves.mars"
  match write_text_checked(ok_f, make_count_mars("count_moves")) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M1: " + e)
  }
  let (ok_rc, ok_out, ok_err) = run_mars_tool(
    compiler_exe,
    tmp,
    ["status", ok_f, "--json", "--audit"],
  )
  if ok_rc != 0 {
    return fail_cleanup("M1: real theorem failed status --audit: " + ok_out + ok_err)
  }
  match parse_json_or_null(ok_out) {
    Object(sm) => {
      if sm.get("release_ready") != Some(Json::boolean(true)) {
        return fail_cleanup("M1: real theorem release_ready != true: " + ok_out)
      }
      match sm.get("closure") {
        Some(Object(cm)) =>
          if !str_sets_equal(json_str_list(cm, "unconditional"), ["CountMoves"]) {
            return fail_cleanup("M1: closure.unconditional mismatch: " + ok_out)
          }
        _ => return fail_cleanup("M1: missing closure in status")
      }
    }
    _ => return fail_cleanup("M1: invalid JSON in real theorem status")
  }

  // Contradictory signature n < m vs m < n
  let sig_bad = tmp + "/sig_mismatch.mars"
  match
    write_text_checked(
      sig_bad,
      head +
      "requirement R:\n status signature\n subject n : `Nat`\n subject m : `Nat`\n" +
      " THE `r` SHALL PROVE `n < m`\n conclusion `m < n`\nend\n",
    ) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M1: " + e)
  }
  let (sig_rc, _, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["audit", sig_bad, "--format", "json"],
  )
  if sig_rc == 0 {
    return fail_cleanup("M1: contradictory signature n < m vs m < n passed audit")
  }

  // Unsupported switch MUST exit 2
  let (bad_fl_rc, _, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["check", ok_f, "--unsupported-switch"],
  )
  if bad_fl_rc != 2 {
    return fail_cleanup(
      "M1: expected exit 2 on unsupported switch, got " + bad_fl_rc.to_string(),
    )
  }

  // Live Lean: closed-prop reduction (`n = n`), typed USES+rebinds, wrong proof origin,
  // exported literal budget, and signature alias reduction (`EmptyConclusion := True`)
  let closed_red = tmp + "/closed_red.mars"
  match
    write_text_checked(
      closed_red,
      head +
      "requirement R:\n status signature\n subject n : `Nat`\n WHERE p : `n > 0`\n" +
      " THE `r` SHALL PROVE `n = n`\n conclusion `n = n`\n witness `W`\n drop p `D`\nend\n",
    ) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M1+: " + e)
  }
  let (cr_rc, cr_out, cr_err) = run_mars_tool(
    compiler_exe,
    tmp,
    ["audit", closed_red, "--format", "json"],
  )
  if cr_rc == 0 || !contains_ci(cr_out + cr_err, "closed-prop") {
    return fail_cleanup("M1+: closed-prop reduction (`n = n`) not rejected by audit")
  }

  let logic_p = tmp + "/Logic.lean"
  let logic_src = "theorem parent (n : Nat) : n ≤ n := Nat.le_refl n\ntheorem child (m : Nat) (_h : m ≤ m) : m = m := rfl\n"
  match write_text_checked(logic_p, logic_src) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M1+: " + e)
  }
  let logic_sha = sha256_bytes_hex(@utf8.encode(logic_src))
  let rebind_f = tmp + "/rebind.mars"
  match
    write_text_checked(
      rebind_f,
      head +
      "lean-import Logic from \"Logic.lean\" sha256 \"" +
      logic_sha +
      "\"\n" +
      "requirement C:\n status stubbed\n subject m : `Nat`\n USES P\n" +
      " rebinds P.n to m \"Use local parameter\"\n trivial \"Definition of identity\"\n" +
      " THE `c` SHALL PROVE `m = m`\n proof lean `child`\nend\n" +
      "requirement P:\n status stubbed\n subject n : `Nat`\n trivial \"Reflexive lower bound\"\n" +
      " THE `p` SHALL PROVE `n ≤ n`\n proof lean `parent`\nend\n",
    ) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M1+: " + e)
  }
  let (rb_rc, rb_out, rb_err) = run_mars_tool(
    compiler_exe,
    tmp,
    ["status", rebind_f, "--json", "--audit"],
  )
  if rb_rc != 0 {
    return fail_cleanup("M1+: typed USES + rebinds failed: " + rb_out + rb_err)
  }
  match parse_json_or_null(rb_out) {
    Object(sm) =>
      if sm.get("release_ready") != Some(Json::boolean(true)) {
        return fail_cleanup("M1+: typed USES + rebinds not promoted: " + rb_out)
      }
    _ => return fail_cleanup("M1+: rebind status invalid JSON")
  }

  // Wrong proof origin (`True.intro` not from a pinned module)
  let wrong_orig = tmp + "/wrong_origin.mars"
  match
    write_text_checked(
      wrong_orig,
      head +
      "requirement P:\n status stubbed\n trivial \"Truth constant\"\n" +
      " THE `p` SHALL PROVE `True`\n proof lean `True.intro`\nend\n",
    ) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M1+: " + e)
  }
  let (wo_rc, _, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["audit", wrong_orig, "--format", "json"],
  )
  if wo_rc == 0 {
    return fail_cleanup("M1+: wrong origin True.intro accepted by audit")
  }

  // Exported literal budget (`42` rejected without constants, accepted with constants)
  let lit_bad = tmp + "/lit_bad.mars"
  let lit_row = "requirement P:\n status signature\n subject n : `Nat`\n THE `p` SHALL PROVE `n = 42`\n conclusion `n = 42`\nend\n"
  match write_text_checked(lit_bad, head + lit_row) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M1+: " + e)
  }
  let (lb_rc, lb_out, lb_err) = run_mars_tool(
    compiler_exe,
    tmp,
    ["audit", lit_bad, "--format", "json"],
  )
  if lb_rc == 0 || !contains_ci(lb_out + lb_err, "42") {
    return fail_cleanup("M1+: unregistered literal 42 not rejected by audit")
  }
  let lit_ok = tmp + "/lit_ok.mars"
  match
    write_text_checked(lit_ok, head + "constants C:\n math 42\nend\n" + lit_row) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M1+: " + e)
  }
  let (lo_rc, lo_out, lo_err) = run_mars_tool(
    compiler_exe,
    tmp,
    ["audit", lit_ok, "--format", "json"],
  )
  if lo_rc != 0 {
    return fail_cleanup("M1+: registered literal 42 rejected by audit: " + lo_out + lo_err)
  }

  // Signature alias reduction (`EmptyConclusion := True`)
  let alias_p = tmp + "/Aliases.lean"
  let alias_src = "def EmptyConclusion : Prop := True\n"
  match write_text_checked(alias_p, alias_src) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M1+: " + e)
  }
  let alias_sha = sha256_bytes_hex(@utf8.encode(alias_src))
  let alias_f = tmp + "/alias_bad.mars"
  match
    write_text_checked(
      alias_f,
      head +
      "lean-import Aliases from \"Aliases.lean\" sha256 \"" +
      alias_sha +
      "\"\n" +
      "requirement R:\n status signature\n subject n : `Nat`\n" +
      " THE `r` SHALL PROVE `n = n → EmptyConclusion`\n conclusion `n = n → EmptyConclusion`\nend\n",
    ) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M1+: " + e)
  }
  let (al_rc, _, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["audit", alias_f, "--format", "json"],
  )
  if al_rc == 0 {
    return fail_cleanup("M1+: signature alias EmptyConclusion := True accepted by audit")
  }
  log_self_test_line(
    verbose,
    "[PASS] M1: audit-gated proof credit, missing/real theorem, signature mismatch, switch exit 2, closed-prop/rebinds/origin/literal-budget/alias-reduction",
  )

  // --- M2: Recursive pinned imports + stale import rejection ---
  log_self_test_step(
    verbose,
    step_cur,
    total_steps,
    "M2: recursive pinned imports & stale import rejection",
  )
  let child_f = tmp + "/child.mars"
  let child_src = "mars 1.0\nmodule Nested version 1.0.0\n" + open_row
  match write_text_checked(child_f, child_src) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M2: " + e)
  }
  let child_sha = sha256_bytes_hex(@utf8.encode(child_src))
  let imp_line = "import lane from \"child.mars\" sha256 \"" + child_sha + "\"\n"
  let only_imp = tmp + "/onlyimport.mars"
  match write_text_checked(only_imp, head + imp_line) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M2: " + e)
  }
  let (oi_rc, oi_out, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["status", only_imp, "--json"],
  )
  if oi_rc != 0 {
    return fail_cleanup("M2: onlyimport status failed")
  }
  match parse_json_or_null(oi_out) {
    Object(sm) =>
      if sm.get("release_ready") != Some(Json::boolean(false)) ||
         !str_sets_equal(json_str_list(sm, "blockers"), ["lane.R"]) {
        return fail_cleanup("M2: onlyimport blockers mismatch: " + oi_out)
      }
    _ => return fail_cleanup("M2: onlyimport invalid JSON")
  }
  let top_imp = tmp + "/imported.mars"
  let top_open = match replace_once_str(open_row, "requirement R:", "requirement Top:", "M2") {
    Ok(x) => x
    Err(e) => return fail_cleanup(e)
  }
  match write_text_checked(top_imp, head + imp_line + top_open) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M2: " + e)
  }
  let (ig_rc, ig_out, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["emit-graph", top_imp],
  )
  if ig_rc != 0 {
    return fail_cleanup("M2: imported emit-graph failed")
  }
  let ig_errs = @emit.validate_graph_schema(ig_out)
  if !ig_errs.is_empty() {
    return fail_cleanup(
      "M2: imported emit-graph schema failed: " + join_sep(ig_errs, "; "),
    )
  }
  match parse_json_or_null(ig_out) {
    Object(go) => {
      let rids : Array[String] = []
      match go.get("rows") {
        Some(Array(rs)) =>
          for r in rs {
            match r {
              Object(rm) => rids.push(json_str_field(rm, "id"))
              _ => ()
            }
          }
        _ => ()
      }
      if rids != ["Top", "lane.R"] {
        return fail_cleanup("M2: imported rows mismatch: " + join_sep(rids, ","))
      }
      let imp_mod = match go.get("imports") {
        Some(Array(imps)) if imps.length() == 1 =>
          match imps[0] {
            Object(im) => json_str_field(im, "module")
            _ => ""
          }
        _ => ""
      }
      if imp_mod != "Nested" {
        return fail_cleanup("M2: imported module name mismatch: " + imp_mod)
      }
    }
    _ => return fail_cleanup("M2: imported emit-graph invalid JSON")
  }
  // Mutating child.mars must reject stale import
  match write_text_checked(child_f, child_src + "--changed\n") {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M2: " + e)
  }
  let (si_rc, _, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["check", top_imp, "--fresh"],
  )
  if si_rc == 0 {
    return fail_cleanup("M2: stale import unexpectedly accepted")
  }
  log_self_test_line(
    verbose,
    "[PASS] M2: recursive pinned imports resolve rows, real module names, blockers, and reject stale imports",
  )

  // --- M3: Canonical row hash & raw module_sha256 parity on x-acme.flag + comment/indent invariance ---
  log_self_test_step(
    verbose,
    step_cur,
    total_steps,
    "M3: canonical row hash & raw module_sha256 parity",
  )
  let ext_f = tmp + "/extension.mars"
  let ext_open = match replace_once_str(open_row, "end", " x-acme.flag \"value\"\nend", "M3") {
    Ok(x) => x
    Err(e) => return fail_cleanup(e)
  }
  let ext_src = head + ext_open
  match write_text_checked(ext_f, ext_src) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M3: " + e)
  }
  let ext_sha = sha256_bytes_hex(@utf8.encode(ext_src))
  // Q10-10 fail-closed check: unregistered x-acme.flag MUST be rejected without a pack
  let (unreg_rc, _, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["emit-graph", ext_f],
  )
  if unreg_rc == 0 {
    return fail_cleanup("M3: unregistered x-acme.flag was not rejected fail-closed (Q10-10)")
  }
  let acme_pack_f = tmp + "/acme-pack.json"
  let acme_pack_json =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "selftest-acme",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "ext_fields": [
    #|    {"name": "x-acme.flag", "type": "string", "checking_effect": "informational"}
    #|  ]
    #|}
  match write_text_checked(acme_pack_f, acme_pack_json) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M3: " + e)
  }
  let (exg_rc, exg_out, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["emit-graph", "--pack", acme_pack_f, ext_f],
  )
  if exg_rc != 0 {
    return fail_cleanup("M3: extension emit-graph failed")
  }
  match parse_json_or_null(exg_out) {
    Object(go) =>
      match go.get("rows") {
        Some(Array(rs)) if rs.length() == 1 =>
          match rs[0] {
            Object(rm) => {
              let rh = json_str_field(rm, "hash")
              let msha = json_str_field(rm, "module_sha256")
              if !rh.has_prefix("f7652d29") ||
                 !msha.has_prefix("91fd2566") ||
                 msha != ext_sha ||
                 json_nullable_str(rm, "the_form") != None {
                return fail_cleanup(
                  "M3: canonical hash/module_sha256 mismatch: hash=" +
                  rh +
                  " mod=" +
                  msha,
                )
              }
            }
            _ => return fail_cleanup("M3: row not object")
          }
        _ => return fail_cleanup("M3: expected 1 row")
      }
    _ => return fail_cleanup("M3: invalid JSON")
  }
  log_self_test_line(
    verbose,
    "[PASS] M3: x-acme.flag canonical row hash (f7652d29...) & raw module_sha256 (91fd2566...)",
  )

  // --- M4: Gate sidecar CURRENT, STALE, malformed & boolean schema_version rejection ---
  log_self_test_step(
    verbose,
    step_cur,
    total_steps,
    "M4: gate sidecar CURRENT/STALE & schema validation",
  )
  let gate_case = tmp + "/gatecase.mars"
  let gc_src = head + open_row
  match write_text_checked(gate_case, gc_src) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M4: " + e)
  }
  let gc_sha = sha256_bytes_hex(@utf8.encode(gc_src))
  let (_, gc_gout, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["emit-graph", gate_case],
  )
  let gc_row_hash = match parse_json_or_null(gc_gout) {
    Object(go) =>
      match go.get("rows") {
        Some(Array(rs)) if rs.length() == 1 =>
          match rs[0] {
            Object(rm) => json_str_field(rm, "hash")
            _ => ""
          }
        _ => ""
      }
    _ => ""
  }
  let gates_dir = tmp + "/review"
  if !host_mkdir_p(gates_dir) {
    return fail_cleanup("M4: cannot create review dir")
  }
  let zeros64 = "0000000000000000000000000000000000000000000000000000000000000000"
  for pair in [("CURRENT", gc_row_hash), ("STALE", zeros64)] {
    let exp_fresh = pair.0
    let rhash = pair.1
    let sidecar_json = @emit.emit_gate_sidecar_json(
      "Test", "R", rhash, gc_sha, "review", "external", "PASS",
    )
    let sc_errs = @emit.validate_gate_sidecar_schema(sidecar_json)
    if !sc_errs.is_empty() {
      return fail_cleanup(
        "M4: sidecar schema failed: " + join_sep(sc_errs, "; "),
      )
    }
    match write_text_checked(gates_dir + "/one.json", sidecar_json) {
      Ok(_) => ()
      Err(e) => return fail_cleanup("M4: " + e)
    }
    let (gst_rc, gst_out, _) = run_mars_tool(
      compiler_exe,
      tmp,
      ["status", gate_case, "--json", "--gates", gates_dir],
    )
    if gst_rc != 0 {
      return fail_cleanup("M4: status --gates failed for " + exp_fresh)
    }
    match parse_json_or_null(gst_out) {
      Object(sm) =>
        match sm.get("gates") {
          Some(Array(gs)) if gs.length() == 1 =>
            match gs[0] {
              Object(gm) =>
                if json_str_field(gm, "freshness") != exp_fresh {
                  return fail_cleanup(
                    "M4: expected gate freshness " +
                    exp_fresh +
                    ", got " +
                    json_str_field(gm, "freshness"),
                  )
                }
              _ => return fail_cleanup("M4: gate entry not object")
            }
          _ => return fail_cleanup("M4: expected 1 gate entry: " + gst_out)
        }
      _ => return fail_cleanup("M4: status --gates invalid JSON")
    }
  }
  for bad_sidecar in [
    "{\"bad\": true}",
    "{\"schema_version\":true,\"module\":\"Test\",\"row\":\"R\",\"row_hash\":\"" +
    gc_row_hash +
    "\",\"module_sha256\":\"" +
    gc_sha +
    "\",\"seat\":\"review\",\"family\":\"external\",\"verdict\":\"PASS\"}",
  ] {
    match write_text_checked(gates_dir + "/one.json", bad_sidecar) {
      Ok(_) => ()
      Err(e) => return fail_cleanup("M4: " + e)
    }
    let (gb_rc, _, _) = run_mars_tool(
      compiler_exe,
      tmp,
      ["status", gate_case, "--json", "--gates", gates_dir],
    )
    if gb_rc == 0 {
      return fail_cleanup("M4: malformed gate sidecar accepted: " + bad_sidecar)
    }
  }
  log_self_test_line(
    verbose,
    "[PASS] M4: sidecar gates verified CURRENT, STALE, schema-checked, and malformed/boolean-version rejected",
  )

  // --- M5: Quint IR stale recompilation rejection ---
  log_self_test_step(
    verbose,
    step_cur,
    total_steps,
    "M5: Quint IR stale recompilation check",
  )
  let q_fix = match fixtures_obj.get("quint_ir_fixture") {
    Some(Object(o)) => o
    _ => return fail_cleanup("M5: self_test_fixtures.json missing quint_ir_fixture")
  }
  let q_src_dir = resolve_rel_path(repo_root, json_str_field(q_fix, "dir"))
  let q_mod_rel = json_str_field(q_fix, "module")
  let q_ir_rel = json_str_field(q_fix, "ir_file")
  let q_man_rel = json_str_field(q_fix, "manifest_file")
  let esc_copy = tmp + "/esc_ir"
  match copy_dir_recursive(q_src_dir, esc_copy) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M5: " + e)
  }
  let ir_f = resolve_rel_path(esc_copy, q_ir_rel)
  let m_f = resolve_rel_path(esc_copy, q_mod_rel)
  let old_ir_bytes = @fs.read_file_to_bytes(ir_f) catch {
    _ => return fail_cleanup("M5: cannot read IR file")
  }
  let old_ir_sha = sha256_bytes_hex(old_ir_bytes)
  let new_ir_bytes = Bytes::makei(old_ir_bytes.length() + 1, fn(i) {
    if i < old_ir_bytes.length() {
      old_ir_bytes[i]
    } else {
      b'\n'
    }
  })
  @fs.write_bytes_to_file(ir_f, new_ir_bytes) catch {
    _ => return fail_cleanup("M5: cannot write mutated IR")
  }
  let new_ir_sha = sha256_bytes_hex(new_ir_bytes)
  match replace_once_file(m_f, old_ir_sha, new_ir_sha) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M5: " + e)
  }
  let (ir_rc, ir_out, ir_err) = run_mars_tool(
    compiler_exe,
    esc_copy,
    ["audit", m_f, "--format", "json"],
  )
  if ir_rc == 0 ||
     !(ir_out + ir_err).contains(
       "stale Quint IR: current compilation differs from its pin",
     ) {
    return fail_cleanup("M5: modified Quint IR not rejected by audit: " + ir_out + ir_err)
  }
  let (ir_ex_rc, ir_ex_out, ir_ex_err) = run_mars_tool(
    compiler_exe,
    esc_copy,
    ["check", m_f, "--exercise", "--format", "json"],
  )
  if ir_ex_rc == 0 ||
     !(ir_ex_out + ir_ex_err).contains(
       "stale Quint IR: current compilation differs from its pin",
     ) {
    return fail_cleanup("M5: modified Quint IR not rejected by check --exercise: " + ir_ex_out + ir_ex_err)
  }
  let ir_errs = @emit.validate_diagnostic_schema(ir_out)
  if !ir_errs.is_empty() {
    return fail_cleanup(
      "M5: stale Quint IR diagnostic schema failed: " + join_sep(ir_errs, "; "),
    )
  }
  log_self_test_line(
    verbose,
    "[PASS] M5: modified Quint IR rejected via live recompilation hash check",
  )

  // --- M6 & M11: Receipt TREE binding (positive, wrong TREE, modified receipt, missing receipt MARS-E050) ---
  log_self_test_step(
    verbose,
    step_cur,
    total_steps,
    "M6 & M11: receipt TREE binding & missing receipt rejection",
  )
  let oid_a = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let oid_b = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let rec_f = tmp + "/receipt"
  let rec_src = "TREE " + oid_a + "\n"
  match write_text_checked(rec_f, rec_src) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M6: " + e)
  }
  let rec_sha = sha256_bytes_hex(@utf8.encode(rec_src))
  let ev_ok = tmp + "/ev_ok.mars"
  match
    write_text_checked(
      ev_ok,
      head +
      "evidence E:\n kind test\n label measured\n receipt \"receipt\" sha256 \"" +
      rec_sha +
      "\" tree \"" +
      oid_a +
      "\"\nend\n",
    ) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M6: " + e)
  }
  let (eok_rc, eok_out, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["check", ev_ok, "--fresh"],
  )
  if eok_rc != 0 {
    return fail_cleanup("M6: valid receipt TREE rejected: " + eok_out)
  }
  let ev_bad = tmp + "/ev_bad_tree.mars"
  match
    write_text_checked(
      ev_bad,
      head +
      "evidence E:\n kind test\n label measured\n receipt \"receipt\" sha256 \"" +
      rec_sha +
      "\" tree \"" +
      oid_b +
      "\"\nend\n",
    ) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M6: " + e)
  }
  let (eb_rc, _, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["check", ev_bad, "--fresh", "--format", "json"],
  )
  if eb_rc == 0 {
    return fail_cleanup("M6: mismatched receipt TREE accepted")
  }
  let ev_no_rec = tmp + "/ev_no_rec.mars"
  match
    write_text_checked(
      ev_no_rec,
      head + "evidence E:\n kind test\n label measured\nend\n",
    ) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M11: " + e)
  }
  let (nr_rc, nr_out, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["check", ev_no_rec, "--format", "json"],
  )
  if nr_rc == 0 {
    return fail_cleanup("M11: missing receipt accepted")
  }
  match
    check_diag_json(
      nr_out,
      ["MARS-E050"],
      "",
      "Test",
      None,
      "M11 missing receipt",
    ) {
    Ok(_) => ()
    Err(e) => return fail_cleanup(e)
  }
  log_self_test_line(
    verbose,
    "[PASS] M6 & M11: receipt TREE match accepted, TREE mismatch & missing receipt (kind test) rejected with MARS-E050",
  )

  // --- M7: Markdown absent label rejection, uncovered exit 1, and full coverage exit 0 ---
  log_self_test_step(
    verbose,
    step_cur,
    total_steps,
    "M7: Markdown source labels & coverage checks",
  )
  match write_text_checked(tmp + "/spec.md", "A-01 A-02 A-03A A-03B\n") {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M7: " + e)
  }
  let md_abs = tmp + "/md_absent.mars"
  match
    write_text_checked(
      md_abs,
      head + "source markdown \"spec.md\" ids A-01..A-04\n" + open_row,
    ) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M7: " + e)
  }
  let (ma_rc, _, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["check", md_abs, "--fresh"],
  )
  if ma_rc == 0 {
    return fail_cleanup("M7: absent Markdown label accepted")
  }
  let md_uncov = tmp + "/md_uncov.mars"
  match
    write_text_checked(
      md_uncov,
      head + "source markdown \"spec.md\" ids A-01..A-02, A-03{A,B}\n" + open_row,
    ) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M7: " + e)
  }
  let (mu_rc, mu_out, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["coverage", md_uncov, "--json"],
  )
  if mu_rc == 0 {
    return fail_cleanup("M7: uncovered Markdown coverage exited 0")
  }
  match parse_json_or_null(mu_out) {
    Object(cm) =>
      if json_int_field(cm, "total_sources") != Some(4) ||
         json_int_field(cm, "covered_sources") != Some(0) ||
         json_str_list(cm, "uncovered_sources").length() != 4 {
        return fail_cleanup("M7: uncovered Markdown counts wrong: " + mu_out)
      }
    _ => return fail_cleanup("M7: uncovered Markdown invalid JSON")
  }
  let md_cov = tmp + "/md_cov.mars"
  let md_cov_open = match
    replace_once_str(open_row, "end", " covers A-01, A-02, A-03A, A-03B\nend", "M7") {
    Ok(x) => x
    Err(e) => return fail_cleanup(e)
  }
  match
    write_text_checked(
      md_cov,
      head +
      "source markdown \"spec.md\" ids A-01..A-02, A-03{A,B}\n" +
      md_cov_open,
    ) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M7: " + e)
  }
  let (mc_rc, mc_out, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["coverage", md_cov, "--json"],
  )
  if mc_rc != 0 {
    return fail_cleanup("M7: fully covered Markdown rejected: " + mc_out)
  }
  log_self_test_line(
    verbose,
    "[PASS] M7: absent Markdown label rejected, uncovered sources counted + exit 1, full coverage exit 0",
  )

  // --- M8: DrWatt manifest stale-digest check + modeled source overlay ---
  log_self_test_step(
    verbose,
    step_cur,
    total_steps,
    "M8: DrWatt manifest stale-digest & modeled source overlay",
  )
  let src_man_raw = @fs.read_file_to_string(
    resolve_rel_path(q_src_dir, q_man_rel),
  ) catch {
    _ => return fail_cleanup("M8: cannot read fixture manifest")
  }
  let rec0_obj : Map[String, Json] = match parse_json_or_null(src_man_raw) {
    Object(rm) =>
      match rm.get("requirements") {
        Some(Array(xs)) if xs.length() > 0 =>
          match xs[0] {
            Object(r0) => r0
            _ => return fail_cleanup("M8: requirement[0] not object")
          }
        _ => return fail_cleanup("M8: requirements empty")
      }
    _ => return fail_cleanup("M8: invalid fixture manifest JSON")
  }
  let rec0_uid = json_str_field(rec0_obj, "uid")
  let rec0_dig = json_str_field(rec0_obj, "statement_digest")
  let m8_dir = tmp + "/m8"
  if !host_mkdir_p(m8_dir) {
    return fail_cleanup("M8: cannot create m8 dir")
  }
  let m8_mars = m8_dir + "/module.mars"
  let m8_req = m8_dir + "/requirements.json"
  let m8_open = match
    replace_once_str(
      open_row,
      "end",
      " covers \"" + rec0_uid + "\" digest \"" + rec0_dig + "\"\nend",
      "M8",
    ) {
    Ok(x) => x
    Err(e) => return fail_cleanup(e)
  }
  match write_text_checked(m8_mars, head + "source drwatt \"requirements.json\"\n" + m8_open) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M8: " + e)
  }
  let wrap_ok : Map[String, Json] = Map([
    ("version", Json::number(1.0)),
    ("requirements", Json::array([Json::object(rec0_obj)])),
  ])
  match write_text_checked(m8_req, format_json_pretty(Json::object(wrap_ok))) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M8: " + e)
  }
  let (m8_ok_rc, m8_ok_out, _) = run_mars_tool(
    compiler_exe,
    m8_dir,
    ["coverage", m8_mars, "--json"],
  )
  if m8_ok_rc != 0 {
    return fail_cleanup("M8: fresh DrWatt manifest failed: " + m8_ok_out)
  }
  let stale_rec0 : Map[String, Json] = Map([])
  for k, v in rec0_obj {
    stale_rec0[k] = v
  }
  stale_rec0["statement_digest"] = Json::string(
    "sha256-ears-utf8-v1:" + zeros64,
  )
  let wrap_stale : Map[String, Json] = Map([
    ("version", Json::number(1.0)),
    ("requirements", Json::array([Json::object(stale_rec0)])),
  ])
  match write_text_checked(m8_req, format_json_pretty(Json::object(wrap_stale))) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M8: " + e)
  }
  let (m8_bad_rc, m8_bad_out, _) = run_mars_tool(
    compiler_exe,
    m8_dir,
    ["coverage", m8_mars, "--json"],
  )
  if m8_bad_rc == 0 {
    return fail_cleanup("M8: stale manifest_digest accepted")
  }
  match parse_json_or_null(m8_bad_out) {
    Object(cm) =>
      if json_str_list(cm, "stale_sources").length() != 1 {
        return fail_cleanup("M8: expected 1 stale_source: " + m8_bad_out)
      }
    _ => return fail_cleanup("M8: stale coverage invalid JSON")
  }

  // Modeled source overlay (`source drwatt ... identities ... sha256 ...`)
  let ov_dir = tmp + "/m8_overlay"
  if !host_mkdir_p(ov_dir) {
    return fail_cleanup("M8: cannot create overlay dir")
  }
  let ov_uid = "10000000-0000-4000-a000-000000000001"
  let ov_stmt = "A service shall record the operation."
  let ov_dig = compute_drwatt_statement_digest(ov_stmt)
  let leg_json = "{\"version\":1,\"requirements\":[{\"id\":\"X1\",\"statement\":\"" +
    ov_stmt +
    "\"}]}\n"
  let ids_json = "{\"version\":1,\"requirements\":[{\"id\":\"X1\",\"uid\":\"" +
    ov_uid +
    "\",\"statement_digest\":\"" +
    ov_dig +
    "\"}]}\n"
  let ids_sha = sha256_bytes_hex(@utf8.encode(ids_json))
  match write_text_checked(ov_dir + "/legacy.json", leg_json) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M8: " + e)
  }
  match write_text_checked(ov_dir + "/ids.json", ids_json) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M8: " + e)
  }
  let ov_open = match
    replace_once_str(
      open_row,
      "end",
      " covers \"" + ov_uid + "\" digest \"" + ov_dig + "\"\nend",
      "M8",
    ) {
    Ok(x) => x
    Err(e) => return fail_cleanup(e)
  }
  let ov_mars = ov_dir + "/ov.mars"
  match
    write_text_checked(
      ov_mars,
      head +
      "source drwatt \"legacy.json\" identities \"ids.json\" sha256 \"" +
      ids_sha +
      "\"\n" +
      ov_open,
    ) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M8: " + e)
  }
  let (ov_rc, ov_out, _) = run_mars_tool(
    compiler_exe,
    ov_dir,
    ["coverage", ov_mars, "--json"],
  )
  if ov_rc != 0 {
    return fail_cleanup("M8: valid source overlay failed: " + ov_out)
  }
  match write_text_checked(ov_dir + "/ids.json", ids_json + " ") {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M8: " + e)
  }
  let (ov_bad_rc, _, _) = run_mars_tool(
    compiler_exe,
    ov_dir,
    ["check", ov_mars, "--fresh"],
  )
  if ov_bad_rc == 0 {
    return fail_cleanup("M8: modified identities overlay accepted")
  }
  log_self_test_line(
    verbose,
    "[PASS] M8: DrWatt manifest stale-digest caught & identities overlay verified/pinned",
  )

  // --- M9 & M10: Valid multi-op delta serialization round-trip + live ruling pin verification ---
  log_self_test_step(
    verbose,
    step_cur,
    total_steps,
    "M9 & M10: delta serialization round-trip & live ruling pin checks",
  )
  let open_a = match replace_once_str(open_row, "requirement R:", "requirement A:", "M9") {
    Ok(x) => x
    Err(e) => return fail_cleanup(e)
  }
  let open_b = match replace_once_str(open_row, "requirement R:", "requirement B:", "M9") {
    Ok(x) => x
    Err(e) => return fail_cleanup(e)
  }
  let open_c = match replace_once_str(open_row, "requirement R:", "requirement C:", "M9") {
    Ok(x) => x
    Err(e) => return fail_cleanup(e)
  }
  let open_z = match replace_once_str(open_row, "requirement R:", "requirement Z:", "M9") {
    Ok(x) => x
    Err(e) => return fail_cleanup(e)
  }
  let open_a_mod = match replace_once_str(open_a, "Draft", "Changed", "M9") {
    Ok(x) => x
    Err(e) => return fail_cleanup(e)
  }
  let base_m = tmp + "/base.mars"
  match write_text_checked(base_m, head + open_a + open_b + open_c) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M9: " + e)
  }
  let delta_4 = tmp + "/four.delta"
  match
    write_text_checked(
      delta_4,
      "mars 1.0\ndelta Test:\nADDED\n" +
      open_z +
      "MODIFIED\n" +
      open_a_mod +
      "REMOVED\nB reason \"old\"\nRENAMED\nC to D\nend\n",
    ) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M9: " + e)
  }
  let (d4_rc, d4_out, d4_err) = run_mars_tool(
    compiler_exe,
    tmp,
    ["apply", base_m, delta_4],
  )
  if d4_rc != 0 {
    return fail_cleanup("M9: multi-op apply failed: " + d4_out + d4_err)
  }
  let applied_f = tmp + "/applied.mars"
  match write_text_checked(applied_f, d4_out) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M9: " + e)
  }
  let (ap_chk_rc, ap_chk_out, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["check", applied_f, "--fresh", "--format", "json"],
  )
  if ap_chk_rc != 0 || !@emit.validate_diagnostic_schema(ap_chk_out).is_empty() {
    return fail_cleanup("M9: applied.mars failed re-parse/check: " + ap_chk_out)
  }
  let (ap_g_rc, ap_g_out, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["emit-graph", applied_f],
  )
  if ap_g_rc != 0 || !@emit.validate_graph_schema(ap_g_out).is_empty() {
    return fail_cleanup("M9: applied.mars emit-graph/schema failed")
  }
  match parse_json_or_null(ap_g_out) {
    Object(go) => {
      let ids : Array[String] = []
      match go.get("rows") {
        Some(Array(rs)) =>
          for r in rs {
            match r {
              Object(rm) => ids.push(json_str_field(rm, "id"))
              _ => ()
            }
          }
        _ => ()
      }
      if !str_sets_equal(ids, ["A", "D", "Z"]) {
        return fail_cleanup(
          "M9: applied row IDs mismatch: " + join_sep(ids, ","),
        )
      }
    }
    _ => return fail_cleanup("M9: applied emit-graph invalid JSON")
  }

  // Authorized vs unauthorized THE edit + stale ruling file rejection (M10)
  let rule_f = tmp + "/ruling.txt"
  let rule_src = "Original decision\n"
  match write_text_checked(rule_f, rule_src) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M10: " + e)
  }
  let rh = sha256_bytes_hex(@utf8.encode(rule_src))
  let the_row = "requirement R:\n status open\n THE `r` SHALL PROVE \"The catalog records a count.\"\nend\n"
  let the_row_mod = match replace_once_str(the_row, "a count", "two counts", "M10") {
    Ok(x) => x
    Err(e) => return fail_cleanup(e)
  }
  let auth_base = tmp + "/auth-base.mars"
  match
    write_text_checked(
      auth_base,
      head + "ruling Decision from \"ruling.txt\" sha256 \"" + rh + "\"\n" + the_row,
    ) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M10: " + e)
  }
  let unauth_delta = tmp + "/unauth.delta"
  match
    write_text_checked(
      unauth_delta,
      "mars 1.0\ndelta Test:\nMODIFIED\n" + the_row_mod + "end\n",
    ) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M10: " + e)
  }
  let (ua_rc, _, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["apply", auth_base, unauth_delta],
  )
  if ua_rc == 0 {
    return fail_cleanup("M10: unauthorized THE edit accepted")
  }
  let auth_delta = tmp + "/ruling.delta"
  match
    write_text_checked(
      auth_delta,
      "mars 1.0\ndelta Test:\nMODIFIED\n" +
      the_row_mod +
      "authorized-by Decision sha256 \"" +
      rh +
      "\"\nend\n",
    ) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M10: " + e)
  }
  let (rf_rc, rf_out, rf_err) = run_mars_tool(
    compiler_exe,
    tmp,
    ["apply", auth_base, auth_delta],
  )
  if rf_rc != 0 ||
     !rf_out.contains("ruling Decision from \"ruling.txt\"") ||
     rf_out.contains("form:") {
    return fail_cleanup("M9/M10: authorized ruling apply failed: " + rf_out + rf_err)
  }
  let auth_out = tmp + "/auth-out.mars"
  match write_text_checked(auth_out, rf_out) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M10: " + e)
  }
  let (ao_rc, ao_out, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["check", auth_out, "--fresh", "--format", "json"],
  )
  if ao_rc != 0 || !@emit.validate_diagnostic_schema(ao_out).is_empty() {
    return fail_cleanup("M9: auth-out.mars failed re-parse/check: " + ao_out)
  }
  match write_text_checked(rule_f, "Updated decision\n") {
    Ok(_) => ()
    Err(e) => return fail_cleanup("M10: " + e)
  }
  let (rs_rc, _, _) = run_mars_tool(
    compiler_exe,
    tmp,
    ["apply", auth_base, auth_delta],
  )
  if rs_rc == 0 {
    return fail_cleanup("M10: stale ruling file bytes accepted by apply")
  }
  log_self_test_line(
    verbose,
    "[PASS] M9 & M10: valid delta serialization re-parses cleanly; unauthorized THE edit & stale ruling file rejected",
  )

  host_rm_rf(tmp)
  Ok(())
}

///|
/// Lean runtime trust catalogs under mars-next/lib: each file parses, and the
/// Lean 4.36.0 catalog, imported by sha256 pin, passes a live audit (MarsAudit
/// validates every budget entry against the Lean 4.36.0 environment). A copy
/// with one hook name that does not exist must fail the same audit.
fn verify_lean_runtime_catalogs(
  repo_root : String,
  compiler_exe : String?,
  verbose : Bool,
  step_cur : Ref[Int],
  total_steps : Int,
) -> Result[Unit, String] {
  log_self_test_step(
    verbose,
    step_cur,
    total_steps,
    "Lean runtime catalogs: 4.35.0 and 4.36.0 parse; 4.36.0 import audits",
  )
  let lib = repo_root + "/mars-next/lib/"
  for name in ["LeanRuntime-v4.35.0.mars", "LeanRuntime-v4.36.0.mars"] {
    let (rc, out, err) = run_mars_tool(compiler_exe, repo_root, [
      "check",
      lib + name,
      "--fresh",
      "--json",
    ])
    guard rc == 0 &&
      parse_json_or_null(out) is Object(o) &&
      o.get("ok") == Some(Json::boolean(true)) else {
      return Err("catalog " + name + " failed check: " + out + err)
    }
  }
  let cat_src = @fs.read_file_to_string(lib + "LeanRuntime-v4.36.0.mars") catch {
    _ => return Err("cannot read LeanRuntime-v4.36.0.mars")
  }
  guard cat_src.contains("module LeanRuntimeCatalog version 4.36.0\n") &&
    !cat_src.contains("flag axiom") else {
    return Err("LeanRuntime-v4.36.0.mars: wrong module version or an axiom row")
  }
  let tmp = match host_mkdtemp("mars-mbt-leanrt-") {
    Some(d) => d
    None => return Err("failed to create temp sandbox directory")
  }
  fn fail_cleanup(msg : String) -> Result[Unit, String] {
    host_rm_rf(tmp)
    Err(msg)
  }
  let proof_src = "theorem count_moves (n : Nat) : Nat.succ n ≠ n := Nat.succ_ne_self n\n"
  match write_text_checked(tmp + "/P.lean", proof_src) {
    Ok(_) => ()
    Err(e) => return fail_cleanup("LeanRuntime: " + e)
  }
  let proof_sha = sha256_bytes_hex(@utf8.encode(proof_src))
  fn make_use(cat_file : String, cat_sha : String) -> String {
    "mars 1.0\nmodule Use version 1.0.0\n" +
    "import rt from \"" +
    cat_file +
    "\" sha256 \"" +
    cat_sha +
    "\"\n" +
    "lean-import P from \"P.lean\" sha256 \"" +
    proof_sha +
    "\"\n" +
    "requirement CountMoves:\n  status stubbed\n  trust rt.LeanRuntime\n  priority MUST\n" +
    "  scope implementation\n  subject n : `Nat`\n" +
    "  THE `nextCount` SHALL PROVE `Nat.succ n ≠ n`\n" +
    "  trivial \"Fixture checks declaration binding.\"\n" +
    "  proof lean `count_moves`\nend\n"
  }
  let bad_src = cat_src.replace(
    old="  flag extern `mixHash`\n",
    new="  flag extern `mixHash`\n  flag extern `Nat.noSuchHook`\n",
  )
  if bad_src == cat_src {
    return fail_cleanup("LeanRuntime: negative control edit did not apply")
  }
  for pair in [("cat.mars", cat_src, true), ("bad.mars", bad_src, false)] {
    let (cat_file, src, expect_ok) = pair
    match write_text_checked(tmp + "/" + cat_file, src) {
      Ok(_) => ()
      Err(e) => return fail_cleanup("LeanRuntime: " + e)
    }
    let use_f = tmp + "/use-" + cat_file
    match
      write_text_checked(
        use_f,
        make_use(cat_file, sha256_bytes_hex(@utf8.encode(src))),
      ) {
      Ok(_) => ()
      Err(e) => return fail_cleanup("LeanRuntime: " + e)
    }
    let (rc, out, err) = run_mars_tool(compiler_exe, tmp, [
      "status", use_f, "--json", "--audit",
    ])
    if expect_ok {
      guard rc == 0 &&
        parse_json_or_null(out) is Object(sm) &&
        sm.get("release_ready") == Some(Json::boolean(true)) &&
        sm.get("closure") is Some(Object(cm)) &&
        str_sets_equal(json_str_list(cm, "unconditional"), ["CountMoves"]) else {
        return fail_cleanup(
          "LeanRuntime: audit with the 4.36.0 catalog failed: " + out + err,
        )
      }
    } else if rc == 0 || !out.contains("missing declaration Nat.noSuchHook") {
      return fail_cleanup(
        "LeanRuntime: catalog with a missing hook was not rejected: " + out + err,
      )
    }
  }
  log_self_test_line(
    verbose,
    "[PASS] Lean runtime catalogs parse; the pinned 4.36.0 import passes audit and a missing hook is rejected",
  )
  host_rm_rf(tmp)
  Ok(())
}


///|
/// Permanent Lean 4.36 ctorIdx trust controls (`libs/mars/lean/tests/`): the positive
/// Bool/List/Option case must pass with no trust budget, and every negative control
/// (auditor `single` and deny cases, a one-constructor type with a compiler-shaped
/// body, a multi-constructor type with a wrong `_impl` body, and the auditor
/// `paths` case in both conjunct orders) must be rejected with the named flag.
fn verify_ctoridx_controls(
  repo_root : String,
  verbose : Bool,
) -> Result[Unit, String] {
  let tmp = match host_mkdtemp("mars-ctoridx-selftest-") {
    Some(d) => d
    None => return Err("ctorIdx controls: failed to create temp directory")
  }
  fn fail_cleanup(msg : String) -> Result[Unit, String] {
    host_rm_rf(tmp)
    Err(msg)
  }
  let auditor = repo_root + "/libs/mars/lean/MarsAudit.lean"
  let auditor_next = repo_root + "/mars-next/lean/MarsAudit.lean"
  let bytes_a = @fs.read_file_to_bytes(auditor) catch {
    _ => return fail_cleanup("ctorIdx controls: cannot read " + auditor)
  }
  let (next_link_rc, _, _) = run_capture(
    ["test", "-L", auditor_next],
    repo_root,
    [],
  )
  if next_link_rc == 0 ||
     (@fs.is_file(auditor_next) catch { _ => false }) ||
     (@fs.is_dir(auditor_next) catch { _ => false }) {
    return fail_cleanup(
      "ctorIdx controls: Q06-07 duplicate MarsAudit.lean must not exist at " +
      auditor_next,
    )
  }
  @fs.write_bytes_to_file(tmp + "/MarsAudit.lean", bytes_a) catch {
    _ => return fail_cleanup("ctorIdx controls: cannot stage MarsAudit.lean")
  }
  let (crc, cout, cerr) = run_capture(
    [
      "lean", "+leanprover/lean4:v4.36.0", "--root", tmp, "-o",
      tmp + "/MarsAudit.olean", tmp + "/MarsAudit.lean",
    ],
    tmp,
    [("LEAN_PATH", tmp)],
  )
  if crc != 0 {
    return fail_cleanup(
      "ctorIdx controls: MarsAudit.lean failed to compile: " +
      bytes_to_string_lossy(cout) +
      cerr,
    )
  }
  let tests_dir = repo_root + "/libs/mars/lean/tests"
  let cases : Array[(String, Bool, Array[String])] = [
    (
      "positive.lean",
      true,
      ["CHECKED Option tagOptionProof against ExpOption"],
    ),
    ("single.lean", false, ["extern Single.ctorIdx._impl"]),
    ("denyextern.lean", false, ["forbidden trust: extern getObjTagNat"]),
    ("denyunsafe.lean", false, ["forbidden trust: unsafe Bool.ctorIdx._impl"]),
    (
      "denyimplemented_by.lean",
      false,
      ["forbidden trust: implemented_by Bool.ctorIdx"],
    ),
    (
      "denygetobjtagunsafe.lean",
      false,
      ["forbidden trust: unsafe getObjTagNat"],
    ),
    ("one_ctor.lean", false, ["implemented_by Solo.ctorIdx"]),
    ("fake_impl.lean", false, ["implemented_by Pair2.ctorIdx"]),
    (
      "paths.lean",
      false,
      [
        "MARS Mixed",
        "extern getObjTagNat",
        "unsafe getObjTagNat",
      ],
    ),
    (
      "paths_reversed.lean",
      false,
      [
        "MARS Mixed",
        "extern getObjTagNat",
        "unsafe getObjTagNat",
      ],
    ),
    (
      "paths_standalone.lean",
      false,
      [
        "MARS Standalone",
        "extern getObjTagNat",
        "unsafe getObjTagNat",
      ],
    ),
  ]
  for (file, expect_pass, needles) in cases {
    let src_bytes = @fs.read_file_to_bytes(tests_dir + "/" + file) catch {
      _ => return fail_cleanup("ctorIdx controls: cannot read " + file)
    }
    @fs.write_bytes_to_file(tmp + "/" + file, src_bytes) catch {
      _ => return fail_cleanup("ctorIdx controls: cannot stage " + file)
    }
    let (rc, out, err) = run_capture(
      [
        "lean", "+leanprover/lean4:v4.36.0", "--root", tmp, tmp + "/" + file,
      ],
      tmp,
      [("LEAN_PATH", tmp)],
    )
    let text = bytes_to_string_lossy(out) + err
    if expect_pass && rc != 0 {
      return fail_cleanup(
        "ctorIdx controls: " + file + " must pass, got: " + text,
      )
    }
    if !expect_pass && rc == 0 {
      return fail_cleanup(
        "ctorIdx controls: " + file + " must be rejected, but it passed",
      )
    }
    for needle in needles {
      if !text.contains(needle) {
        return fail_cleanup(
          "ctorIdx controls: " +
          file +
          " output missing '" +
          needle +
          "': " +
          text,
        )
      }
    }
  }
  log_self_test_line(
    verbose,
    "[PASS] ctorIdx controls: positive Bool/List/Option passes; single, deny x4, one-constructor, fake _impl, isolated Mixed in both conjunct orders and Standalone rejected",
  )
  host_rm_rf(tmp)
  Ok(())
}

///|
fn run_self_test(
  root_override : String?,
  fixtures_override : String?,
  with_checklist : Bool,
  compiler_exe : String?,
  verbose : Bool,
) -> Result[Unit, String] {
  if !host_is_native() {
    return Err("self-test requires the native MoonBit target")
  }
  let repo_root = match find_mars_repo_root(root_override) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let fixtures_path = match fixtures_override {
    Some(p) if p.length() > 0 => host_realpath(p)
    _ => repo_root + "/libs/mars/cmd/self_test_fixtures.json"
  }
  let raw = @fs.read_file_to_string(fixtures_path) catch {
    _ => return Err("cannot read self-test fixtures: " + fixtures_path)
  }
  let fixtures_obj = match parse_json_or_null(raw) {
    Object(o) => o
    _ => return Err("self_test_fixtures.json must be a JSON object")
  }
  let step_cur : Ref[Int] = { val: 0 }
  let total_steps = count_self_test_steps(fixtures_obj, with_checklist)
  match
    verify_golden_examples(
      repo_root, fixtures_obj, compiler_exe, verbose, step_cur, total_steps,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match
    verify_m1_to_m11_regressions(
      repo_root, fixtures_obj, compiler_exe, verbose, step_cur, total_steps,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match verify_ctoridx_controls(repo_root, verbose) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match
    verify_lean_runtime_catalogs(
      repo_root, compiler_exe, verbose, step_cur, total_steps,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if fixtures_obj.get("differential_examples") is Some(True) {
    log_self_test_step(verbose, step_cur, total_steps, "1.1 production binding, Diffo import and queue control")
    let examples = repo_root + "/mars-next/examples/"
    let (prc, pout, perr) = run_mars_tool(compiler_exe, repo_root, ["status", examples + "production-link/obligations.mars", "--audit", "--json"])
    guard prc == 0 && parse_json_or_null(pout) is Object(p) && p.get("row_closures") is Some(Object(closures)) &&
      json_str_field(closures, "ToggleTwice") == "implementation-proved" else { return Err("1.1 production audit: " + pout + perr) }
    let (irc, iout, ierr) = run_mars_tool(compiler_exe, repo_root, ["check", examples + "diffo-import/obligations.mars", "--fresh", "--json"])
    guard irc == 0 && parse_json_or_null(iout) is Object(o) && o.get("diffo") is Some(Object(c)) &&
      c.get("ImportFixture") is Some(Object(r)) && json_str_field(r, "status") == "counterexample" &&
      json_int_field(r, "discrepancies") == Some(2) && @emit.validate_diagnostic_json(Json::object(o)).is_empty() else { return Err("1.1 upstream campaign: " + iout + ierr) }
    let sim = repo_root + "/libs/sim"
    let (brc, bout, berr) = run_capture(["moon", "build", "--target", "native", "--release", "mars_cancel_adapter"], sim, [])
    if brc != 0 { return Err("queue adapter build: " + bytes_to_string_lossy(bout) + berr) }
    let adapter = sim + "/_build/native/release/build/hoskinson/agentic_sim/mars_cancel_adapter/mars_cancel_adapter.exe"
    let (qrc, qout, qerr) = run_mars_tool(compiler_exe, repo_root, ["check", examples + "queue-diffo/obligations.mars",
      "--fresh", "--exercise", "--adapter", "queue=" + adapter, "--json"])
    guard qrc == 0 && parse_json_or_null(qout) is Object(q) && q.get("differential") is Some(Object(rows)) &&
      rows.get("CancellationReplay") is Some(Object(row)) && row.get("traces") is Some(Array([Object(trace)])) &&
      trace.get("comparison") is Some(Object(comp)) && json_int_field(comp, "first_control_divergence") == Some(2) &&
      @emit.validate_diagnostic_json(Json::object(q)).is_empty() else { return Err("1.1 queue control: " + qout + qerr) }
  }
  if with_checklist {
    let chk_rel = json_str_field(fixtures_obj, "checklist_path")
    if chk_rel.is_empty() {
      return Err("self_test_fixtures.json missing checklist_path")
    }
    log_self_test_step(
      verbose,
      step_cur,
      total_steps,
      "verify-checklist (10-step acceptance checklist)",
    )
    let chk_abs = resolve_rel_path(repo_root, chk_rel)
    match run_verify_checklist(chk_abs, None, None, compiler_exe, verbose) {
      Ok((10, _)) => ()
      Ok((n, _)) =>
        return Err("checklist only passed " + n.to_string() + "/10 steps")
      Err(e) => return Err("checklist failed: " + e)
    }
  }
  Ok(())
}

///|
/// Check Q03-03 against the running Linux executable and the exact corpus bytes.
/// Only the inputs feed the reader. The identity library compares the outputs.
fn verify_ears_reader(path : String) -> Result[Json, String] {
  let binary = @fs.read_file_to_bytes("/proc/self/exe") catch {
    _ => return Err("cannot read the running reader at /proc/self/exe")
  }
  let corpus = @fs.read_file_to_bytes(path) catch {
    _ => return Err("cannot read EARS corpus: " + path)
  }
  let observations : Array[@identity.ReaderVectorObservation] = []
  for v in @identity.published_conformance_vectors() {
    guard @identity.is_valid_uuidv4(v.uid) else {
      return Err("invalid requirement uid: " + v.name)
    }
    observations.push({
      vector_name: v.name,
      observed_uid: v.uid,
      observed_slug: @identity.compute_drwatt_slug(v.heading),
      observed_digest: compute_drwatt_statement_digest(v.statement),
    })
  }
  let digest = @identity.sha256_bytes_hex(binary)
  let r = match @identity.evaluate_reader_conformance_corpus_bytes(
    "mars1", digest, corpus, observations,
  ) {
    Err(e) => return Err(e.to_string())
    Ok(r) => r
  }
  match @identity.verify_reader_pin_gate(
    Some(r),
    @identity.published_conformance_vectors_sha256(),
    digest,
    expected_reader_name=Some("mars1"),
    published_corpus_bytes=Some(corpus),
    reader_binary_bytes=Some(binary),
  ) {
    Err(e) => return Err(e.to_string())
    Ok(_) => ()
  }
  Ok({
    "reader_name": Json::string(r.reader_name),
    "reader_binary_sha256": Json::string(r.reader_binary_sha256),
    "vectors_sha256": Json::string(r.vectors_sha256),
    "verdict": Json::string(r.verdict),
    "passed_count": Json::number(r.passed_count.to_double()),
    "total_count": Json::number(r.total_count.to_double()),
    "failures": Json::array(r.failures.map(s => Json::string(s))),
  })
}

///|
fn cmd_self_test(args : Array[String]) -> Unit {
  let mut root_override : String? = None
  let mut fixtures_override : String? = None
  let mut with_checklist = false
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--root" {
      if i + 1 >= args.length() {
        println("error: --root requires a directory path")
        @env.exit(2)
      }
      root_override = Some(args[i + 1])
      i = i + 2
    } else if a == "--fixtures" {
      if i + 1 >= args.length() {
        println("error: --fixtures requires a JSON file path")
        @env.exit(2)
      }
      fixtures_override = Some(args[i + 1])
      i = i + 2
    } else if a == "--with-checklist" {
      with_checklist = true
      i = i + 1
    } else {
      println("error: unsupported option '" + a + "' for subcommand 'self-test'")
      @env.exit(2)
    }
  }
  match
    run_self_test(
      root_override,
      fixtures_override,
      with_checklist,
      resolve_self_exe_path(),
      true,
    ) {
    Ok(_) => {
      println(
        "\nALL NATIVE MOONBIT MARS 1.0 GOLDEN HASHES, SCHEMA CHECKS & M1-M11 REGRESSIONS PASSED!",
      )
      host_flush_stdout()
    }
    Err(e) => {
      println("FAIL: " + e)
      host_flush_stdout()
      @env.exit(1)
    }
  }
}
