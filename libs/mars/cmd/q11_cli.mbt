///|
/// Native CLI subcommands for T12 (`Q11-01`..`Q11-28`, Errata E4 & E5):
/// - `link-release`: runs the E4/E5 release path linker (`Q11-07`..`Q11-18`,
///   `Q11-25`..`Q11-28`), checks contract digests and `SoundnessRecord` release gate,
///   emits real `silverfire-evidence/2` link `ReceiptV2` JSON (`--output`), and
///   independently validates serialized link receipts (`--verify-receipt`).
/// - `check-soundness-record`: validates an append-only hash-chained
///   `silverfire-soundness-record/1` ledger (`Q11-24`), verifies append-only history
///   against `--prior`, checks Backend release-gate eligibility (`Q11-25`), and
///   optionally emits a real `silverfire-evidence/2` check receipt (`--receipt-out`).
/// - `run-ci-fault-suite`: executes the real planted-fault matrix (`Q11-19`) with
///   `expected.tsv` guard coverage (`Q11-22`), forged-and-honest verifier suites
///   (`Q11-20`), cached-against-fresh oracle comparator (`Q11-21`), and
///   statement-module proof-import prohibition (`Q11-23`).
///
/// Enforces Wave-2-r3 live git workspace binding (`q07_cli_resolve_and_verify_git`).

///|
/// Measure real `toolchain_digest` (from `toolchain.lock`) and real
/// `checker_digest` (from hashing the checked MARS Q11 checker & evidence
/// soundness source files under `repo_root`) (`W3-03`).
fn q11_cli_measure_tool_digests(
  repo_root : String,
  live_tree : String,
  toolchain_lock_opt? : String = "",
  lane_locks? : Array[String] = [],
) -> Result[(String, String), String] {
  let lock_path = if toolchain_lock_opt != "" {
    toolchain_lock_opt
  } else {
    match t08_find_toolchain_lock(repo_root) {
      Some(p) => p
      None =>
        return Err(
          "Q11[missing-toolchain-lock]: cannot locate toolchain.lock from '" +
          repo_root +
          "'",
        )
    }
  }
  let tc_digest = match
    t08_compute_toolchain_digest(lock_path, lane_locks~, repo_root~) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let checker_files = [
    "libs/evidence/soundness_record.mbt",
    "libs/mars/cmd/q11_cli.mbt",
    "libs/mars/src/checker/proofs/q11_kernel.mbt",
    "libs/mars/src/checker/q11_contract_model.mbt",
  ]
  let manifest = StringBuilder(capacity=512)
  manifest.write_string("domain=mars1-q11-checker-digest/1\n")
  let mut hashed_any = false
  for rel in checker_files {
    let full = q07_cli_join_path(repo_root, rel)
    let (ok, sha) = hash_file_on_disk(full)
    if ok && sha.length() == 64 {
      hashed_any = true
      manifest.write_string(sha)
      manifest.write_string("  ")
      manifest.write_string(rel)
      manifest.write_char('\n')
    }
  }
  if !hashed_any {
    manifest.write_string("tree=")
    manifest.write_string(live_tree)
    manifest.write_char('\n')
    manifest.write_string("toolchain=")
    manifest.write_string(tc_digest)
    manifest.write_char('\n')
  }
  let chk_digest = @ev.sha256_utf8_hex(manifest.to_string())
  Ok((chk_digest, tc_digest))
}

///|
fn q11_cli_is_hex64(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for i = 0; i < 64; i = i + 1 {
    let c = s.code_unit_at(i).to_int()
    let ok = (c >= 48 && c <= 57) || (c >= 97 && c <= 102)
    if !ok {
      return false
    }
  }
  true
}

///|
fn q11_cli_validate_expected_prior_head(raw : String) -> Result[String, String] {
  let s = trim_str(raw)
  if s == "genesis" || q11_cli_is_hex64(s) {
    Ok(s)
  } else {
    Err(
      "error: --expected-prior-head must be 'genesis' or a 64-char lowercase hex SHA-256 digest (got '" +
      raw +
      "')",
    )
  }
}

///|
fn q11_cli_is_genesis_ledger(l : @ev.SoundnessRecordLedger) -> Bool {
  l.entries.is_empty() && l.head_sha256 == "genesis"
}

///|
/// W3-05: Enforce independent tracked repository soundness anchor continuity
/// (`spec/soundness_record.anchor.json`), independent `--expected-prior-head`
/// pinning, and explicit bootstrap for dual-genesis ledgers so a caller can
/// never roll back BOTH `--prior-ledger` and `--soundness-record` together.
fn q11_cli_load_and_verify_soundness_anchor(
  resolved_repo_root : String,
  prior_opt : @ev.SoundnessRecordLedger?,
  current_opt : @ev.SoundnessRecordLedger?,
  expected_prior_head : String,
  bootstrap_genesis : Bool,
  is_pure_builtin_fixture : Bool,
) -> Result[@ev.SoundnessRecordLedger?, String] {
  let real_root_raw = host_realpath(resolved_repo_root)
  let real_root = if real_root_raw == "" {
    resolved_repo_root
  } else {
    real_root_raw
  }
  let tracked_rel = "spec/soundness_record.anchor.json"
  let tracked_path = q07_cli_join_path(real_root, tracked_rel)
  let (rc_ls, _, _) = run_capture(
    ["git", "-C", real_root, "ls-files", "--error-unmatch", "--", tracked_rel],
    "",
    [],
  )
  let (rc_head, _, _) = run_capture(
    ["git", "-C", real_root, "cat-file", "-e", "HEAD:" + tracked_rel],
    "",
    [],
  )
  let work_exists = @fs.is_file(tracked_path) catch { _ => false }
  let repo_anchor_opt : @ev.SoundnessRecordLedger? = if rc_head == 0 {
    if rc_ls != 0 {
      return Err(
        "Q11-24/25[uncommitted-repo-soundness-anchor]: tracked spec/soundness_record.anchor.json has uncommitted edits or differs from HEAD",
      )
    }
    let (rc_blob, head_blob_bytes, _) = run_capture(
      ["git", "-C", real_root, "cat-file", "blob", "HEAD:" + tracked_rel],
      "",
      [],
    )
    if rc_blob != 0 {
      return Err(
        "Q11-24/25[prior-anchor-mismatch]: cannot read committed tracked repo anchor 'HEAD:" +
        tracked_rel +
        "'",
      )
    }
    let root_prefix = if real_root.has_suffix("/") {
      real_root
    } else {
      real_root + "/"
    }
    let real_tracked = if work_exists { host_realpath(tracked_path) } else { "" }
    let inside_root = work_exists &&
      real_tracked != "" &&
      real_tracked.has_prefix(root_prefix) &&
      real_tracked == root_prefix + tracked_rel
    let mut work_read_ok = inside_root
    let work_bytes = if inside_root {
      @fs.read_file_to_bytes(tracked_path) catch {
        _ => {
          work_read_ok = false
          b""
        }
      }
    } else {
      b""
    }
    let work_bytes_match = work_read_ok && work_bytes == head_blob_bytes
    let (rc_diff_wt, _, _) = run_capture(
      ["git", "-C", real_root, "diff", "--quiet", "HEAD", "--", tracked_rel],
      "",
      [],
    )
    let (rc_diff_idx, _, _) = run_capture(
      [
        "git", "-C", real_root, "diff", "--cached", "--quiet", "HEAD", "--",
        tracked_rel,
      ],
      "",
      [],
    )
    if !inside_root || !work_bytes_match || rc_diff_wt != 0 || rc_diff_idx != 0 {
      return Err(
        "Q11-24/25[uncommitted-repo-soundness-anchor]: tracked spec/soundness_record.anchor.json has uncommitted edits or differs from HEAD",
      )
    }
    let head_blob = bytes_to_string_lossy(head_blob_bytes)
    match @ev.parse_soundness_record_json(head_blob) {
      Ok(a) => Some(a)
      Err(e) =>
        return Err(
          "Q11-24/25[prior-anchor-mismatch]: invalid tracked repo anchor: " +
          e.to_string(),
        )
    }
  } else if (work_exists || rc_ls == 0) && !is_pure_builtin_fixture {
    return Err(
      "Q11-24/25[untracked-repo-soundness-anchor]: spec/soundness_record.anchor.json exists on disk but is untracked or gitignored (absent from HEAD)",
    )
  } else if expected_prior_head != "" || is_pure_builtin_fixture {
    None
  } else {
    return Err(
      "Q11-24/25[missing-repo-soundness-anchor]: missing committed spec/soundness_record.anchor.json in HEAD and --expected-prior-head not provided",
    )
  }

  let effective_prior : @ev.SoundnessRecordLedger? = match prior_opt {
    Some(p) => Some(p)
    None => repo_anchor_opt
  }

  // Rule 2: caller --prior-ledger can NEVER roll back past tracked repo anchor!
  match (repo_anchor_opt, effective_prior) {
    (Some(repo_anchor), Some(prior)) =>
      match @ev.verify_soundness_history_append_only(repo_anchor, prior) {
        Ok(_) => ()
        Err(e) =>
          return Err(
            "Q11-24/25[prior-anchor-mismatch]: prior ledger does not extend tracked repo anchor (" +
            e.to_string() +
            ")",
          )
      }
    _ => ()
  }

  // Rule 3: when --expected-prior-head is pinned, strictly require exact prior head match
  if expected_prior_head != "" {
    match effective_prior {
      None =>
        return Err(
          "Q11-24/25[prior-head-mismatch]: missing prior ledger for expected head '" +
          expected_prior_head +
          "'",
        )
      Some(prior) =>
        if prior.head_sha256 != expected_prior_head {
          return Err(
            "Q11-24/25[prior-head-mismatch]: expected prior head '" +
            expected_prior_head +
            "' but got '" +
            prior.head_sha256 +
            "'",
          )
        }
    }
  }

  // Rule 4 (W3-05): For EVERY non-builtin run when --expected-prior-head is omitted:
  // - Against a genesis repo anchor: reject ANY ledger run unless --bootstrap-genesis
  //   is set AND BOTH prior and current are genesis! (Dual-genesis without flag ->
  //   unpinned-genesis-rollback; any nonempty ledger against genesis anchor without
  //   --expected-prior-head -> unpinned-prior-head!)
  // - Against a nonempty tracked repo checkpoint (head != "genesis"): require
  //   prior.head_sha256 == repo_anchor.head_sha256 (earlier rollback is already
  //   rejected by Rule 2 with prior-anchor-mismatch; drifting ahead unpinned ->
  //   unpinned-prior-head!).
  if !is_pure_builtin_fixture && expected_prior_head == "" {
    match (repo_anchor_opt, effective_prior, current_opt) {
      (Some(repo_anchor), Some(prior), Some(curr)) =>
        if q11_cli_is_genesis_ledger(repo_anchor) {
          if q11_cli_is_genesis_ledger(prior) && q11_cli_is_genesis_ledger(curr) {
            if !bootstrap_genesis {
              return Err(
                "Q11-24/25[unpinned-genesis-rollback]: dual-genesis soundness ledgers require explicit --expected-prior-head genesis or --bootstrap-genesis",
              )
            }
          } else {
            return Err(
              "Q11-24/25[unpinned-prior-head]: non-genesis soundness ledger run against a genesis repo anchor requires explicit --expected-prior-head <64-hex|genesis>",
            )
          }
        } else if prior.head_sha256 != repo_anchor.head_sha256 {
          return Err(
            "Q11-24/25[unpinned-prior-head]: prior ledger head '" +
            prior.head_sha256 +
            "' differs from tracked repo checkpoint '" +
            repo_anchor.head_sha256 +
            "' without explicit --expected-prior-head",
          )
        }
      _ => ()
    }
  }

  Ok(effective_prior)
}

