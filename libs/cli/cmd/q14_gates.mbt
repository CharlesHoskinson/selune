///|
/// Native `agentic` CLI subcommands (`spec-gate` and `manual-verify`) backed
/// directly by dual-prelude proved kernels in `hoskinson/agentic_cli/proofs`
/// (`@cproofs`) for Silverfire `Q14-17`, `Q14-18`, and `Q14-24`.

///|
fn cli_q14_split_lines(s : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  let b = @utf8.encode(s)
  for i = 0; i < b.length(); i = i + 1 {
    if b[i] == b'\n' {
      out.push(sb.to_string())
      sb.reset()
    } else if b[i] != b'\r' {
      sb.write_char(b[i].to_int().unsafe_to_char())
    }
  }
  if sb.to_string().length() > 0 || out.length() == 0 {
    out.push(sb.to_string())
  }
  out
}

///|
fn cli_q14_trim(s : String) -> String {
  let b = @utf8.encode(s)
  let mut lo = 0
  let mut hi = b.length()
  while lo < hi &&
        (b[lo] == b' ' || b[lo] == b'\t' || b[lo] == b'\n' || b[lo] == b'\r') {
    lo = lo + 1
  }
  while hi > lo &&
        (
          b[hi - 1] == b' ' ||
          b[hi - 1] == b'\t' ||
          b[hi - 1] == b'\n' ||
          b[hi - 1] == b'\r'
        ) {
    hi = hi - 1
  }
  let sb = StringBuilder()
  for i = lo; i < hi; i = i + 1 {
    sb.write_char(b[i].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
fn cli_q14_extract_attr(line : String, key : String) -> String? {
  let needle = key + "=\""
  let b = @utf8.encode(line)
  let nb = @utf8.encode(needle)
  if nb.length() == 0 || b.length() < nb.length() {
    return None
  }
  for i = 0; i <= b.length() - nb.length(); i = i + 1 {
    let mut ok = true
    for j = 0; j < nb.length(); j = j + 1 {
      if b[i + j] != nb[j] {
        ok = false
        break
      }
    }
    if ok {
      let sb = StringBuilder()
      let mut k = i + nb.length()
      while k < b.length() && b[k] != b'"' {
        sb.write_char(b[k].to_int().unsafe_to_char())
        k = k + 1
      }
      if k < b.length() && b[k] == b'"' {
        return Some(sb.to_string())
      }
      return None
    }
  }
  None
}

///|
fn cli_q14_parse_pos_int(s : String) -> Int {
  let b = @utf8.encode(cli_q14_trim(s))
  if b.length() == 0 {
    return 0
  }
  let mut acc = 0
  for i = 0; i < b.length(); i = i + 1 {
    if b[i] < b'0' || b[i] > b'9' {
      return 0
    }
    acc = acc * 10 + (b[i].to_int() - 48)
  }
  acc
}

///|
fn cli_q14_walk_rel(
  root : String,
  rel_dir : String,
  out : Array[String],
) -> Unit {
  let full_dir = if rel_dir == "" {
    root
  } else if root.has_suffix("/") {
    root + rel_dir
  } else {
    root + "/" + rel_dir
  }
  let is_d = @fs.is_dir(full_dir) catch { _ => false }
  if !is_d {
    return
  }
  let entries = @fs.read_dir(full_dir) catch { _ => return }
  for name in entries {
    if name == ".git" || name == "_build" || name == ".mooncakes" || name == "target" {
      continue
    }
    let rel = if rel_dir == "" { name } else { rel_dir + "/" + name }
    let full = if root.has_suffix("/") { root + rel } else { root + "/" + rel }
    let sub_d = @fs.is_dir(full) catch { _ => false }
    if sub_d {
      cli_q14_walk_rel(root, rel, out)
    } else {
      out.push(rel)
    }
  }
}

///|
/// Q14-24 CLI handler (`agentic spec-gate --repo DIR`): validates all OpenSpec
/// `.mars` ledgers directly through proved kernel `@cproofs.q14_ledger_layout_admissible`.
pub fn cmd_cli_spec_gate(repo : String) -> Result[Json, String] {
  let files : Array[String] = []
  let openspec_dir = if repo.has_suffix("/") {
    repo + "openspec"
  } else {
    repo + "/openspec"
  }
  let has_openspec = @fs.is_dir(openspec_dir) catch { _ => false }
  if has_openspec {
    cli_q14_walk_rel(repo, "openspec", files)
  } else {
    cli_q14_walk_rel(repo, "", files)
  }
  let accepted : Array[Json] = []
  let violations : Array[Json] = []
  for raw in files {
    let p = if raw.has_prefix("./") { raw[2:].to_owned() } else { raw }
    if !p.has_suffix(".mars") {
      continue
    }
    let is_delta = p == "obligations.delta.mars" ||
      p.has_suffix("/obligations.delta.mars") ||
      p.has_suffix(".delta.mars")
    let is_under_openspec = p.has_prefix("openspec/")
    if !is_under_openspec && !is_delta {
      continue
    }
    let is_specs = p == "openspec/specs" ||
      p.has_prefix("openspec/specs/") ||
      (p.has_prefix("openspec/changes/") && p.contains("/specs/"))
    let has_traversal = p == "" || p.has_prefix("/") || p.contains("..")
    let is_change_ledger = p.has_prefix("openspec/changes/") &&
      !is_specs &&
      !is_delta &&
      !has_traversal
    if !@cproofs.q14_ledger_layout_admissible(
        is_specs, is_delta, is_change_ledger, has_traversal,
      ) {
      violations.push(
        jstr("Q14-24 violation: forbidden OpenSpec ledger layout: " + p),
      )
    } else {
      accepted.push(jstr(p))
    }
  }
  if violations.length() > 0 {
    return Err(
      "spec-gate failed (" + violations.length().to_string() + " violations)",
    )
  }
  Ok(
    jobj([
      ("ok", jbool(true)),
      ("result", jstr("passed")),
      ("accepted_ledgers", Json::array(accepted)),
      ("violations", Json::array(violations)),
    ]),
  )
}

///|
fn cli_q14_extract_prose_values(line : String, key : String) -> Array[String] {
  let out : Array[String] = []
  let needle = key + "="
  let b = @utf8.encode(line)
  let nb = @utf8.encode(needle)
  if nb.length() == 0 || b.length() < nb.length() {
    return out
  }
  let mut i = 0
  while i <= b.length() - nb.length() {
    let mut ok = true
    for j = 0; j < nb.length(); j = j + 1 {
      if b[i + j] != nb[j] {
        ok = false
        break
      }
    }
    let boundary_ok = if i == 0 {
      true
    } else {
      let prev = b[i - 1]
      !(
        (prev >= b'a' && prev <= b'z') ||
        (prev >= b'A' && prev <= b'Z') ||
        (prev >= b'0' && prev <= b'9') ||
        prev == b'_' ||
        prev == b'-'
      )
    }
    if ok && boundary_ok {
      let mut k = i + nb.length()
      if k < b.length() && b[k] == b'`' {
        k = k + 1
        let sb = StringBuilder()
        while k < b.length() && b[k] != b'`' {
          sb.write_char(b[k].to_int().unsafe_to_char())
          k = k + 1
        }
        if k < b.length() && b[k] == b'`' {
          out.push(sb.to_string())
          i = k + 1
          continue
        }
      } else {
        let sb = StringBuilder()
        while k < b.length() &&
              b[k] != b' ' &&
              b[k] != b'\t' &&
              b[k] != b',' &&
              b[k] != b')' &&
              b[k] != b';' &&
              b[k] != b'|' {
          sb.write_char(b[k].to_int().unsafe_to_char())
          k = k + 1
        }
        let v = sb.to_string()
        if v != "" {
          out.push(v)
        }
        i = k
        continue
      }
    }
    i = i + 1
  }
  out
}

///|
fn cli_q14_git_check_tree_oid(
  repo : String,
  expected_tree : String,
) -> Result[String, String] {
  let git_dir = if repo.has_suffix("/") { repo + ".git" } else { repo + "/.git" }
  let is_git = (@fs.is_dir(git_dir) catch { _ => false }) ||
    (@fs.is_file(git_dir) catch { _ => false })
  if !is_git {
    return Ok(expected_tree)
  }
  let head_tree_out = @hp.exec_sync({
    program: "git",
    args: ["-C", repo, "rev-parse", "HEAD^{tree}"],
    cwd: None,
    env: Map([]),
    timeout_ms: 10000L,
  })
  let head_tree = match head_tree_out {
    @rt.Outcome::Success(o) if o.exit_code == 0 => cli_q14_trim(o.stdout)
    _ => return Err("manual-verify failed: cannot resolve git HEAD^{tree}")
  }
  if expected_tree == "" {
    return Ok(head_tree)
  }
  let cat_out = @hp.exec_sync({
    program: "git",
    args: ["-C", repo, "cat-file", "-t", expected_tree],
    cwd: None,
    env: Map([]),
    timeout_ms: 10000L,
  })
  match cat_out {
    @rt.Outcome::Success(o) if o.exit_code == 0 => {
      let t = cli_q14_trim(o.stdout)
      if t == "commit" {
        return Err(
          "Q14-18 violation: revision '" +
          expected_tree +
          "' is a git commit OID, NOT a git tree OID (use git rev-parse HEAD^{tree})",
        )
      }
      if t != "tree" {
        return Err(
          "Q14-18 violation: revision '" +
          expected_tree +
          "' has git type '" +
          t +
          "' (expected 'tree')",
        )
      }
    }
    _ =>
      return Err(
        "Q14-18 violation: revision '" +
        expected_tree +
        "' is not a valid git tree OID",
      )
  }
  if expected_tree != head_tree {
    return Err(
      "Q14-18 violation: revision '" +
      expected_tree +
      "' does not match HEAD^{tree} '" +
      head_tree +
      "'",
    )
  }
  Ok(head_tree)
}

///|
/// Q14-17, Q14-18 & W2-09 CLI handler (`agentic manual-verify --repo DIR --file MANUAL.md --revision TREE [--receipt R.json]`):
/// verifies git tree OID (rejecting commit OIDs), concrete non-empty receipt `reads`
/// on the repo tree, every source anchor, and EVERY rendered visible prose claim
/// directly against verified ReceiptV2 data.
pub fn cmd_cli_manual_verify(
  repo : String,
  manual_file : String,
  expected_tree : String,
  receipt_paths : Array[String],
) -> Result[Json, String] {
  let resolved_tree = match cli_q14_git_check_tree_oid(repo, expected_tree) {
    Ok(t) => t
    Err(e) => return Err("manual-verify failed: " + e)
  }
  let full_manual = if manual_file.has_prefix("/") {
    manual_file
  } else if repo.has_suffix("/") {
    repo + manual_file
  } else {
    repo + "/" + manual_file
  }
  let manual_md = @fs.read_file_to_string(full_manual) catch {
    _ => return Err("manual-verify failed: cannot read " + full_manual)
  }

  // Load real receipt JSON bytes from --receipt paths and index by raw SHA-256 and receipt_sha256
  let receipt_objs : Map[String, Map[String, Json]] = Map([])
  for rp in receipt_paths {
    let full_rp = if rp.has_prefix("/") {
      rp
    } else if repo.has_suffix("/") {
      repo + rp
    } else {
      repo + "/" + rp
    }
    let raw_bytes = @fs.read_file_to_bytes(full_rp) catch { _ => continue }
    let raw_sha = @crypto.bytes_to_hex_string(@crypto.sha256(raw_bytes))
    let raw_str = @utf8.decode_lossy(raw_bytes)
    let parsed = @json.parse(raw_str) catch { _ => continue }
    match parsed {
      Object(m) => {
        receipt_objs[raw_sha] = m
        match m.get("receipt_sha256") {
          Some(String(rsha)) => receipt_objs[rsha] = m
          _ => ()
        }
      }
      _ => ()
    }
  }

  let lines = cli_q14_split_lines(manual_md)
  let mut anchors_ok = 0
  let mut metrics_ok = 0
  // (id, value, verdict, level, receipt_sha256)
  let mut pending_metric : (String, String, String, String, String)? = None
  let violations : Array[String] = []

  for idx = 0; idx < lines.length(); idx = idx + 1 {
    let trimmed = cli_q14_trim(lines[idx])

    match pending_metric {
      Some((mid, exp_val, exp_verdict, exp_level, exp_rcpt)) => {
        pending_metric = None
        let counts = cli_q14_extract_prose_values(trimmed, "count")
        let verdicts = cli_q14_extract_prose_values(trimmed, "verdict")
        let levels = cli_q14_extract_prose_values(trimmed, "level")
        let receipts = cli_q14_extract_prose_values(trimmed, "receipt")
        let mut c_ok = counts.length() >= 1 && trimmed.contains(mid)
        for c in counts {
          if c != exp_val {
            c_ok = false
          }
        }
        let mut v_ok = verdicts.length() >= 1
        for v in verdicts {
          if v != exp_verdict {
            v_ok = false
          }
        }
        let mut l_ok = levels.length() >= 1
        for l in levels {
          if l != exp_level {
            l_ok = false
          }
        }
        let mut r_ok = receipts.length() >= 1
        for r in receipts {
          if r != exp_rcpt {
            r_ok = false
          }
        }
        if !(c_ok && v_ok && l_ok && r_ok) {
          violations.push(
            "Q14-18 rendered prose claim at line " +
            (idx + 1).to_string() +
            " disagrees with verified receipt for '" +
            mid +
            "'",
          )
        } else {
          metrics_ok = metrics_ok + 1
        }
        continue
      }
      None => ()
    }

    if trimmed.has_prefix("<!-- sf-anchor ") {
      let rel = match cli_q14_extract_attr(trimmed, "path") {
        Some(v) => v
        None => ""
      }
      let line_no = match cli_q14_extract_attr(trimmed, "line") {
        Some(v) => cli_q14_parse_pos_int(v)
        None => 0
      }
      let symbol = match cli_q14_extract_attr(trimmed, "symbol") {
        Some(v) => v
        None => ""
      }
      let expected_sha = match cli_q14_extract_attr(trimmed, "sha256") {
        Some(v) => v
        None => ""
      }
      let full_src = if repo.has_suffix("/") {
        repo + rel
      } else {
        repo + "/" + rel
      }
      let path_exists = rel != "" &&
        !rel.contains("..") &&
        (@fs.is_file(full_src) catch { _ => false })
      let (flines, actual_sha) = if path_exists {
        let txt = @fs.read_file_to_string(full_src) catch { _ => "" }
        (
          cli_q14_split_lines(txt),
          @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(txt))),
        )
      } else {
        (([] : Array[String]), "")
      }
      let flen = flines.length()
      let sym_ok = if path_exists && line_no >= 1 && line_no <= flen {
        symbol == "" || flines[line_no - 1].contains(symbol)
      } else {
        false
      }
      let dig_ok = path_exists &&
        expected_sha != "" &&
        actual_sha == expected_sha
      if !@cproofs.q14_manual_anchor_admissible(
          path_exists, line_no, flen, sym_ok, dig_ok,
        ) {
        violations.push(
          "Q14-17 unresolved anchor at line " +
          (idx + 1).to_string() +
          ": " +
          rel +
          ":" +
          line_no.to_string(),
        )
      } else {
        anchors_ok = anchors_ok + 1
      }
      continue
    }

    if trimmed.has_prefix("<!-- sf-metric ") {
      let mid = match cli_q14_extract_attr(trimmed, "id") {
        Some(v) => v
        None => "line:" + (idx + 1).to_string()
      }
      let key = match cli_q14_extract_attr(trimmed, "key") {
        Some(v) => v
        None => ""
      }
      let stated_val = match cli_q14_extract_attr(trimmed, "value") {
        Some(v) => v
        None => ""
      }
      let stated_verdict = match cli_q14_extract_attr(trimmed, "verdict") {
        Some(v) => v
        None => ""
      }
      let stated_level = match cli_q14_extract_attr(trimmed, "level") {
        Some(v) => v
        None => ""
      }
      let raw_sha = match cli_q14_extract_attr(trimmed, "raw_bytes_sha256") {
        Some(v) => v
        None => ""
      }
      let rcpt_sha = match cli_q14_extract_attr(trimmed, "receipt_sha256") {
        Some(v) => v
        None => ""
      }
      let rec_opt = match receipt_objs.get(raw_sha) {
        Some(m) => Some(m)
        None => receipt_objs.get(rcpt_sha)
      }
      let has_receipt = rec_opt is Some(_)
      let mut bytes_verified = false
      let mut tree_ok = false
      let mut verdict_ok = false
      let mut level_ok = false
      let mut val_ok = false
      let mut reads_ok = false
      match rec_opt {
        None => ()
        Some(m) => {
          bytes_verified = true
          tree_ok = match m.get("tree") {
            Some(String(t)) => t == resolved_tree
            _ => false
          }
          verdict_ok = match m.get("result") {
            Some(String(v)) => v == stated_verdict
            _ => false
          }
          level_ok = match m.get("evidence_level") {
            Some(String(l)) => l == stated_level
            _ => false
          }
          val_ok = match m.get("extensions") {
            Some(Object(ext)) =>
              match ext.get(key) {
                Some(Object(slot)) =>
                  match slot.get("value") {
                    Some(Number(n, ..)) => n.to_int().to_string() == stated_val
                    Some(String(s)) => s == stated_val
                    Some(True) => stated_val == "true"
                    Some(False) => stated_val == "false"
                    _ => false
                  }
                Some(Number(n, ..)) => n.to_int().to_string() == stated_val
                Some(String(s)) => s == stated_val
                Some(True) => stated_val == "true"
                Some(False) => stated_val == "false"
                _ => false
              }
            _ => false
          }
          // Require non-empty `reads` bound to files present with matching SHA-256 on `repo`
          reads_ok = match m.get("reads") {
            Some(Array(arr)) if arr.length() > 0 => {
              let mut all_ok = true
              for item in arr {
                match item {
                  Object(rm) => {
                    let rpath = match rm.get("path") {
                      Some(String(s)) => s
                      _ => ""
                    }
                    let rsha = match rm.get("sha256") {
                      Some(String(s)) => s
                      _ => ""
                    }
                    if rpath == "" || rpath.contains("..") || rsha == "" {
                      all_ok = false
                    } else {
                      let fp = if repo.has_suffix("/") {
                        repo + rpath
                      } else {
                        repo + "/" + rpath
                      }
                      let b = @fs.read_file_to_bytes(fp) catch {
                        _ => {
                          all_ok = false
                          Bytes::make(0, b'\x00')
                        }
                      }
                      if all_ok {
                        let actual = @crypto.bytes_to_hex_string(@crypto.sha256(b))
                        if actual != rsha {
                          all_ok = false
                        }
                      }
                    }
                  }
                  _ => all_ok = false
                }
              }
              all_ok
            }
            _ => false
          }
        }
      }
      if !@cproofs.q14_manual_metric_admissible(
          has_receipt,
          bytes_verified && reads_ok,
          tree_ok,
          verdict_ok,
          level_ok,
          val_ok,
        ) {
        pending_metric = None
        violations.push(
          "Q14-18 unverified manual metric at line " + (idx + 1).to_string(),
        )
      } else {
        pending_metric = Some(
          (mid, stated_val, stated_verdict, stated_level, rcpt_sha),
        )
      }
      continue
    }

    if !trimmed.has_prefix("<!--") &&
      !trimmed.has_prefix("#") &&
      !trimmed.has_prefix(">") &&
      (
        trimmed.contains("count=") ||
        trimmed.contains("verdict=") ||
        trimmed.contains("level=L") ||
        trimmed.contains("level=`L")
      ) {
      let ok = @cproofs.q14_manual_metric_admissible(
        false, false, false, false, false, false,
      )
      if !ok {
        violations.push(
          "Q14-18 unverified prose metric at line " + (idx + 1).to_string(),
        )
      }
    }
  }

  match pending_metric {
    Some((mid, _, _, _, _)) =>
      violations.push(
        "Q14-18 trailing sf-metric '" + mid + "' has no rendered visible line",
      )
    None => ()
  }

  if violations.length() > 0 {
    return Err("manual-verify failed: " + violations[0])
  }
  Ok(
    jobj([
      ("ok", jbool(true)),
      ("result", jstr("passed")),
      ("anchors_verified", jnum(anchors_ok.to_double())),
      ("metrics_verified", jnum(metrics_ok.to_double())),
    ]),
  )
}