///|
fn q11_cli_json_str(s : String) -> String {
  @ev.json_string(s)
}

///|
fn q11_cli_json_str_arr(items : Array[String]) -> String {
  @ev.json_string_array(items)
}

///|
fn q11_cli_parse_modules_json(
  raw : String,
) -> Result[Array[@checker.ModuleImportSpec], String] {
  let j = @json.parse(raw, reject_duplicate_keys=true) catch {
    e => return Err("invalid-modules-json: " + e.to_string())
  }
  let arr = match j {
    Array(xs) => xs
    Object(m) =>
      match m.get("modules") {
        Some(Array(xs)) => xs
        _ => return Err("invalid-modules-json: expected array or {modules:[...]}")
      }
    _ => return Err("invalid-modules-json: expected array or object")
  }
  let out : Array[@checker.ModuleImportSpec] = []
  for item in arr {
    let obj = match item {
      Object(m) => m
      _ => return Err("invalid-modules-json: module entry must be object")
    }
    let name = match obj.get("module_name") {
      Some(String(s)) => trim_str(s)
      _ => return Err("invalid-modules-json: missing module_name")
    }
    let role_s = match obj.get("role") {
      Some(String(s)) => trim_str(s)
      _ => return Err("invalid-modules-json: missing role for " + name)
    }
    let role = match @checker.MarsModuleRole::parse(role_s) {
      Some(r) => r
      None => return Err("invalid-modules-json: unknown role '" + role_s + "'")
    }
    let imports : Array[String] = []
    match obj.get("imports") {
      Some(Array(xs)) =>
        for x in xs {
          match x {
            String(s) => imports.push(s)
            _ => return Err("invalid-modules-json: imports must be strings")
          }
        }
      None => ()
      _ => return Err("invalid-modules-json: imports must be array")
    }
    out.push({ module_name: name, role, imports })
  }
  Ok(out)
}

///|
fn q11_cli_format_link_result_json(
  res : @checker.ReleaseLinkResult,
  tree_oid : String,
  dirty_count : Int,
  verify_res : @checker.LinkReceiptValidationResult?,
  output_path : String,
) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string("{\"command\":\"link-release\",\"verdict\":")
  sb.write_string(q11_cli_json_str(res.verdict.to_wire_string()))
  sb.write_string(",\"ok\":")
  sb.write_string(if res.verdict == @checker.Passed { "true" } else { "false" })
  sb.write_string(",\"release_target\":")
  sb.write_string(q11_cli_json_str(res.release_target))
  sb.write_string(",\"tree\":")
  sb.write_string(q11_cli_json_str(tree_oid))
  sb.write_string(",\"dirty_count\":")
  sb.write_string(dirty_count.to_string())
  sb.write_string(",\"traversed_rows\":")
  sb.write_string(q11_cli_json_str_arr(res.traversed_rows))
  sb.write_string(",\"skipped_unselected_members\":")
  sb.write_string(q11_cli_json_str_arr(res.skipped_unselected_members))
  sb.write_string(",\"unsatisfied_obligation_paths\":[")
  for i = 0; i < res.unsatisfied_obligation_paths.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(q11_cli_json_str_arr(res.unsatisfied_obligation_paths[i]))
  }
  sb.write_string("],\"leftover_premises\":")
  sb.write_string(q11_cli_json_str_arr(res.leftover_premises))
  sb.write_string(",\"active_named_assumptions\":")
  sb.write_string(q11_cli_json_str_arr(res.active_named_assumptions))
  sb.write_string(",\"used_backends\":")
  sb.write_string(q11_cli_json_str_arr(res.used_backends))
  sb.write_string(",\"contract_digest_ok\":")
  sb.write_string(if res.contract_digest_gate.ok { "true" } else { "false" })
  sb.write_string(",\"soundness_gate_ok\":")
  sb.write_string(if res.soundness_gate_ok { "true" } else { "false" })
  sb.write_string(",\"blocking_soundness_faults\":")
  sb.write_string(q11_cli_json_str_arr(res.blocking_soundness_faults))
  sb.write_string(",\"error_codes\":")
  sb.write_string(q11_cli_json_str_arr(res.error_codes))
  match res.link_receipt {
    Some(r) => {
      sb.write_string(",\"link_receipt_sha256\":")
      sb.write_string(q11_cli_json_str(r.receipt_sha256()))
    }
    None => sb.write_string(",\"link_receipt_sha256\":\"\"")
  }
  if output_path != "" {
    sb.write_string(",\"output_path\":")
    sb.write_string(q11_cli_json_str(output_path))
  }
  match verify_res {
    Some(vr) => {
      sb.write_string(",\"receipt_validation\":{\"ok\":")
      sb.write_string(if vr.ok { "true" } else { "false" })
      sb.write_string(",\"verdict\":")
      sb.write_string(q11_cli_json_str(vr.verdict.to_wire_string()))
      sb.write_string(",\"violations\":")
      sb.write_string(q11_cli_json_str_arr(vr.violations))
      sb.write_char('}')
    }
    None => ()
  }
  sb.write_char('}')
  sb.to_string()
}

///|
fn q11_cli_parse_expected_contracts_json(
  raw : String,
) -> Result[
  (Array[@checker.ExpectedContractDigest], Array[String], Array[String]),
  String,
] {
  let j = @json.parse(raw, reject_duplicate_keys=true) catch {
    e => return Err("invalid-expected-contracts-json: " + e.to_string())
  }
  let digests : Array[@checker.ExpectedContractDigest] = []
  let auths : Array[String] = []
  let issuers : Array[String] = []
  let parse_digest_arr = fn(xs : Array[Json]) -> Result[Unit, String] {
    for x in xs {
      match x {
        Object(dm) => {
          let sym = match dm.get("symbol_name") {
            Some(String(s)) => s
            _ => return Err("missing-field: expected_contract_digests.symbol_name")
          }
          let dig = match dm.get("expected_digest") {
            Some(String(s)) => s
            _ =>
              return Err(
                "missing-field: expected_contract_digests.expected_digest",
              )
          }
          digests.push({ symbol_name: sym, expected_digest: dig })
        }
        _ => return Err("invalid-field: expected_contract_digests item")
      }
    }
    Ok(())
  }
  match j {
    Array(xs) =>
      match parse_digest_arr(xs) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    Object(m) => {
      match m.get("expected_contract_digests") {
        Some(Array(xs)) =>
          match parse_digest_arr(xs) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
        None => ()
        _ => return Err("invalid-field: expected_contract_digests must be array")
      }
      match m.get("authorized_named_assumptions") {
        Some(Array(xs)) =>
          for x in xs {
            match x {
              String(s) => auths.push(s)
              _ =>
                return Err(
                  "invalid-field: authorized_named_assumptions must be strings",
                )
            }
          }
        None => ()
        _ => return Err("invalid-field: authorized_named_assumptions must be array")
      }
      match m.get("trusted_issuers") {
        Some(Array(xs)) =>
          for x in xs {
            match x {
              String(s) => issuers.push(s)
              _ => return Err("invalid-field: trusted_issuers must be strings")
            }
          }
        None => ()
        _ => return Err("invalid-field: trusted_issuers must be array")
      }
    }
    _ => return Err("invalid-expected-contracts-json: expected array or object")
  }
  Ok((digests, auths, issuers))
}

///|
fn q11_cli_parse_string_list_json(
  raw : String,
  field_name : String,
) -> Result[Array[String], String] {
  let j = @json.parse(raw, reject_duplicate_keys=true) catch {
    e => return Err("invalid-" + field_name + "-json: " + e.to_string())
  }
  let arr = match j {
    Array(xs) => xs
    Object(m) =>
      match m.get(field_name) {
        Some(Array(xs)) => xs
        _ =>
          return Err(
            "invalid-" +
            field_name +
            "-json: expected array or {" +
            field_name +
            ":[...]}",
          )
      }
    _ => return Err("invalid-" + field_name + "-json: expected array or object")
  }
  let out : Array[String] = []
  for x in arr {
    match x {
      String(s) => out.push(s)
      _ => return Err("invalid-" + field_name + "-json: items must be strings")
    }
  }
  Ok(out)
}

///|
/// SF90-08: Populate AttachmentStore for any declared receipt attachment whose
/// `name` is a safe relative path under `roots` when not already loaded from
/// `--attachments-dir` or `--attachment`. Stores raw disk bytes under the
/// declared `sha256` so Q01 `GateVerifier` cryptographically verifies both
/// SHA-256 and `byte_length` (yielding `AttachmentMissing` when absent and
/// `AttachmentDigestMismatch` when disk bytes differ).
fn q11_cli_populate_attachments_from_receipt(
  raw : Bytes,
  roots : Array[String],
  att : @ev.AttachmentStore,
) -> Unit {
  if raw.length() == 0 {
    return
  }
  let txt = @utf8.decode_lossy(raw)
  let parsed = @json.parse(txt) catch {
    _ => return
  }
  match parsed {
    Object(obj) =>
      match obj.get("attachments") {
        Some(Array(items)) =>
          for item in items {
            match item {
              Object(ao) => {
                let name = match ao.get("name") {
                  Some(String(s)) => trim_str(s)
                  _ => ""
                }
                let declared_sha = match ao.get("sha256") {
                  Some(String(s)) => trim_str(s).to_lower()
                  _ => ""
                }
                if q14_cli_is_safe_rel_path(name) &&
                  q11_cli_is_hex64(declared_sha) {
                  match att.get_raw(declared_sha) {
                    Some(_) => ()
                    None =>
                      for root in roots {
                        if root != "" {
                          let full = root + "/" + name
                          let ok_file = @fs.is_file(full) catch {
                            _ => false
                          }
                          if ok_file {
                            let bs = @fs.read_file_to_bytes(full) catch {
                              _ => b""
                            }
                            att.put_unverified_raw(declared_sha, bs)
                            break
                          }
                        }
                      }
                  }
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

///|
/// SF90-08: Load every file in `dir` into `att`, keying both by its actual
/// SHA-256 and (if the filename stem is a 64-hex SHA-256 that differs from the
/// actual content SHA-256) under that filename stem so Q01 `GateVerifier` reports
/// `AttachmentDigestMismatch` on tampered store files.
fn q11_cli_load_attachments_dir(
  dir : String,
  att : @ev.AttachmentStore,
) -> Result[Unit, String] {
  if dir == "" {
    return Ok(())
  }
  let entries = @fs.read_dir(dir) catch {
    e =>
      return Err(
        "cannot read --attachments-dir '" + dir + "': " + @debug.to_string(e),
      )
  }
  for name in entries {
    let full = dir + "/" + name
    if (@fs.is_file(full) catch { _ => false }) {
      let raw = @fs.read_file_to_bytes(full) catch {
        e =>
          return Err(
            "cannot read attachment '" + full + "': " + @debug.to_string(e),
          )
      }
      let actual_sha = @ev.sha256_bytes_hex(raw)
      att.put_unverified_raw(actual_sha, raw)
      let stem = match name.split_once(".") {
        Some((s, _)) => trim_str(s.to_owned()).to_lower()
        None => trim_str(name).to_lower()
      }
      if q11_cli_is_hex64(stem) && stem != actual_sha {
        att.put_unverified_raw(stem, raw)
      }
    }
  }
  Ok(())
}

///|
fn exec_link_release(args : Array[String]) -> (Int32, String) {
  let mut input_path = ""
  let mut fixture_name = ""
  let mut soundness_path = ""
  let mut prior_soundness_path = ""
  let mut expected_prior_head = ""
  let mut bootstrap_genesis = false
  let mut expected_contracts_path = ""
  let mut sealed_target_path = ""
  let mut authorized_assumptions_path = ""
  let trusted_receipt_paths : Array[String] = []
  let trusted_issuers_cli : Array[String] = []
  let expected_envelopes_cli : Array[(String, String)] = []
  let expected_foreign_contracts_cli : Array[(String, String)] = []
  let expected_checker_digests_cli : Array[String] = []
  let expected_toolchain_digests_cli : Array[String] = []
  let mut verify_receipt_path = ""
  let mut output_path = ""
  let mut toolchain_lock_opt = ""
  let lane_locks : Array[String] = []
  let attachments_dirs : Array[String] = []
  let attachment_files : Array[String] = []
  let reads_dirs : Array[String] = []
  let mut repo_root_hint = ""
  let mut tree_override = ""
  let mut dirty_override : Int? = None
  let mut require_clean = false
  let mut format = "text"
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--input" && i + 1 < args.length() {
      input_path = args[i + 1]
      i = i + 2
    } else if a == "--fixture" && i + 1 < args.length() {
      fixture_name = args[i + 1]
      i = i + 2
    } else if a == "--soundness-record" && i + 1 < args.length() {
      soundness_path = args[i + 1]
      i = i + 2
    } else if (a == "--prior-ledger" ||
      a == "--anchor-ledger" ||
      a == "--prior") &&
      i + 1 < args.length() {
      prior_soundness_path = args[i + 1]
      i = i + 2
    } else if a == "--expected-prior-head" && i + 1 < args.length() {
      match q11_cli_validate_expected_prior_head(args[i + 1]) {
        Ok(h) => expected_prior_head = h
        Err(msg) => return (2, msg)
      }
      i = i + 2
    } else if a == "--bootstrap-genesis" {
      bootstrap_genesis = true
      i = i + 1
    } else if a == "--expected-contracts" && i + 1 < args.length() {
      expected_contracts_path = args[i + 1]
      i = i + 2
    } else if a == "--sealed-target" && i + 1 < args.length() {
      sealed_target_path = args[i + 1]
      i = i + 2
    } else if a == "--authorized-assumptions" && i + 1 < args.length() {
      authorized_assumptions_path = args[i + 1]
      i = i + 2
    } else if a == "--trusted-receipt" && i + 1 < args.length() {
      trusted_receipt_paths.push(args[i + 1])
      i = i + 2
    } else if a == "--trusted-issuer" && i + 1 < args.length() {
      trusted_issuers_cli.push(args[i + 1])
      i = i + 2
    } else if a == "--expected-envelope" && i + 1 < args.length() {
      let raw_env = trim_str(args[i + 1])
      match raw_env.split_once("=") {
        Some((k, v)) => {
          let kt = trim_str(k.to_owned())
          let vt = trim_str(v.to_owned())
          if kt == "" || !q11_cli_is_hex64(vt) {
            return (
              2,
              "error: --expected-envelope must be '<key>=<64-hex-sha256>' or '<64-hex-sha256>'",
            )
          }
          expected_envelopes_cli.push((kt, vt))
        }
        None =>
          if q11_cli_is_hex64(raw_env) {
            expected_envelopes_cli.push(("", raw_env))
          } else {
            return (
              2,
              "error: --expected-envelope must be '<key>=<64-hex-sha256>' or '<64-hex-sha256>'",
            )
          }
      }
      i = i + 2
    } else if a == "--expected-foreign-contract" && i + 1 < args.length() {
      let raw_fc = trim_str(args[i + 1])
      match raw_fc.split_once("=") {
        Some((k, v)) => {
          let kt = trim_str(k.to_owned())
          let vt = trim_str(v.to_owned())
          if kt == "" || vt == "" || vt.to_lower() == "none" {
            return (
              2,
              "error: --expected-foreign-contract must be '<row_id>=<non-empty-foreign-contract-ref>'",
            )
          }
          expected_foreign_contracts_cli.push((kt, vt))
        }
        None =>
          return (
            2,
            "error: --expected-foreign-contract must be '<row_id>=<non-empty-foreign-contract-ref>'",
          )
      }
      i = i + 2
    } else if a == "--expected-checker-digest" && i + 1 < args.length() {
      let cd = trim_str(args[i + 1])
      if !@ev.is_valid_sha256_digest(cd) {
        return (
          2,
          "error: --expected-checker-digest must be a valid sha256 digest",
        )
      }
      expected_checker_digests_cli.push(cd)
      i = i + 2
    } else if a == "--expected-toolchain-digest" && i + 1 < args.length() {
      let td = trim_str(args[i + 1])
      if !@ev.is_valid_sha256_digest(td) {
        return (
          2,
          "error: --expected-toolchain-digest must be a valid sha256 digest",
        )
      }
      expected_toolchain_digests_cli.push(td)
      i = i + 2
    } else if a == "--verify-receipt" && i + 1 < args.length() {
      verify_receipt_path = args[i + 1]
      i = i + 2
    } else if (a == "--output" || a == "-o") && i + 1 < args.length() {
      output_path = args[i + 1]
      i = i + 2
    } else if a == "--toolchain-lock" && i + 1 < args.length() {
      toolchain_lock_opt = args[i + 1]
      i = i + 2
    } else if a == "--lane-lock" && i + 1 < args.length() {
      lane_locks.push(args[i + 1])
      i = i + 2
    } else if (a == "--attachments-dir" || a == "--artifact-store") &&
      i + 1 < args.length() {
      attachments_dirs.push(args[i + 1])
      i = i + 2
    } else if a == "--attachment" && i + 1 < args.length() {
      attachment_files.push(args[i + 1])
      i = i + 2
    } else if a == "--reads-dir" && i + 1 < args.length() {
      reads_dirs.push(args[i + 1])
      i = i + 2
    } else if a == "--repo-root" && i + 1 < args.length() {
      repo_root_hint = args[i + 1]
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_override = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--dirty-count" && i + 1 < args.length() {
      match t10_parse_nonneg_int(args[i + 1]) {
        Some(n) => dirty_override = Some(n)
        None => return (2, "error: invalid --dirty-count '" + args[i + 1] + "'")
      }
      i = i + 2
    } else if a == "--require-clean" {
      require_clean = true
      i = i + 1
    } else if a == "--format" && i + 1 < args.length() {
      format = args[i + 1]
      i = i + 2
    } else if a == "--help" || a == "-h" {
      return (
        0,
        "Usage: mars1 link-release (--input <graph.json> | --fixture <q11-26|q11-27|q11-28-pass|q11-28-mixed|q11-28-unlisted>) --soundness-record <ledger.json> --prior-ledger <anchor.json> [--expected-prior-head <64-hex|genesis>] [--bootstrap-genesis] [--expected-contracts <contracts.json>] [--sealed-target <sealed.json>] [--authorized-assumptions <auth.json>] [--trusted-receipt <receipt.json>]... [--trusted-issuer <id>]... [--expected-envelope <key=sha256|sha256>]... [--expected-foreign-contract <row_id=fc_ref>]... [--expected-checker-digest <hex>]... [--expected-toolchain-digest <tc:...>]... [--attachments-dir <dir>]... [--artifact-store <dir>]... [--attachment <file>]... [--reads-dir <dir>]... [--toolchain-lock <path>] [--lane-lock <path>]... [--verify-receipt <link_receipt.json>] [--output <link_receipt.json>] [--repo-root <dir>] [--tree <oid>] [--dirty-count <n>] [--require-clean] [--format json|text]",
      )
    } else {
      return (2, "error: unknown flag '" + a + "' for link-release")
    }
  }
  if format != "json" && format != "text" {
    return (2, "error: --format must be json or text")
  }
  if (input_path == "" && fixture_name == "") ||
    (input_path != "" && fixture_name != "") {
    return (
      2,
      "error: link-release requires exactly one of --input <graph.json> or --fixture <name>",
    )
  }
  let git_hint = if repo_root_hint != "" {
    repo_root_hint
  } else if input_path != "" {
    input_path
  } else {
    "."
  }
  let (resolved_repo_root, live_tree, live_dirty) = match
    q07_cli_resolve_and_verify_git(
      git_hint, tree_override, dirty_override, require_clean,
    ) {
    Ok(v) => v
    Err(e) => return (2, "error: " + e)
  }
  let base_req : @checker.ReleaseLinkRequest = if fixture_name != "" {
    match fixture_name {
      "q11-26" => @checker.q11_fixture_e4_failed_given_precedence(live_tree)
      "q11-27" => @checker.q11_fixture_e4_owed_given_unknown(live_tree)
      "q11-28-pass" =>
        @checker.q11_fixture_e4_authorized_assumption_pass(live_tree)
      "q11-28-mixed" =>
        @checker.q11_fixture_e4_authorized_assumption_mixed_owed(live_tree)
      "q11-28-unlisted" =>
        @checker.q11_fixture_e4_assumption_removed_from_list(live_tree)
      _ =>
        return (
          2,
          "error: unknown fixture '" +
          fixture_name +
          "' (expected q11-26|q11-27|q11-28-pass|q11-28-mixed|q11-28-unlisted)",
        )
    }
  } else {
    let raw = @fs.read_file_to_string(input_path) catch {
      _ => return (2, "error: cannot read input graph '" + input_path + "'")
    }
    match
      @checker.parse_release_link_request_json(
        raw,
        tree_oid=live_tree,
        dirty_count=live_dirty,
      ) {
      Ok(r) => r
      Err(e) => return (2, "error: " + e)
    }
  }
  let expected_contracts : Array[@checker.ExpectedContractDigest] = base_req.expected_contract_digests.copy()
  let expected_foreign_contracts : Array[(String, String)] = base_req.expected_foreign_contracts.copy()
  let expected_checker_digests : Array[String] = base_req.expected_checker_digests.copy()
  let expected_toolchain_digests : Array[String] = base_req.expected_toolchain_digests.copy()
  let auth_assumptions : Array[String] = base_req.authorized_named_assumptions.copy()
  let trusted_issuers : Array[String] = base_req.trusted_issuers.copy()
  let trusted_receipts : Array[String] = base_req.trusted_receipt_jsons.copy()
  let expected_envelopes : Array[(String, String)] = base_req.expected_receipt_envelopes.copy()

  if sealed_target_path != "" {
    let raw_st = @fs.read_file_to_string(sealed_target_path) catch {
      _ =>
        return (
          2,
          "error: cannot read --sealed-target '" + sealed_target_path + "'",
        )
    }
    match q11_cli_parse_expected_contracts_json(raw_st) {
      Ok((ds, aus, iss)) => {
        for d in ds {
          expected_contracts.push(d)
        }
        for au in aus {
          auth_assumptions.push(au)
        }
        for is_id in iss {
          trusted_issuers.push(is_id)
        }
      }
      Err(e) => return (2, "error: " + e)
    }
  }
  if expected_contracts_path != "" {
    let raw_ec = @fs.read_file_to_string(expected_contracts_path) catch {
      _ =>
        return (
          2,
          "error: cannot read --expected-contracts '" +
          expected_contracts_path +
          "'",
        )
    }
    match q11_cli_parse_expected_contracts_json(raw_ec) {
      Ok((ds, aus, iss)) => {
        for d in ds {
          expected_contracts.push(d)
        }
        for au in aus {
          auth_assumptions.push(au)
        }
        for is_id in iss {
          trusted_issuers.push(is_id)
        }
      }
      Err(e) => return (2, "error: " + e)
    }
  }
  if authorized_assumptions_path != "" {
    let raw_aa = @fs.read_file_to_string(authorized_assumptions_path) catch {
      _ =>
        return (
          2,
          "error: cannot read --authorized-assumptions '" +
          authorized_assumptions_path +
          "'",
        )
    }
    match
      q11_cli_parse_string_list_json(raw_aa, "authorized_named_assumptions") {
      Ok(aus) =>
        for au in aus {
          auth_assumptions.push(au)
        }
      Err(e) => return (2, "error: " + e)
    }
  }
  for rp in trusted_receipt_paths {
    let raw_tr = @fs.read_file_to_string(rp) catch {
      _ => return (2, "error: cannot read --trusted-receipt '" + rp + "'")
    }
    trusted_receipts.push(raw_tr)
  }
  for ti in trusted_issuers_cli {
    trusted_issuers.push(ti)
  }
  for ee in expected_envelopes_cli {
    expected_envelopes.push(ee)
  }
  for efc in expected_foreign_contracts_cli {
    expected_foreign_contracts.push(efc)
  }
  for ecd in expected_checker_digests_cli {
    expected_checker_digests.push(ecd)
  }
  for etd in expected_toolchain_digests_cli {
    expected_toolchain_digests.push(etd)
  }

  let is_pure_builtin_fixture = fixture_name != "" &&
    prior_soundness_path == "" &&
    soundness_path == ""
  let parsed_prior_opt : @ev.SoundnessRecordLedger? = if prior_soundness_path !=
    "" {
    let raw_prior = @fs.read_file_to_string(prior_soundness_path) catch {
      _ =>
        return (
          2,
          "error: cannot read --prior-ledger '" + prior_soundness_path + "'",
        )
    }
    match @ev.parse_soundness_record_json(raw_prior) {
      Ok(l) => Some(l)
      Err(e) => return (1, "error: " + e.to_string())
    }
  } else {
    base_req.prior_soundness_ledger
  }
  let current_ledger_opt : @ev.SoundnessRecordLedger? = if soundness_path != "" {
    let raw_sr = @fs.read_file_to_string(soundness_path) catch {
      _ =>
        return (
          2,
          "error: cannot read --soundness-record '" + soundness_path + "'",
        )
    }
    match @ev.parse_soundness_record_json(raw_sr) {
      Ok(ledger) => Some(ledger)
      Err(e) => return (1, "error: " + e.to_string())
    }
  } else {
    base_req.soundness_ledger
  }
  let prior_ledger_opt : @ev.SoundnessRecordLedger? = match
    q11_cli_load_and_verify_soundness_anchor(
      resolved_repo_root, parsed_prior_opt, current_ledger_opt, expected_prior_head,
      bootstrap_genesis, is_pure_builtin_fixture,
    ) {
    Ok(p) => p
    Err(anchor_err) =>
      if format == "json" {
        return (
          1,
          "{\"command\":\"link-release\",\"verdict\":\"failed\",\"ok\":false,\"release_target\":" +
          q11_cli_json_str(base_req.release_target) +
          ",\"tree\":" +
          q11_cli_json_str(live_tree) +
          ",\"dirty_count\":" +
          live_dirty.to_string() +
          ",\"soundness_gate_ok\":false,\"error_codes\":[" +
          q11_cli_json_str(anchor_err) +
          "],\"error\":" +
          q11_cli_json_str(anchor_err) +
          "}",
        )
      } else {
        return (1, "link-release verdict=failed error=" + anchor_err)
      }
  }
  let (measured_checker_digest, measured_toolchain_digest) = match
    q11_cli_measure_tool_digests(
      resolved_repo_root,
      live_tree,
      toolchain_lock_opt~,
      lane_locks~,
    ) {
    Ok(v) => v
    Err(e) => return (2, "error: " + e)
  }
  let req : @checker.ReleaseLinkRequest = {
    ..base_req,
    authorized_named_assumptions: auth_assumptions,
    expected_contract_digests: expected_contracts,
    expected_foreign_contracts,
    expected_checker_digests,
    expected_toolchain_digests,
    trusted_issuers,
    expected_receipt_envelopes: expected_envelopes,
    trusted_receipt_jsons: trusted_receipts,
    dirty_count: live_dirty,
    prior_soundness_ledger: prior_ledger_opt,
    soundness_ledger: current_ledger_opt,
    checker_digest: measured_checker_digest,
    toolchain_digest: measured_toolchain_digest,
  }
  // SF90-08: Populate verified AttachmentStore & ReadStore for EVERY linker
  // ingestion path (trusted_receipt_jsons, row evidence/discharge/witness JSONs).
  let att = @ev.AttachmentStore::new()
  for adir in attachments_dirs {
    match q11_cli_load_attachments_dir(adir, att) {
      Ok(_) => ()
      Err(e) => return (2, "error: " + e)
    }
  }
  for af in attachment_files {
    let raw_af = @fs.read_file_to_bytes(af) catch {
      _ => return (2, "error: cannot read --attachment '" + af + "'")
    }
    att.put_unverified_raw(@ev.sha256_bytes_hex(raw_af), raw_af)
  }
  let read_roots : Array[String] = []
  for rd in reads_dirs {
    if rd != "" {
      read_roots.push(rd)
    }
  }
  if resolved_repo_root != "" {
    read_roots.push(resolved_repo_root)
  }
  let rs = @ev.ReadStore::new()
  let all_receipt_jsons : Array[String] = []
  for rj in req.trusted_receipt_jsons {
    all_receipt_jsons.push(rj)
  }
  for row in req.rows {
    match row.evidence_receipt_json {
      Some(s) => all_receipt_jsons.push(s)
      None => ()
    }
    match row.foreign_discharge_receipt_json {
      Some(s) => all_receipt_jsons.push(s)
      None => ()
    }
    match row.item_witness_receipt_json {
      Some(s) => all_receipt_jsons.push(s)
      None => ()
    }
    match row.joint_given_witness_receipt_json {
      Some(s) => all_receipt_jsons.push(s)
      None => ()
    }
  }
  for rj in all_receipt_jsons {
    let rb = @utf8.encode(rj)
    q14_cli_populate_reads_from_receipt(rb, read_roots, rs)
    q11_cli_populate_attachments_from_receipt(rb, read_roots, att)
  }

  let res = @checker.link_release_target(
    req,
    attachment_store=Some(att),
    read_store=Some(rs),
  )
  if output_path != "" {
    match res.link_receipt {
      Some(rec) => {
        @fs.write_string_to_file(output_path, rec.to_canonical_json()) catch {
          _ =>
            return (
              2,
              "error: failed writing link receipt to '" + output_path + "'",
            )
        }
      }
      None =>
        return (
          1,
          "error: link_receipt was not created (invalid tree OID or envelope error)",
        )
    }
  }
  let verify_res : @checker.LinkReceiptValidationResult? = if verify_receipt_path !=
    "" {
    let raw_rec = @fs.read_file_to_string(verify_receipt_path) catch {
      _ =>
        return (
          2,
          "error: cannot read --verify-receipt '" + verify_receipt_path + "'",
        )
    }
    Some(
      @checker.validate_link_receipt_json(
        raw_rec,
        req,
        attachment_store=Some(att),
        read_store=Some(rs),
      ),
    )
  } else {
    None
  }
  let rc : Int32 = match verify_res {
    Some(vr) =>
      if !vr.ok {
        1
      } else if res.verdict == @checker.Passed {
        0
      } else if res.verdict == @checker.Unknown {
        3
      } else {
        1
      }
    None =>
      if res.verdict == @checker.Passed {
        0
      } else if res.verdict == @checker.Unknown {
        3
      } else {
        1
      }
  }
  if format == "json" {
    (
      rc,
      q11_cli_format_link_result_json(
        res, live_tree, live_dirty, verify_res, output_path,
      ),
    )
  } else {
    let sb = StringBuilder(capacity=256)
    sb.write_string("link-release target=")
    sb.write_string(res.release_target)
    sb.write_string(" verdict=")
    sb.write_string(res.verdict.to_wire_string())
    sb.write_string(" tree=")
    sb.write_string(live_tree)
    sb.write_string(" unsatisfied_paths=")
    sb.write_string(res.unsatisfied_obligation_paths.length().to_string())
    sb.write_string(" leftover_premises=")
    sb.write_string(res.leftover_premises.length().to_string())
    sb.write_string(" named_assumptions=")
    sb.write_string(res.active_named_assumptions.length().to_string())
    sb.write_string(" contract_digest_ok=")
    sb.write_string(if res.contract_digest_gate.ok { "true" } else { "false" })
    sb.write_string(" soundness_gate_ok=")
    sb.write_string(if res.soundness_gate_ok { "true" } else { "false" })
    (rc, sb.to_string())
  }
}

///|
fn exec_check_soundness_record(args : Array[String]) -> (Int32, String) {
  let mut ledger_path = ""
  let mut prior_path = ""
  let mut expected_prior_head = ""
  let mut bootstrap_genesis = false
  let used_backends : Array[String] = []
  let mut receipt_out = ""
  let mut toolchain_lock_opt = ""
  let lane_locks : Array[String] = []
  let mut repo_root_hint = ""
  let mut tree_override = ""
  let mut dirty_override : Int? = None
  let mut require_clean = false
  let mut format = "text"
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--ledger" && i + 1 < args.length() {
      ledger_path = args[i + 1]
      i = i + 2
    } else if (a == "--prior" ||
      a == "--prior-ledger" ||
      a == "--anchor-ledger") &&
      i + 1 < args.length() {
      prior_path = args[i + 1]
      i = i + 2
    } else if a == "--expected-prior-head" && i + 1 < args.length() {
      match q11_cli_validate_expected_prior_head(args[i + 1]) {
        Ok(h) => expected_prior_head = h
        Err(msg) => return (2, msg)
      }
      i = i + 2
    } else if a == "--bootstrap-genesis" {
      bootstrap_genesis = true
      i = i + 1
    } else if a == "--used-backend" && i + 1 < args.length() {
      used_backends.push(args[i + 1])
      i = i + 2
    } else if a == "--receipt-out" && i + 1 < args.length() {
      receipt_out = args[i + 1]
      i = i + 2
    } else if a == "--toolchain-lock" && i + 1 < args.length() {
      toolchain_lock_opt = args[i + 1]
      i = i + 2
    } else if a == "--lane-lock" && i + 1 < args.length() {
      lane_locks.push(args[i + 1])
      i = i + 2
    } else if a == "--repo-root" && i + 1 < args.length() {
      repo_root_hint = args[i + 1]
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_override = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--dirty-count" && i + 1 < args.length() {
      match t10_parse_nonneg_int(args[i + 1]) {
        Some(n) => dirty_override = Some(n)
        None => return (2, "error: invalid --dirty-count '" + args[i + 1] + "'")
      }
      i = i + 2
    } else if a == "--require-clean" {
      require_clean = true
      i = i + 1
    } else if a == "--format" && i + 1 < args.length() {
      format = args[i + 1]
      i = i + 2
    } else if a == "--help" || a == "-h" {
      return (
        0,
        "Usage: mars1 check-soundness-record --ledger <ledger.json> [--prior <prior.json>] [--expected-prior-head <64-hex|genesis>] [--bootstrap-genesis] [--used-backend <name>]... [--receipt-out <receipt.json>] [--repo-root <dir>] [--tree <oid>] [--dirty-count <n>] [--require-clean] [--format json|text]",
      )
    } else {
      return (2, "error: unknown flag '" + a + "' for check-soundness-record")
    }
  }
  if format != "json" && format != "text" {
    return (2, "error: --format must be json or text")
  }
  if ledger_path == "" {
    return (2, "error: check-soundness-record requires --ledger <ledger.json>")
  }
  let git_hint = if repo_root_hint != "" { repo_root_hint } else { "." }
  let (resolved_sr_root, live_tree, live_dirty) = match
    q07_cli_resolve_and_verify_git(
      git_hint, tree_override, dirty_override, require_clean,
    ) {
    Ok(v) => v
    Err(e) => return (2, "error: " + e)
  }
  let raw_ledger = @fs.read_file_to_string(ledger_path) catch {
    _ => return (2, "error: cannot read --ledger '" + ledger_path + "'")
  }
  let ledger = match @ev.parse_soundness_record_json(raw_ledger) {
    Ok(l) => l
    Err(e) =>
      if format == "json" {
        return (
          1,
          "{\"command\":\"check-soundness-record\",\"ok\":false,\"verdict\":\"failed\",\"error\":" +
          q11_cli_json_str(e.to_string()) +
          "}",
        )
      } else {
        return (1, "check-soundness-record verdict=failed error=" + e.to_string())
      }
  }
  let mut history_ok = false
  let mut history_err = ""
  let mut prior_ledger_opt : @ev.SoundnessRecordLedger? = None
  let parsed_prior_opt : @ev.SoundnessRecordLedger? = if prior_path != "" {
    let raw_prior = @fs.read_file_to_string(prior_path) catch {
      _ => return (2, "error: cannot read --prior '" + prior_path + "'")
    }
    match @ev.parse_soundness_record_json(raw_prior) {
      Ok(pl) => Some(pl)
      Err(e) => {
        history_err = e.to_string()
        None
      }
    }
  } else {
    None
  }
  if history_err == "" {
    match
      q11_cli_load_and_verify_soundness_anchor(
        resolved_sr_root,
        parsed_prior_opt,
        Some(ledger),
        expected_prior_head,
        bootstrap_genesis,
        false,
      ) {
      Err(anchor_err) => {
        history_ok = false
        history_err = anchor_err
      }
      Ok(None) => {
        history_ok = false
        history_err = "Q11-24/25[missing-soundness-history]: --prior / --prior-ledger / --anchor-ledger is mandatory"
      }
      Ok(Some(prior_ledger)) => {
        prior_ledger_opt = Some(prior_ledger)
        match @ev.verify_append_only_extension(prior_ledger, ledger) {
          Ok(_) => history_ok = true
          Err(e) => {
            history_ok = false
            history_err = e.to_string()
          }
        }
      }
    }
  }
  let gate = @ev.check_release_gate_soundness_anchored(
    prior=prior_ledger_opt,
    next=Some(ledger),
    used_backends~,
  )
  let overall_ok = history_ok && gate.allowed
  let verdict_s = if overall_ok { "passed" } else { "failed" }
  let mut rec_sha = ""
  if receipt_out != "" {
    let (measured_chk, measured_tc) = match
      q11_cli_measure_tool_digests(
        resolved_sr_root,
        live_tree,
        toolchain_lock_opt~,
        lane_locks~,
      ) {
      Ok(v) => v
      Err(e) => return (2, "error: " + e)
    }
    match
      @ev.issue_soundness_check_receipt_v2(
        ledger,
        used_backends,
        tree=live_tree,
        dirty_count=live_dirty,
        row="Q11_25",
        checker_digest=measured_chk,
        toolchain_digest=measured_tc,
        issuer={ id: "mars-soundness-cli", role: @ev.BackendLane },
        provenance={
          started_at: "2026-12-19T00:00:00Z",
          finished_at: "2026-12-19T00:00:01Z",
          exit_code: if overall_ok { 0 } else { 1 },
          tool: "mars1",
          command: ["mars1", "check-soundness-record"],
          host: "local",
        },
      ) {
      Ok(r) => {
        rec_sha = r.receipt_sha256()
        @fs.write_string_to_file(receipt_out, r.to_canonical_json()) catch {
          _ =>
            return (
              2,
              "error: failed writing soundness receipt to '" +
              receipt_out +
              "'",
            )
        }
      }
      Err(e) =>
        return (
          1,
          "error: failed issuing soundness receipt: " + @debug.to_string(e),
        )
    }
  }
  let rc : Int32 = if overall_ok { 0 } else { 1 }
  if format == "json" {
    let blocking_ids : Array[String] = []
    for f in gate.blocking_faults {
      blocking_ids.push(f.entry_id + ":" + f.backend + ":" + f.kind.as_str())
    }
    let unused_ids : Array[String] = []
    for f in gate.unused_backend_open_faults {
      unused_ids.push(f.entry_id + ":" + f.backend + ":" + f.kind.as_str())
    }
    let sb = StringBuilder(capacity=384)
    sb.write_string("{\"command\":\"check-soundness-record\",\"ok\":")
    sb.write_string(if overall_ok { "true" } else { "false" })
    sb.write_string(",\"verdict\":")
    sb.write_string(q11_cli_json_str(verdict_s))
    sb.write_string(",\"tree\":")
    sb.write_string(q11_cli_json_str(live_tree))
    sb.write_string(",\"dirty_count\":")
    sb.write_string(live_dirty.to_string())
    sb.write_string(",\"entry_count\":")
    sb.write_string(ledger.entries.length().to_string())
    sb.write_string(",\"head_sha256\":")
    sb.write_string(q11_cli_json_str(ledger.head_sha256))
    sb.write_string(",\"history_append_only_ok\":")
    sb.write_string(if history_ok { "true" } else { "false" })
    sb.write_string(",\"history_error\":")
    sb.write_string(q11_cli_json_str(history_err))
    sb.write_string(",\"used_backends\":")
    sb.write_string(q11_cli_json_str_arr(gate.used_backends))
    sb.write_string(",\"blocking_faults\":")
    sb.write_string(q11_cli_json_str_arr(blocking_ids))
    sb.write_string(",\"unused_backend_open_faults\":")
    sb.write_string(q11_cli_json_str_arr(unused_ids))
    if rec_sha != "" {
      sb.write_string(",\"receipt_sha256\":")
      sb.write_string(q11_cli_json_str(rec_sha))
    }
    sb.write_char('}')
    (rc, sb.to_string())
  } else {
    (
      rc,
      "check-soundness-record verdict=" +
      verdict_s +
      " entries=" +
      ledger.entries.length().to_string() +
      " history_ok=" +
      (if history_ok { "true" } else { "false" }) +
      " blocking_faults=" +
      gate.blocking_faults.length().to_string() +
      " unused_open_faults=" +
      gate.unused_backend_open_faults.length().to_string(),
    )
  }
}

///|
fn exec_run_ci_fault_suite(args : Array[String]) -> (Int32, String) {
  let mut suite = "all"
  let mut expected_tsv_path = ""
  let mut modules_path = ""
  let mut mars_file_path = ""
  let mut inject_unguarded = ""
  let mut inject_poisoned_cache = false
  let mut repo_root_hint = ""
  let mut tree_override = ""
  let mut dirty_override : Int? = None
  let mut require_clean = false
  let mut format = "text"
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--suite" && i + 1 < args.length() {
      suite = args[i + 1]
      i = i + 2
    } else if a == "--expected-tsv" && i + 1 < args.length() {
      expected_tsv_path = args[i + 1]
      i = i + 2
    } else if a == "--modules" && i + 1 < args.length() {
      modules_path = args[i + 1]
      i = i + 2
    } else if a == "--mars-file" && i + 1 < args.length() {
      mars_file_path = args[i + 1]
      i = i + 2
    } else if a == "--inject-unguarded" && i + 1 < args.length() {
      inject_unguarded = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--inject-poisoned-cache" {
      inject_poisoned_cache = true
      i = i + 1
    } else if a == "--repo-root" && i + 1 < args.length() {
      repo_root_hint = args[i + 1]
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_override = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--dirty-count" && i + 1 < args.length() {
      match t10_parse_nonneg_int(args[i + 1]) {
        Some(n) => dirty_override = Some(n)
        None => return (2, "error: invalid --dirty-count '" + args[i + 1] + "'")
      }
      i = i + 2
    } else if a == "--require-clean" {
      require_clean = true
      i = i + 1
    } else if a == "--format" && i + 1 < args.length() {
      format = args[i + 1]
      i = i + 2
    } else if a == "--help" || a == "-h" {
      return (
        0,
        "Usage: mars1 run-ci-fault-suite [--suite all|planted-faults|forged-honest|cached-vs-fresh|module-isolation] [--expected-tsv <path>] [--mars-file <path.mars>] [--modules <modules.json>] [--inject-unguarded <fault_id>] [--inject-poisoned-cache] [--repo-root <dir>] [--tree <oid>] [--dirty-count <n>] [--require-clean] [--format json|text]",
      )
    } else {
      return (2, "error: unknown flag '" + a + "' for run-ci-fault-suite")
    }
  }
  if format != "json" && format != "text" {
    return (2, "error: --format must be json or text")
  }
  if suite != "all" &&
    suite != "planted-faults" &&
    suite != "forged-honest" &&
    suite != "cached-vs-fresh" &&
    suite != "module-isolation" {
    return (
      2,
      "error: --suite must be all, planted-faults, forged-honest, cached-vs-fresh, or module-isolation",
    )
  }
  let git_hint = if repo_root_hint != "" { repo_root_hint } else { "." }
  let (_, live_tree, live_dirty) = match
    q07_cli_resolve_and_verify_git(
      git_hint, tree_override, dirty_override, require_clean,
    ) {
    Ok(v) => v
    Err(e) => return (2, "error: " + e)
  }
  let run_pf = suite == "all" || suite == "planted-faults"
  let run_fh = suite == "all" || suite == "forged-honest"
  let run_cf = suite == "all" || suite == "cached-vs-fresh"
  let run_mi = suite == "all" || suite == "module-isolation"

  let mut overall_ok = true
  let all_violations : Array[String] = []
  let mut pf_count = 0
  let mut pf_ok = true
  if run_pf {
    let tsv = if expected_tsv_path != "" {
      @fs.read_file_to_string(expected_tsv_path) catch {
        _ =>
          return (
            2,
            "error: cannot read --expected-tsv '" + expected_tsv_path + "'",
          )
      }
    } else {
      @checker.default_q11_expected_tsv()
    }
    let matrix = @checker.default_q11_planted_fault_matrix()
    if inject_unguarded != "" {
      matrix.push({
        fault_id: inject_unguarded,
        description: "CLI-injected unguarded planted fault",
        kind: @checker.MissingAssumedPropWitness,
      })
    }
    let rep = @checker.run_planted_fault_matrix(matrix, tsv, live_tree)
    pf_count = rep.fault_count
    pf_ok = rep.ok
    if !rep.ok {
      overall_ok = false
      for v in rep.violations {
        all_violations.push(v)
      }
    }
  }

  let mut fh_ok = true
  let mut fh_cases = 0
  if run_fh {
    let rep = @checker.run_forged_and_honest_verifier_suite(live_tree)
    fh_ok = rep.ok
    fh_cases = rep.cases.length()
    if !rep.ok {
      overall_ok = false
      for v in rep.violations {
        all_violations.push(v)
      }
    }
  }

  let mut cf_ok = true
  let mut cf_obligations = 0
  let mut cf_cache_hits = 0
  let mut cf_cache_invalidations = 0
  if run_cf {
    let rep = @checker.run_cached_against_fresh_oracle(
      live_tree,
      inject_stale_cache_poisoning=inject_poisoned_cache,
    )
    cf_ok = rep.ok
    cf_obligations = rep.obligation_count
    cf_cache_hits = rep.cache_hits
    cf_cache_invalidations = rep.cache_invalidations
    if !rep.ok {
      overall_ok = false
      for v in rep.violations {
        all_violations.push(v)
      }
    }
  }

  let mut mi_ok = true
  if run_mi {
    if mars_file_path != "" {
      // W3-06: Exercise real MARS module loader + checker + isolation on disk
      match parse_mars_file_res(mars_file_path) {
        Err(e) => {
          mi_ok = false
          overall_ok = false
          all_violations.push("mars-load-error: " + e)
        }
        Ok(doc) => {
          let (ctx, _) = build_check_context_full(
            mars_file_path, doc, true, None,
          )
          let check_res = @checker.check_document(doc, ctx)
          if !check_res.ok {
            mi_ok = false
            overall_ok = false
            all_violations.push(
              "mars-check-error: diagnostics=" +
              check_res.diagnostics.length().to_string(),
            )
          }
          let rep = @checker.check_mars_document_module_isolation(
            doc,
            ctx.imported_modules,
          )
          if !rep.ok {
            mi_ok = false
            overall_ok = false
            for v in rep.violations {
              all_violations.push(v)
            }
          }
        }
      }
    } else if modules_path != "" {
      let raw_m = @fs.read_file_to_string(modules_path) catch {
        _ =>
          return (2, "error: cannot read --modules '" + modules_path + "'")
      }
      let mods = match q11_cli_parse_modules_json(raw_m) {
        Ok(ms) => ms
        Err(e) => return (2, "error: " + e)
      }
      let rep = @checker.check_module_import_isolation(mods)
      mi_ok = rep.ok
      if !rep.ok {
        overall_ok = false
        for v in rep.violations {
          all_violations.push(v)
        }
      }
    } else {
      // W3-06: Default module-isolation suite exercises the REAL on-disk MARS
      // loader (`parse_mars_file_res` + `build_check_context_full` + `check_document`
      // + `check_mars_document_module_isolation`) on BOTH:
      //   1. Honest proof module importing statement module -> MUST pass
      //   2. Forbidden statement module importing proof module -> MUST fail with module-isolation-error
      match host_mkdtemp("mars-q11-mi-") {
        None => {
          mi_ok = false
          overall_ok = false
          all_violations.push("module-isolation-tempdir-failed")
        }
        Some(tmp_dir) => {
          let stmt_path = tmp_dir + "/core_statements.mars"
          let proof_path = tmp_dir + "/contract_proofs.mars"
          let bad_stmt_path = tmp_dir + "/bad_statements.mars"
          let stmt_src =
            #|mars 1.0
            #|module CoreStatements version 1.0.0
            #|requirement R_CORE:
            #|  status open
            #|  intent "Core contract statement"
            #|end
            #|
          let stmt_sha = @syntax.parse_mars(stmt_path, stmt_src).source_sha256
          let proof_src = "mars 1.0\nmodule ContractProofs version 1.0.0\nimport st from \"core_statements.mars\" sha256 \"" +
            stmt_sha +
            "\"\nevidence P_CORE:\n  kind test\n  label design\nend\n"
          let proof_sha = @syntax.parse_mars(proof_path, proof_src).source_sha256
          let bad_stmt_src = "mars 1.0\nmodule BadStatements version 1.0.0\nimport pf from \"contract_proofs.mars\" sha256 \"" +
            proof_sha +
            "\"\nrequirement S_BAD:\n  status open\n  intent \"Statement illegally importing proof module\"\nend\n"
          let wrote_ok = try {
            @fs.write_string_to_file(stmt_path, stmt_src)
            @fs.write_string_to_file(proof_path, proof_src)
            @fs.write_string_to_file(bad_stmt_path, bad_stmt_src)
            true
          } catch {
            _ => false
          }
          if !wrote_ok {
            mi_ok = false
            overall_ok = false
            all_violations.push("module-isolation-fixture-write-failed")
          } else {
            // Case 1: Honest proof -> statement MUST pass
            match parse_mars_file_res(proof_path) {
              Err(e) => {
                mi_ok = false
                overall_ok = false
                all_violations.push("honest-mars-load-failed: " + e)
              }
              Ok(pdoc) => {
                let (pctx, _) = build_check_context_full(
                  proof_path, pdoc, true, None,
                )
                let pres = @checker.check_document(pdoc, pctx)
                let piso = @checker.check_mars_document_module_isolation(
                  pdoc,
                  pctx.imported_modules,
                )
                if !pres.ok || !piso.ok {
                  mi_ok = false
                  overall_ok = false
                  all_violations.push(
                    "honest-proof-to-statement-mars-rejected",
                  )
                }
              }
            }
            // Case 2: Forbidden statement -> proof MUST fail with module-isolation-error
            match parse_mars_file_res(bad_stmt_path) {
              Err(e) => {
                mi_ok = false
                overall_ok = false
                all_violations.push("bad-mars-load-failed: " + e)
              }
              Ok(bdoc) => {
                let (bctx, _) = build_check_context_full(
                  bad_stmt_path, bdoc, true, None,
                )
                let bres = @checker.check_document(bdoc, bctx)
                let biso = @checker.check_mars_document_module_isolation(
                  bdoc,
                  bctx.imported_modules,
                )
                if !bres.ok || biso.ok || biso.error_code != "module-isolation-error" {
                  mi_ok = false
                  overall_ok = false
                  all_violations.push(
                    "statement-to-proof-mars-not-rejected",
                  )
                }
              }
            }
          }
          host_rm_rf(tmp_dir)
        }
      }
    }
  }

  let verdict_s = if overall_ok { "passed" } else { "failed" }
  let rc : Int32 = if overall_ok { 0 } else { 1 }
  if format == "json" {
    let sb = StringBuilder(capacity=384)
    sb.write_string("{\"command\":\"run-ci-fault-suite\",\"suite\":")
    sb.write_string(q11_cli_json_str(suite))
    sb.write_string(",\"ok\":")
    sb.write_string(if overall_ok { "true" } else { "false" })
    sb.write_string(",\"verdict\":")
    sb.write_string(q11_cli_json_str(verdict_s))
    sb.write_string(",\"tree\":")
    sb.write_string(q11_cli_json_str(live_tree))
    sb.write_string(",\"dirty_count\":")
    sb.write_string(live_dirty.to_string())
    sb.write_string(",\"planted_faults\":{\"ran\":")
    sb.write_string(if run_pf { "true" } else { "false" })
    sb.write_string(",\"ok\":")
    sb.write_string(if pf_ok { "true" } else { "false" })
    sb.write_string(",\"fault_count\":")
    sb.write_string(pf_count.to_string())
    sb.write_string("},\"forged_honest\":{\"ran\":")
    sb.write_string(if run_fh { "true" } else { "false" })
    sb.write_string(",\"ok\":")
    sb.write_string(if fh_ok { "true" } else { "false" })
    sb.write_string(",\"boundaries\":")
    sb.write_string(fh_cases.to_string())
    sb.write_string("},\"cached_vs_fresh\":{\"ran\":")
    sb.write_string(if run_cf { "true" } else { "false" })
    sb.write_string(",\"ok\":")
    sb.write_string(if cf_ok { "true" } else { "false" })
    sb.write_string(",\"obligations\":")
    sb.write_string(cf_obligations.to_string())
    sb.write_string(",\"cache_hits\":")
    sb.write_string(cf_cache_hits.to_string())
    sb.write_string(",\"cache_invalidations\":")
    sb.write_string(cf_cache_invalidations.to_string())
    sb.write_string("},\"module_isolation\":{\"ran\":")
    sb.write_string(if run_mi { "true" } else { "false" })
    sb.write_string(",\"ok\":")
    sb.write_string(if mi_ok { "true" } else { "false" })
    sb.write_string("},\"violations\":")
    sb.write_string(q11_cli_json_str_arr(all_violations))
    sb.write_char('}')
    (rc, sb.to_string())
  } else {
    (
      rc,
      "run-ci-fault-suite suite=" +
      suite +
      " verdict=" +
      verdict_s +
      " planted_faults=" +
      pf_count.to_string() +
      " forged_honest_boundaries=" +
      fh_cases.to_string() +
      " cached_vs_fresh_obligations=" +
      cf_obligations.to_string() +
      " violations=" +
      all_violations.length().to_string(),
    )
  }
}
