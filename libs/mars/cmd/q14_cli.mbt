///|
/// Native CLI subcommands for T14 (`Q14-01`..`Q14-08`, `Q14-10`, `Q14-11`):
/// - `check-v1-freeze`: Enforces the immutable 121-ID v1.0.0 freeze gate
///   (`Q14-01`..`Q14-05`), reading the single on-disk minimum requirement set,
///   verifying it against an independently `libs/evidence` `GateVerifier`-verified
///   run-open `ReceiptV2` AND an out-of-band `--expected-min-set-sha256`,
///   checking release plan completeness, verifying every requirement ID's
///   `passed`/`proved` `ReceiptV2` on the exact live git `HEAD^{tree}` with
///   `dirty_count == 0` and real `toolchain.lock` digest, and refusing any credit
///   to disabled/stubbed/omitted paths.
/// - `check-v1-scope`: Enforces v1.0.0 scope checks:
///   - `--check-core-closure` (`Q14-11`): transitive MoonBit dependency closure
///     walk over shipped core modules (`moon.mod` + `moon.work` + `moon.pkg`),
///     rejecting any direct or transitive crypto/cardano edge.
///   - `--clean-install` (`Q14-06`): copies target package(s) into a fresh
///     cacheless staging directory (ZERO `.mooncakes` or `_build` copied!) and
///     runs `moon build --frozen --deny-warn`.
///   - `--check-crypto-pack-stages` (`Q14-07`): validates `silverfire-domain-pack/1`
///     6-stage crypto pipeline wireup (`stage-1`..`stage-6`) and chained `Gate`
///     `ReceiptV2`s via `GateVerifier` + `verify_gate_chain`.
///   - `--check-noncrypto-stages` (`Q14-08`): validates non-crypto example
///     zero-crypto-import rule and chained `stage-1`..`stage-4b` `Gate` receipts.
///   - `--check-stage5-ec` (`Q14-10`): inspects Stage 5 non-crypto kernel package
///     for non-empty bound EasyCrypt `.ec` functional specification governed by
///     `@proofs.non_crypto_stage5_easycrypt_spec_ok`.

///|
fn q14_cli_is_safe_rel_path(p : String) -> Bool {
  let t = trim_str(p)
  t != "" &&
  !t.has_prefix("/") &&
  !t.has_prefix("\\") &&
  !t.contains("..") &&
  !t.contains("\u0000")
}

///|
fn q14_cli_populate_reads_from_receipt(
  raw : Bytes,
  roots : Array[String],
  rs : @ev.ReadStore,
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
      match obj.get("reads") {
        Some(Array(items)) =>
          for item in items {
            match item {
              Object(ro) =>
                match ro.get("path") {
                  Some(String(p)) =>
                    if q14_cli_is_safe_rel_path(p) {
                      match rs.get_raw(p) {
                        Some(_) => ()
                        None =>
                          for root in roots {
                            if root != "" {
                              let full = root + "/" + p
                              let ok_file = @fs.is_file(full) catch {
                                _ => false
                              }
                              if ok_file {
                                let bs = @fs.read_file_to_bytes(full) catch {
                                  _ => b""
                                }
                                rs.put_unverified_raw(p, bs)
                                break
                              }
                            }
                          }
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
}

///|
fn q14_cli_populate_pack_contract_reads(
  pack_json : String,
  roots : Array[String],
  rs : @ev.ReadStore,
) -> Unit {
  let parsed = @json.parse(pack_json) catch {
    _ => return
  }
  match parsed {
    Object(obj) =>
      match obj.get("pipeline_stages") {
        Some(Array(stages)) =>
          for st in stages {
            match st {
              Object(so) =>
                match so.get("contract_path") {
                  Some(String(p)) =>
                    if q14_cli_is_safe_rel_path(p) {
                      match rs.get_raw(p) {
                        Some(_) => ()
                        None =>
                          for root in roots {
                            if root != "" {
                              let full = root + "/" + p
                              let ok_file = @fs.is_file(full) catch {
                                _ => false
                              }
                              if ok_file {
                                let bs = @fs.read_file_to_bytes(full) catch {
                                  _ => b""
                                }
                                rs.put_unverified_raw(p, bs)
                                break
                              }
                            }
                          }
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
}

///|
fn q14_cli_parse_issuer_spec(
  spec : String,
  registry : @ev.IssuerRegistry,
) -> Result[Unit, String] {
  match spec.split_once(":") {
    None =>
      Err(
        "invalid --trusted-issuer '" +
        spec +
        "' (expected coordinator:<id> or backend:<id>)",
      )
    Some((role_v, id_v)) => {
      let role = trim_str(role_v.to_owned()).to_lower()
      let id = trim_str(id_v.to_owned())
      if id == "" {
        return Err("empty issuer id in --trusted-issuer '" + spec + "'")
      }
      if role == "coordinator" || role == "master_coordinator" {
        registry.register_master_coordinator(id)
        Ok(())
      } else if role == "backend" || role == "backend_lane" {
        registry.register_backend_lane(id)
        Ok(())
      } else {
        Err(
          "unknown issuer role '" +
          role +
          "' in --trusted-issuer (expected coordinator or backend)",
        )
      }
    }
  }
}

///|
fn q14_cli_load_attachments_dir(
  dir : String,
  att : @ev.AttachmentStore,
  loaded_raws? : Array[Bytes]? = None,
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
      let sha = @ev.sha256_bytes_hex(raw)
      att.put_unverified_raw(sha, raw)
      match loaded_raws {
        Some(xs) => xs.push(raw)
        None => ()
      }
    }
  }
  Ok(())
}

///|
fn q14_cli_parse_plan_file(path : String) -> Result[Array[String], String] {
  let raw = @fs.read_file_to_string(path) catch {
    e => return Err("cannot read --plan '" + path + "': " + @debug.to_string(e))
  }
  let trimmed = trim_str(raw)
  if trimmed == "" {
    return Ok([])
  }
  if trimmed.has_prefix("[") || trimmed.has_prefix("{") {
    let j = @json.parse(trimmed, reject_duplicate_keys=true) catch {
      e => return Err("invalid JSON in --plan '" + path + "': " + e.to_string())
    }
    let arr = match j {
      Array(xs) => xs
      Object(m) =>
        match m.get("requirement_ids") {
          Some(Array(xs)) => xs
          _ =>
            match m.get("ids") {
              Some(Array(xs)) => xs
              _ =>
                return Err(
                  "invalid JSON --plan: expected array or {requirement_ids:[...]}",
                )
            }
        }
      _ => return Err("invalid JSON --plan: expected array or object")
    }
    let out : Array[String] = []
    for item in arr {
      match item {
        String(s) => out.push(trim_str(s))
        _ => return Err("invalid JSON --plan: IDs must be strings")
      }
    }
    Ok(out)
  } else {
    let out : Array[String] = []
    for line_v in raw.split("\n") {
      let line = trim_str(line_v.to_owned())
      if line != "" && !line.has_prefix("#") {
        out.push(line)
      }
    }
    Ok(out)
  }
}

///|
/// Parse `<key>=<path>=<64-hex>` out-of-band receipt triple.
fn q14_cli_parse_receipt_triple(
  spec : String,
) -> Result[(String, String, String), String] {
  match spec.split_once("=") {
    None =>
      Err(
        "invalid receipt triple '" +
        spec +
        "' (expected <id>=<receipt_path>=<expected_envelope_sha256>)",
      )
    Some((id_v, rest_v)) => {
      let id = trim_str(id_v.to_owned())
      let rest = rest_v.to_owned()
      match rest.rev_find("=") {
        None =>
          Err(
            "invalid receipt triple '" +
            spec +
            "' (missing =<expected_envelope_sha256>)",
          )
        Some(idx) => {
          let path = trim_str(rest[:idx].to_owned())
          let env_sha = trim_str(rest[idx + 1:].to_owned())
          if id == "" || path == "" || env_sha == "" {
            Err("empty field in receipt triple '" + spec + "'")
          } else {
            Ok((id, path, env_sha))
          }
        }
      }
    }
  }
}

///|
fn q14_cli_parse_envelopes_tsv(
  path : String,
) -> Result[Array[(String, String)], String] {
  let raw = @fs.read_file_to_string(path) catch {
    e =>
      return Err(
        "cannot read --expected-envelopes '" +
        path +
        "': " +
        @debug.to_string(e),
      )
  }
  let out : Array[(String, String)] = []
  let seen : Map[String, Bool] = Map([])
  for line_v in raw.split("\n") {
    let line = trim_str(line_v.to_owned())
    if line == "" || line.has_prefix("#") {
      continue
    }
    let pair = match line.split_once("\t") {
      Some((a, b)) => Some((trim_str(a.to_owned()), trim_str(b.to_owned())))
      None =>
        match line.split_once("=") {
          Some((a, b)) => Some((trim_str(a.to_owned()), trim_str(b.to_owned())))
          None => None
        }
    }
    match pair {
      None =>
        return Err(
          "malformed line in --expected-envelopes '" + path + "': " + line,
        )
      Some((id, sha)) => {
        if id == "" || sha == "" {
          return Err(
            "empty id or digest in --expected-envelopes '" + path + "'",
          )
        }
        if seen.contains(id) {
          return Err(
            "Q14-04[duplicate-req-receipt]: duplicate ID '" +
            id +
            "' in --expected-envelopes",
          )
        }
        seen[id] = true
        out.push((id, sha))
      }
    }
  }
  Ok(out)
}

///|
fn q14_cli_resolve_toolchain_digest(
  toolchain_lock_opt : String,
  repo_root : String,
  lane_locks? : Array[String] = [],
) -> Result[String, String] {
  match t08_try_resolve_git_root(repo_root) {
    Some(git_root) =>
      match
        t08_load_git_bound_lock_set(
          git_root, toolchain_lock_opt, lane_locks, "Q14-14",
        ) {
        Ok(bound) => Ok(bound.toolchain_digest)
        Err(e) => Err(e)
      }
    None => {
      let lock_path = if toolchain_lock_opt != "" {
        toolchain_lock_opt
      } else {
        match t08_find_toolchain_lock(repo_root) {
          Some(p) => p
          None =>
            return Err(
              "cannot locate toolchain.lock from '" +
              repo_root +
              "' (pass --toolchain-lock <path>)",
            )
        }
      }
      t08_compute_toolchain_digest(lock_path, lane_locks~, repo_root~)
    }
  }
}

///|
/// `mars1 check-v1-freeze` (`Q14-01`..`Q14-05`).
fn exec_check_v1_freeze(args : Array[String]) -> (Int32, String) {
  let usage = "Usage: mars1 check-v1-freeze --min-req-set <file> --expected-min-set-sha256 <64-hex> --run-open <receipt.json> --expected-run-open-envelope <64-hex> --plan <file> --trusted-issuer <coordinator:id|backend:id>... [--trusted-receipt <req_id>=<path>=<64-hex>]... [--receipt-dir <dir> --expected-envelopes <trusted.tsv>] [--frozen-build-receipt <t08-receipt.json>]... [--disabled-path <path_id>=<req_id>]... [--stubbed-path <path_id>=<req_id>]... [--omitted-path <path_id>=<req_id>]... [--attachments-dir <dir>] [--toolchain-lock <path>] [--lane-lock <path>]... [--repo-root <dir>] [--tree <oid>] [--format json|text]"
  let mut min_req_set_path = ""
  let mut expected_min_set_sha256 = ""
  let mut run_open_path = ""
  let mut expected_run_open_env = ""
  let mut plan_path = ""
  let trusted_issuers : Array[String] = []
  let trusted_receipts : Array[String] = []
  let frozen_build_receipt_paths : Array[String] = []
  let mut receipt_dir = ""
  let mut expected_envelopes_path = ""
  let disabled_paths : Map[String, String] = Map([])
  let stubbed_paths : Map[String, String] = Map([])
  let omitted_paths : Map[String, String] = Map([])
  let mut attachments_dir = ""
  let mut reads_dir = ""
  let mut toolchain_lock = ""
  let lane_locks : Array[String] = []
  let mut repo_root = "."
  let mut tree_override = ""
  let mut json_mode = true

  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--help" || a == "-h" {
      return (0, usage)
    } else if a == "--min-req-set" && i + 1 < args.length() {
      min_req_set_path = args[i + 1]
      i = i + 2
    } else if a == "--expected-min-set-sha256" && i + 1 < args.length() {
      expected_min_set_sha256 = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--run-open" && i + 1 < args.length() {
      run_open_path = args[i + 1]
      i = i + 2
    } else if a == "--expected-run-open-envelope" && i + 1 < args.length() {
      expected_run_open_env = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--plan" && i + 1 < args.length() {
      plan_path = args[i + 1]
      i = i + 2
    } else if a == "--trusted-issuer" && i + 1 < args.length() {
      trusted_issuers.push(args[i + 1])
      i = i + 2
    } else if a == "--trusted-receipt" && i + 1 < args.length() {
      trusted_receipts.push(args[i + 1])
      i = i + 2
    } else if a == "--receipt-dir" && i + 1 < args.length() {
      receipt_dir = args[i + 1]
      i = i + 2
    } else if a == "--expected-envelopes" && i + 1 < args.length() {
      expected_envelopes_path = args[i + 1]
      i = i + 2
    } else if a == "--disabled-path" && i + 1 < args.length() {
      match args[i + 1].split_once("=") {
        Some((raw_pid, raw_rid)) => {
          let pid = trim_str(raw_pid.to_owned())
          let rid = trim_str(raw_rid.to_owned())
          if pid == "" || rid == "" {
            return (
              2,
              q07_cli_error_json(
                "check-v1-freeze",
                "Q14-05[malformed-path-mapping]",
                "--disabled-path requires non-empty <path_id>=<req_id>, got '" +
                args[i + 1] +
                "'",
              ),
            )
          }
          disabled_paths[rid] = pid
        }
        None =>
          return (
            2,
            q07_cli_error_json(
              "check-v1-freeze",
              "Q14-05[malformed-path-mapping]",
              "--disabled-path expects <path_id>=<req_id>",
            ),
          )
      }
      i = i + 2
    } else if a == "--stubbed-path" && i + 1 < args.length() {
      match args[i + 1].split_once("=") {
        Some((raw_pid, raw_rid)) => {
          let pid = trim_str(raw_pid.to_owned())
          let rid = trim_str(raw_rid.to_owned())
          if pid == "" || rid == "" {
            return (
              2,
              q07_cli_error_json(
                "check-v1-freeze",
                "Q14-05[malformed-path-mapping]",
                "--stubbed-path requires non-empty <path_id>=<req_id>, got '" +
                args[i + 1] +
                "'",
              ),
            )
          }
          stubbed_paths[rid] = pid
        }
        None =>
          return (
            2,
            q07_cli_error_json(
              "check-v1-freeze",
              "Q14-05[malformed-path-mapping]",
              "--stubbed-path expects <path_id>=<req_id>",
            ),
          )
      }
      i = i + 2
    } else if a == "--omitted-path" && i + 1 < args.length() {
      match args[i + 1].split_once("=") {
        Some((raw_pid, raw_rid)) => {
          let pid = trim_str(raw_pid.to_owned())
          let rid = trim_str(raw_rid.to_owned())
          if pid == "" || rid == "" {
            return (
              2,
              q07_cli_error_json(
                "check-v1-freeze",
                "Q14-05[malformed-path-mapping]",
                "--omitted-path requires non-empty <path_id>=<req_id>, got '" +
                args[i + 1] +
                "'",
              ),
            )
          }
          omitted_paths[rid] = pid
        }
        None =>
          return (
            2,
            q07_cli_error_json(
              "check-v1-freeze",
              "Q14-05[malformed-path-mapping]",
              "--omitted-path expects <path_id>=<req_id>",
            ),
          )
      }
      i = i + 2
    } else if a == "--attachments-dir" && i + 1 < args.length() {
      attachments_dir = args[i + 1]
      i = i + 2
    } else if a == "--frozen-build-receipt" && i + 1 < args.length() {
      frozen_build_receipt_paths.push(args[i + 1])
      i = i + 2
    } else if a == "--reads-dir" && i + 1 < args.length() {
      reads_dir = args[i + 1]
      i = i + 2
    } else if a == "--toolchain-lock" && i + 1 < args.length() {
      toolchain_lock = args[i + 1]
      i = i + 2
    } else if a == "--lane-lock" && i + 1 < args.length() {
      lane_locks.push(args[i + 1])
      i = i + 2
    } else if a == "--repo-root" && i + 1 < args.length() {
      repo_root = args[i + 1]
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_override = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--format" && i + 1 < args.length() {
      json_mode = trim_str(args[i + 1]).to_lower() != "text"
      i = i + 2
    } else if a == "--json" {
      json_mode = true
      i = i + 1
    } else {
      return (
        2,
        q07_cli_error_json(
          "check-v1-freeze",
          "unknown-arg",
          "unknown argument '" + a + "'",
        ),
      )
    }
  }

  if min_req_set_path == "" ||
    expected_min_set_sha256 == "" ||
    run_open_path == "" ||
    expected_run_open_env == "" ||
    plan_path == "" ||
    trusted_issuers.is_empty() {
    return (
      2,
      q07_cli_error_json(
        "check-v1-freeze",
        "missing-required-args",
        "required: --min-req-set, --expected-min-set-sha256, --run-open, --expected-run-open-envelope, --plan, and at least one --trusted-issuer",
      ),
    )
  }

  let (resolved_root, live_tree, live_dirty) = match
    q07_cli_resolve_and_verify_git(repo_root, tree_override, None, false) {
    Ok(v) => v
    Err(e) =>
      return (2, q07_cli_error_json("check-v1-freeze", "git-binding-failed", e))
  }
  let bound_lock = match
    t08_load_git_bound_lock_set(resolved_root, toolchain_lock, lane_locks, "Q14-14") {
    Ok(b) => b
    Err(e) => {
      if e.contains("[external-lock-mismatch]") {
        let out = if json_mode {
          let sb = StringBuilder(capacity=384)
          sb.write_string(
            "{\"command\":\"check-v1-freeze\",\"ok\":false,\"release_eligible\":false,\"verdict\":\"failed\",\"error_code\":\"Q14-14[external-lock-mismatch]\",\"tree\":",
          )
          sb.write_string(@ev.json_string(live_tree))
          sb.write_string(",\"dirty_count\":")
          sb.write_string(live_dirty.to_string())
          sb.write_string(
            ",\"verified_passed_count\":0,\"missing_or_failed_ids\":[\"Q14-14\",\"Q14-15\"],\"reasons\":",
          )
          sb.write_string(@ev.json_string_array([e]))
          sb.write_char('}')
          sb.to_string()
        } else {
          "check-v1-freeze: verdict=failed verified=0/0\n  reason: " + e
        }
        return (1, out)
      }
      return (
        2,
        q07_cli_error_json("check-v1-freeze", "toolchain-lock-error", e),
      )
    }
  }
  let tc_digest = bound_lock.toolchain_digest
  let lock_toml_raw = bound_lock.core_lock_toml
  let (expected_moon_binary_sha256, moon_binary_pin_error) = match
    @checker.parse_pinned_moon_binary_sha256(
      lock_toml_raw,
      arch=t08_detect_host_arch(),
    ) {
    Ok(pin) => (pin, "")
    Err(pin_err) => ("", pin_err)
  }
  let frozen_build_receipts : Array[@checker.FrozenBuildReceipt] = []
  for fbr_path in frozen_build_receipt_paths {
    let fbr_raw = @fs.read_file_to_string(fbr_path) catch {
      _ =>
        return (
          1,
          q07_cli_error_json(
            "check-v1-freeze",
            "SF90-07[frozen-build-receipt-unreadable]",
            "cannot read --frozen-build-receipt '" + fbr_path + "'",
          ),
        )
    }
    match @checker.decode_frozen_build_receipt_json(fbr_raw) {
      Ok(fbr) => frozen_build_receipts.push(fbr)
      Err(e) =>
        return (
          1,
          q07_cli_error_json(
            "check-v1-freeze",
            "SF90-07[frozen-build-receipt-invalid]",
            "invalid --frozen-build-receipt '" + fbr_path + "': " + e,
          ),
        )
    }
  }

  let issuers = @ev.IssuerRegistry::new()
  for spec in trusted_issuers {
    match q14_cli_parse_issuer_spec(spec, issuers) {
      Ok(_) => ()
      Err(e) =>
        return (2, q07_cli_error_json("check-v1-freeze", "invalid-issuer", e))
    }
  }
  let trust_cat = @ev.TrustCatalog::new(
    catalog_name="silverfire-v1-freeze",
    catalog_sha256=@ev.sha256_utf8_hex("silverfire-v1-freeze"),
  )
  let gv = @ev.GateVerifier::new(issuers~, trust_catalog=trust_cat)
  let att = @ev.AttachmentStore::new()
  match q14_cli_load_attachments_dir(attachments_dir, att) {
    Ok(_) => ()
    Err(e) =>
      return (2, q07_cli_error_json("check-v1-freeze", "attachments-error", e))
  }

  let min_set_bytes : Bytes? = if (@fs.is_file(min_req_set_path) catch {
      _ => false
    }) {
    Some(
      @fs.read_file_to_bytes(min_req_set_path) catch {
        _ => return (
          1,
          q07_cli_error_json(
            "check-v1-freeze",
            "Q14-01[missing-min-req-file]",
            "cannot read --min-req-set file",
          ),
        )
      },
    )
  } else {
    None
  }
  let run_open_bytes : Bytes? = if (@fs.is_file(run_open_path) catch {
      _ => false
    }) {
    Some(
      @fs.read_file_to_bytes(run_open_path) catch {
        _ => return (
          1,
          q07_cli_error_json(
            "check-v1-freeze",
            "Q14-01[run-open-receipt-unverified]",
            "cannot read --run-open file",
          ),
        )
      },
    )
  } else {
    None
  }
  let plan_ids = match q14_cli_parse_plan_file(plan_path) {
    Ok(ids) => ids
    Err(e) => return (2, q07_cli_error_json("check-v1-freeze", "plan-error", e))
  }

  let submissions : Array[@checker.V1RequirementReceiptSubmission] = []
  for triple in trusted_receipts {
    let (req_id, rpath, env_sha) = match q14_cli_parse_receipt_triple(triple) {
      Ok(v) => v
      Err(e) =>
        return (2, q07_cli_error_json("check-v1-freeze", "receipt-arg-error", e))
    }
    let raw = @fs.read_file_to_bytes(rpath) catch {
      _ => b""
    }
    let dis_pid = disabled_paths.get(req_id).unwrap_or("")
    let stub_pid = stubbed_paths.get(req_id).unwrap_or("")
    let omit_pid = omitted_paths.get(req_id).unwrap_or("")
    let pid = if dis_pid != "" {
      dis_pid
    } else if stub_pid != "" {
      stub_pid
    } else if omit_pid != "" {
      omit_pid
    } else {
      "active-lane"
    }
    submissions.push({
      expected_req_id: req_id,
      receipt_bytes: raw,
      expected_envelope_sha256: env_sha,
      path_id: pid,
      disabled: dis_pid != "",
      stubbed: stub_pid != "",
      omitted_from_active: omit_pid != "",
    })
  }

  if receipt_dir != "" || expected_envelopes_path != "" {
    if receipt_dir == "" || expected_envelopes_path == "" {
      return (
        2,
        q07_cli_error_json(
          "check-v1-freeze",
          "missing-envelopes",
          "--receipt-dir requires out-of-band --expected-envelopes <trusted.tsv>",
        ),
      )
    }
    let pairs = match q14_cli_parse_envelopes_tsv(expected_envelopes_path) {
      Ok(p) => p
      Err(e) =>
        return (1, q07_cli_error_json("check-v1-freeze", "envelopes-error", e))
    }
    for pair in pairs {
      let (req_id, env_sha) = pair
      let rpath = receipt_dir + "/" + req_id + ".json"
      let raw = @fs.read_file_to_bytes(rpath) catch {
        _ => b""
      }
      let dis_pid = disabled_paths.get(req_id).unwrap_or("")
      let stub_pid = stubbed_paths.get(req_id).unwrap_or("")
      let omit_pid = omitted_paths.get(req_id).unwrap_or("")
      let pid = if dis_pid != "" {
        dis_pid
      } else if stub_pid != "" {
        stub_pid
      } else if omit_pid != "" {
        omit_pid
      } else {
        "active-lane"
      }
      submissions.push({
        expected_req_id: req_id,
        receipt_bytes: raw,
        expected_envelope_sha256: env_sha,
        path_id: pid,
        disabled: dis_pid != "",
        stubbed: stub_pid != "",
        omitted_from_active: omit_pid != "",
      })
    }
  }

  // Bind --min-req-set unconditionally against committed git object
  // HEAD:spec/minimum-requirement-set.txt in resolved_root (W4-01).
  let (git_blob_rc, git_blob_bytes, _) = run_capture(
    ["git", "show", "HEAD:spec/minimum-requirement-set.txt"],
    resolved_root,
    [],
  )
  let committed_git_min_set_bytes : Bytes? = if git_blob_rc == 0 &&
    git_blob_bytes.length() > 0 {
    Some(git_blob_bytes)
  } else {
    None
  }

  // Populate ReadStore from trusted files under reads_dir / resolved_root so
  // GateVerifier cryptographically verifies every declared `reads[]` digest.
  let rs = @ev.ReadStore::new()
  let read_roots : Array[String] = []
  if reads_dir != "" {
    read_roots.push(reads_dir)
  }
  read_roots.push(resolved_root)
  match run_open_bytes {
    Some(rb) => q14_cli_populate_reads_from_receipt(rb, read_roots, rs)
    None => ()
  }
  for sub in submissions {
    q14_cli_populate_reads_from_receipt(sub.receipt_bytes, read_roots, rs)
  }

  let res = @checker.evaluate_v1_freeze_gate(
    min_set_bytes,
    run_open_bytes,
    expected_run_open_env,
    expected_min_set_sha256,
    plan_ids,
    submissions,
    live_tree,
    live_dirty,
    tc_digest,
    gv,
    att,
    read_store=Some(rs),
    committed_git_min_set_bytes~,
    require_committed_git_object=true,
    disabled_req_paths=disabled_paths,
    stubbed_req_paths=stubbed_paths,
    omitted_req_paths=omitted_paths,
    expected_moon_binary_sha256~,
    moon_binary_pin_error~,
    frozen_build_receipts~,
  )
  let norm_cli_expected = @ev.extract_sha256_hex(
    trim_str(expected_min_set_sha256),
  ).to_lower()
  let cli_anchor_ok = norm_cli_expected ==
    @checker.V1_CANONICAL_MIN_REQ_SET_SHA256 &&
    res.min_set_check.file_sha256 == @checker.V1_CANONICAL_MIN_REQ_SET_SHA256 &&
    res.min_set_check.req_ids.length() ==
    @checker.V1_CANONICAL_MIN_REQ_SET_COUNT
  let final_ok = res.ok && cli_anchor_ok

  if json_mode {
    let sb = StringBuilder(capacity=512)
    sb.write_string("{\"command\":\"check-v1-freeze\",\"ok\":")
    sb.write_string(if final_ok { "true" } else { "false" })
    sb.write_string(",\"verdict\":")
    sb.write_string(
      @ev.json_string(if final_ok { res.verdict.to_wire_string() } else { "failed" }),
    )
    sb.write_string(",\"canonical_anchor_sha256\":")
    sb.write_string(@ev.json_string(@checker.V1_CANONICAL_MIN_REQ_SET_SHA256))
    sb.write_string(",\"canonical_min_set_count\":")
    sb.write_string(@checker.V1_CANONICAL_MIN_REQ_SET_COUNT.to_string())
    sb.write_string(",\"tree\":")
    sb.write_string(@ev.json_string(live_tree))
    sb.write_string(",\"dirty_count\":")
    sb.write_string(live_dirty.to_string())
    sb.write_string(",\"toolchain_digest\":")
    sb.write_string(@ev.json_string(tc_digest))
    sb.write_string(",\"min_set_count\":")
    sb.write_string(res.min_set_check.req_ids.length().to_string())
    sb.write_string(",\"file_sha256\":")
    sb.write_string(@ev.json_string(res.min_set_check.file_sha256))
    sb.write_string(",\"expected_sha256\":")
    sb.write_string(@ev.json_string(res.min_set_check.expected_sha256))
    sb.write_string(",\"verified_passed_count\":")
    sb.write_string(res.verified_passed_ids.length().to_string())
    sb.write_string(",\"missing_plan_ids\":")
    sb.write_string(@ev.json_string_array(res.plan_check.missing_ids))
    sb.write_string(",\"missing_or_failed_ids\":")
    sb.write_string(@ev.json_string_array(res.missing_or_failed_ids))
    sb.write_string(",\"disabled_path_ids\":")
    sb.write_string(@ev.json_string_array(res.disabled_path_ids))
    sb.write_string(",\"reasons\":")
    sb.write_string(@ev.json_string_array(res.reasons))
    sb.write_char('}')
    (if final_ok { 0 } else { 1 }, sb.to_string())
  } else {
    let sb = StringBuilder()
    sb.write_string(
      "check-v1-freeze: verdict=" +
      (if final_ok { res.verdict.to_wire_string() } else { "failed" }) +
      " verified=" +
      res.verified_passed_ids.length().to_string() +
      "/" +
      res.min_set_check.req_ids.length().to_string(),
    )
    for r in res.reasons {
      sb.write_string("\n  - " + r)
    }
    (if final_ok { 0 } else { 1 }, sb.to_string())
  }
}

///|
fn q14_cli_collect_package_sources_rec(
  base_dir : String,
  rel_prefix : String,
  out : Array[(String, Bytes)],
  depth : Int,
  errors? : Array[String]? = None,
  max_depth? : Int = CMD_MAX_DISCOVERY_DEPTH,
) -> Unit {
  let record_err = fn(msg : String) {
    match errors {
      Some(errs) => errs.push(msg)
      None => ()
    }
  }
  if depth > max_depth {
    let cur = if rel_prefix == "" {
      base_dir
    } else {
      base_dir + "/" + rel_prefix
    }
    record_err(
      "Q14-11[incomplete-package-discovery]: package source discovery depth exceeded safety cap (" +
      max_depth.to_string() +
      ") at '" +
      cur +
      "'",
    )
    return
  }
  let cur = if rel_prefix == "" { base_dir } else { base_dir + "/" + rel_prefix }
  let entries = @fs.read_dir(cur) catch {
    e => {
      record_err(
        "Q14-11[incomplete-package-discovery]: failed to read directory '" +
        cur +
        "': " +
        @debug.to_string(e),
      )
      return
    }
  }
  for name in @ev.sort_strings_lex(entries.to_owned(), dedup=true) {
    if name == ".mooncakes" ||
      name == "_build" ||
      name == ".git" ||
      name == ".lake" ||
      name == "target" ||
      name == "node_modules" {
      continue
    }
    let rel = if rel_prefix == "" { name } else { rel_prefix + "/" + name }
    let full = base_dir + "/" + rel
    let is_d = @fs.is_dir(full) catch {
      e => {
        record_err(
          "Q14-11[incomplete-package-discovery]: failed to stat '" +
          full +
          "': " +
          @debug.to_string(e),
        )
        false
      }
    }
    if is_d {
      q14_cli_collect_package_sources_rec(
        base_dir,
        rel,
        out,
        depth + 1,
        errors~,
        max_depth~,
      )
    } else if (@fs.is_file(full) catch { _ => false }) {
      if name.has_suffix(".mbt") ||
        name.has_suffix(".mbtp") ||
        name.has_suffix(".mars") {
        let bs = @fs.read_file_to_bytes(full) catch {
          e => {
            record_err(
              "Q14-11[incomplete-package-discovery]: failed to read file '" +
              full +
              "': " +
              @debug.to_string(e),
            )
            continue
          }
        }
        out.push((rel, bs))
      }
    }
  }
}

///|
fn q14_cli_read_module_node(
  repo_root : String,
  rel_dir : String,
  errors? : Array[String]? = None,
) -> @checker.V1ModuleGraphNode? {
  let record_err = fn(msg : String) {
    match errors {
      Some(errs) => errs.push(msg)
      None => ()
    }
  }
  let abs_dir = if rel_dir == "." || rel_dir == "" {
    repo_root
  } else {
    repo_root + "/" + rel_dir
  }
  if !(@fs.is_dir(abs_dir) catch { _ => false }) {
    return None
  }
  let mod_dsl = abs_dir + "/moon.mod"
  let mod_json = abs_dir + "/moon.mod.json"
  let has_dsl = @fs.is_file(mod_dsl) catch { _ => false }
  let has_json = @fs.is_file(mod_json) catch { _ => false }
  if !has_dsl && !has_json {
    return None
  }
  let mod_txt = if has_dsl {
    @fs.read_file_to_string(mod_dsl) catch {
      e => {
        record_err(
          "Q14-11[incomplete-package-discovery]: failed to read '" +
          mod_dsl +
          "': " +
          @debug.to_string(e),
        )
        ""
      }
    }
  } else {
    @fs.read_file_to_string(mod_json) catch {
      e => {
        record_err(
          "Q14-11[incomplete-package-discovery]: failed to read '" +
          mod_json +
          "': " +
          @debug.to_string(e),
        )
        ""
      }
    }
  }
  let work_path = abs_dir + "/moon.work"
  let work_txt = if (@fs.is_file(work_path) catch { _ => false }) {
    @fs.read_file_to_string(work_path) catch {
      e => {
        record_err(
          "Q14-11[incomplete-package-discovery]: failed to read '" +
          work_path +
          "': " +
          @debug.to_string(e),
        )
        ""
      }
    }
  } else {
    ""
  }
  let pkg_txts : Array[String] = []
  let pkg_errs : Array[String] = []
  collect_moon_pkg_files_in_module_checked(abs_dir, true, pkg_txts, pkg_errs, 0)
  for pe in pkg_errs {
    record_err(pe)
  }
  let mname = if has_dsl {
    @checker.parse_moon_mod_manifest(rel_dir, mod_txt).name
  } else {
    let parsed = @json.parse(mod_txt) catch {
      _ => Json::null()
    }
    match parsed {
      Object(obj) =>
        match obj.get("name") {
          Some(String(s)) => trim_str(s)
          _ => ""
        }
      _ => ""
    }
  }
  Some({
    rel_dir,
    module_name: mname,
    moon_mod_content: mod_txt,
    moon_work_content: work_txt,
    moon_pkg_contents: pkg_txts,
  })
}

///|
fn q14_cli_scan_workspace_nodes(
  repo_root : String,
  extra_dirs : Array[String],
) -> (Array[@checker.V1ModuleGraphNode], Array[String]) {
  let out : Array[@checker.V1ModuleGraphNode] = []
  let errors : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  let queue : Array[String] = []
  let enqueue = fn(rel_dir : String) {
    let clean = trim_str(rel_dir)
    if clean != "" && !seen.contains(clean) {
      seen[clean] = true
      queue.push(clean)
    }
  }
  let libs_dir = repo_root + "/libs"
  if (@fs.is_dir(libs_dir) catch { _ => false }) {
    let lib_entries = @fs.read_dir(libs_dir) catch {
      e => {
        errors.push(
          "Q14-11[incomplete-package-discovery]: failed to read '" +
          libs_dir +
          "': " +
          @debug.to_string(e),
        )
        []
      }
    }
    for name in lib_entries {
      let rel = "libs/" + name
      if (@fs.is_dir(repo_root + "/" + rel) catch { _ => false }) {
        enqueue(rel)
      }
    }
  }
  enqueue("vendor/moonbitlang_x")
  for d in extra_dirs {
    enqueue(d)
  }
  let mut head = 0
  while head < queue.length() {
    let rel_dir = queue[head]
    head = head + 1
    match q14_cli_read_module_node(repo_root, rel_dir, errors=Some(errors)) {
      Some(n) => {
        out.push(n)
        for mem in @checker.parse_moon_work_members(n.moon_work_content) {
          if mem == "" || mem == "." {
            continue
          }
          let resolved = @checker.pkg_resolve_rel_dir(n.rel_dir, mem)
          if resolved != "" && resolved != n.rel_dir {
            enqueue(resolved)
          }
        }
      }
      None => ()
    }
  }
  (out, errors)
}

///|
/// Copy a package tree into a fresh cacheless directory, strictly EXCLUDING
/// `.mooncakes`, `_build`, `.git`, `.lake`, `target`, `node_modules`, and
/// precompiled native/wasm/js build artifacts (`Q14-06`).
fn q14_cli_copy_clean_tree_rec(
  src : String,
  dst : String,
  depth : Int,
) -> Result[Unit, String] {
  if depth > CMD_MAX_DISCOVERY_DEPTH {
    return Err(
      "Q14-11[incomplete-package-discovery]: clean-install tree copy depth exceeded safety cap (" +
      CMD_MAX_DISCOVERY_DEPTH.to_string() +
      ") at '" +
      src +
      "'",
    )
  }
  if !(@fs.is_dir(dst) catch { _ => false }) {
    let (rc, _, err_s) = run_capture(["mkdir", "-p", dst], ".", [])
    if rc != 0 {
      return Err("mkdir -p failed for '" + dst + "': " + err_s)
    }
  }
  let entries = @fs.read_dir(src) catch {
    e =>
      return Err("read_dir failed for '" + src + "': " + @debug.to_string(e))
  }
  for name in entries {
    if name == ".mooncakes" ||
      name == "_build" ||
      name == ".git" ||
      name == ".lake" ||
      name == "target" ||
      name == "node_modules" ||
      name.has_suffix(".o") ||
      name.has_suffix(".a") ||
      name.has_suffix(".wasm") {
      continue
    }
    let sp = src + "/" + name
    let dp = dst + "/" + name
    if (@fs.is_dir(sp) catch { _ => false }) {
      match q14_cli_copy_clean_tree_rec(sp, dp, depth + 1) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    } else if (@fs.is_file(sp) catch { _ => false }) {
      let bytes = @fs.read_file_to_bytes(sp) catch {
        e =>
          return Err(
            "read_file_to_bytes failed for '" + sp + "': " + @debug.to_string(e),
          )
      }
      @fs.write_bytes_to_file(dp, bytes) catch {
        e =>
          return Err(
            "write_bytes_to_file failed for '" +
            dp +
            "': " +
            @debug.to_string(e),
          )
      }
    }
  }
  Ok(())
}

///|
fn q14_cli_run_clean_install_target(
  repo_root : String,
  rel_target : String,
  moon_exe : String,
) -> @checker.V1CleanInstallTargetOutcome {
  let abs_root = host_realpath(repo_root)
  let abs_src = if rel_target.has_prefix("/") {
    rel_target
  } else {
    abs_root + "/" + rel_target
  }
  if !(@fs.is_file(abs_src + "/moon.mod") catch { _ => false }) {
    return {
      target_dir: rel_target,
      copied_clean: false,
      no_local_cache_copied: true,
      frozen_build_ok: false,
      network_fetch_count: 0,
      detail: "target is missing moon.mod at '" + abs_src + "'",
    }
  }
  let stage = match host_mkdtemp("mars-q14-clean-") {
    Some(p) => p
    None =>
      return {
        target_dir: rel_target,
        copied_clean: false,
        no_local_cache_copied: true,
        frozen_build_ok: false,
        network_fetch_count: 0,
        detail: "host_mkdtemp failed",
      }
  }
  let stage_rel = if rel_target.has_prefix("/") {
    "pkg"
  } else {
    rel_target
  }
  let staged_pkg = stage + "/" + stage_rel
  match q14_cli_copy_clean_tree_rec(abs_src, staged_pkg, 0) {
    Err(e) => {
      host_rm_rf(stage)
      return {
        target_dir: rel_target,
        copied_clean: false,
        no_local_cache_copied: true,
        frozen_build_ok: false,
        network_fetch_count: 0,
        detail: "clean copy failed: " + e,
      }
    }
    Ok(_) => ()
  }
  // If moon.work declares explicit relative workspace members (e.g. ../../vendor/moonbitlang_x),
  // copy ONLY those source trees cleanly (still ZERO .mooncakes or _build copied!).
  let work_txt = @fs.read_file_to_string(abs_src + "/moon.work") catch {
    _ => ""
  }
  if work_txt != "" && !rel_target.has_prefix("/") {
    for mem in @checker.parse_moon_work_members(work_txt) {
      if mem == "" || mem == "." {
        continue
      }
      let dep_rel = @checker.pkg_resolve_rel_dir(rel_target, mem)
      if dep_rel == "" || dep_rel == rel_target {
        continue
      }
      let dep_src = abs_root + "/" + dep_rel
      let dep_dst = stage + "/" + dep_rel
      if (@fs.is_dir(dep_src) catch { _ => false }) {
        match q14_cli_copy_clean_tree_rec(dep_src, dep_dst, 0) {
          Ok(_) => ()
          Err(e) => {
            host_rm_rf(stage)
            return {
              target_dir: rel_target,
              copied_clean: false,
              no_local_cache_copied: true,
              frozen_build_ok: false,
              network_fetch_count: 0,
              detail: "workspace sibling clean copy failed for '" +
              dep_rel +
              "': " +
              e,
            }
          }
        }
      }
    }
  }
  let has_mooncakes = @fs.is_dir(staged_pkg + "/.mooncakes") catch {
    _ => false
  }
  let has_build = @fs.is_dir(staged_pkg + "/_build") catch { _ => false }
  let no_local_cache_copied = !has_mooncakes && !has_build
  let lock_before = t08_hash_lock_state(staged_pkg)
  let build_out = stage + "/_clean_target_dir"
  let (rc, out_b, err_txt) = run_capture(
    [moon_exe, "build", "--frozen", "--deny-warn", "--target-dir", build_out],
    staged_pkg,
    [],
  )
  let lock_after = t08_hash_lock_state(staged_pkg)
  let out_txt = @utf8.decode_lossy(out_b)
  let net_fetches = t08_observe_network_fetches(
    out_txt, err_txt, lock_before, lock_after,
  )
  host_rm_rf(stage)
  let detail = if rc == 0 && net_fetches == 0 && no_local_cache_copied {
    "clean-install moon build --frozen --deny-warn passed"
  } else {
    let msg = trim_str(err_txt)
    if msg != "" {
      msg
    } else {
      trim_str(out_txt)
    }
  }
  {
    target_dir: rel_target,
    copied_clean: true,
    no_local_cache_copied,
    frozen_build_ok: rc == 0,
    network_fetch_count: net_fetches,
    detail,
  }
}

///|
fn q14_cli_find_ec_spec_in_dir(pkg_dir : String) -> String {
  let stage5_dir = pkg_dir + "/stage5"
  if (@fs.is_dir(stage5_dir) catch { _ => false }) {
    let entries = (@fs.read_dir(stage5_dir) catch { _ => [][:] }).to_owned()
    let sorted = @ev.sort_strings_lex(entries, dedup=true)
    for name in sorted {
      if name.has_suffix(".ec") {
        return "stage5/" + name
      }
    }
  }
  if (@fs.is_dir(pkg_dir) catch { _ => false }) {
    let root_entries = (@fs.read_dir(pkg_dir) catch { _ => [][:] }).to_owned()
    let sorted_root = @ev.sort_strings_lex(root_entries, dedup=true)
    for name in sorted_root {
      if name.has_suffix(".ec") {
        return name
      }
    }
  }
  ""
}

///|
fn q14_cli_dir_contains_kernel(pkg_dir : String, kernel_name : String) -> Bool {
  if kernel_name == "" {
    return false
  }
  if (@fs.is_dir(pkg_dir) catch { _ => false }) {
    let entries = @fs.read_dir(pkg_dir) catch { _ => [][:] }
    for name in entries {
      if name.has_suffix(".mbt") || name.has_suffix(".jazz") {
        let full = pkg_dir + "/" + name
        let txt = @fs.read_file_to_string(full) catch { _ => "" }
        if txt.contains(kernel_name) {
          return true
        }
      }
    }
  }
  let stage5_dir = pkg_dir + "/stage5"
  if (@fs.is_dir(stage5_dir) catch { _ => false }) {
    let s5_entries = @fs.read_dir(stage5_dir) catch { _ => [][:] }
    for name in s5_entries {
      if name.has_suffix(".jazz") || name.has_suffix(".mbt") {
        let full = stage5_dir + "/" + name
        let txt = @fs.read_file_to_string(full) catch { _ => "" }
        if txt.contains(kernel_name) {
          return true
        }
      }
    }
  }
  false
}

///|
/// `mars1 check-v1-scope` (`Q14-06`, `Q14-07`, `Q14-08`, `Q14-10`, `Q14-11`).
fn exec_check_v1_scope(args : Array[String]) -> (Int32, String) {
  let usage = "Usage: mars1 check-v1-scope (--check-core-closure [--repo-root <dir>] [--core-dir <rel>]... | --clean-install --target <dir>... [--repo-root <dir>] [--moon <exe>] | --check-crypto-pack-stages --pack <json> --run-open <file> --expected-run-open-envelope <64-hex> --stage-receipt <stage>=<file>=<64-hex>... --trusted-issuer <role:id>... [--attachments-dir <dir>] [--toolchain-lock <path>] [--repo-root <dir>] | --check-noncrypto-stages --package <dir> --run-open <file> --expected-run-open-envelope <64-hex> --stage-receipt <stage>=<file>=<64-hex>... --trusted-issuer <role:id>... [--attachments-dir <dir>] [--toolchain-lock <path>] [--repo-root <dir>] | --check-stage5-ec --package <dir> --kernel-name <name> [--ec-spec <rel>]) [--format json|text]"
  let mut mode = ""
  let mut repo_root = "."
  let core_dirs : Array[String] = []
  let targets : Array[String] = []
  let mut moon_override = ""
  let mut pack_path = ""
  let mut package_dir = ""
  let mut run_open_path = ""
  let mut expected_run_open_env = ""
  let stage_receipt_specs : Array[String] = []
  let trusted_issuers : Array[String] = []
  let mut attachments_dir = ""
  let mut reads_dir = ""
  let mut toolchain_lock = ""
  let lane_locks : Array[String] = []
  let mut tree_override = ""
  let mut kernel_name = ""
  let mut ec_spec_rel = ""
  let mut json_mode = true

  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--help" || a == "-h" {
      return (0, usage)
    } else if a == "--check-core-closure" {
      mode = "core-closure"
      i = i + 1
    } else if a == "--clean-install" {
      mode = "clean-install"
      i = i + 1
    } else if a == "--check-crypto-pack-stages" {
      mode = "crypto-pack-stages"
      i = i + 1
    } else if a == "--check-noncrypto-stages" {
      mode = "noncrypto-stages"
      i = i + 1
    } else if a == "--check-stage5-ec" {
      mode = "stage5-ec"
      i = i + 1
    } else if a == "--repo-root" && i + 1 < args.length() {
      repo_root = args[i + 1]
      i = i + 2
    } else if (a == "--core-dir" || a == "--extra-core-dir") &&
      i + 1 < args.length() {
      core_dirs.push(args[i + 1])
      i = i + 2
    } else if a == "--target" && i + 1 < args.length() {
      targets.push(args[i + 1])
      i = i + 2
    } else if a == "--moon" && i + 1 < args.length() {
      moon_override = args[i + 1]
      i = i + 2
    } else if a == "--pack" && i + 1 < args.length() {
      pack_path = args[i + 1]
      i = i + 2
    } else if a == "--package" && i + 1 < args.length() {
      package_dir = args[i + 1]
      i = i + 2
    } else if a == "--run-open" && i + 1 < args.length() {
      run_open_path = args[i + 1]
      i = i + 2
    } else if a == "--expected-run-open-envelope" && i + 1 < args.length() {
      expected_run_open_env = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--stage-receipt" && i + 1 < args.length() {
      stage_receipt_specs.push(args[i + 1])
      i = i + 2
    } else if a == "--trusted-issuer" && i + 1 < args.length() {
      trusted_issuers.push(args[i + 1])
      i = i + 2
    } else if a == "--attachments-dir" && i + 1 < args.length() {
      attachments_dir = args[i + 1]
      i = i + 2
    } else if a == "--reads-dir" && i + 1 < args.length() {
      reads_dir = args[i + 1]
      i = i + 2
    } else if a == "--toolchain-lock" && i + 1 < args.length() {
      toolchain_lock = args[i + 1]
      i = i + 2
    } else if a == "--lane-lock" && i + 1 < args.length() {
      lane_locks.push(args[i + 1])
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_override = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--kernel-name" && i + 1 < args.length() {
      kernel_name = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--ec-spec" && i + 1 < args.length() {
      ec_spec_rel = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--format" && i + 1 < args.length() {
      json_mode = trim_str(args[i + 1]).to_lower() != "text"
      i = i + 2
    } else if a == "--json" {
      json_mode = true
      i = i + 1
    } else {
      return (
        2,
        q07_cli_error_json(
          "check-v1-scope",
          "unknown-arg",
          "unknown argument '" + a + "'",
        ),
      )
    }
  }

  match mode {
    "core-closure" => {
      // W4-03: ALWAYS retain all 10 mandatory shipped core roots; --core-dir /
      // --extra-core-dir only ADD extra candidate directories, NEVER shrink.
      let roots = @checker.default_v1_shipped_core_dirs()
      for d in core_dirs {
        let clean = trim_str(d)
        if clean != "" && !roots.contains(clean) {
          roots.push(clean)
        }
      }
      let (nodes, scan_errors) = q14_cli_scan_workspace_nodes(repo_root, roots)
      let res = @checker.check_v1_core_zero_crypto_closure(
        roots,
        nodes,
        discovery_errors=scan_errors,
      )
      let out = if json_mode {
        "{\"command\":\"check-v1-scope\",\"mode\":\"core-closure\",\"ok\":" +
        (if res.ok { "true" } else { "false" }) +
        ",\"verdict\":" +
        @ev.json_string(res.verdict.to_wire_string()) +
        ",\"checked_core_modules\":" +
        @ev.json_string_array(res.checked_core_modules) +
        ",\"crypto_edges\":" +
        @ev.json_string_array(res.crypto_edges) +
        ",\"cardano_edges\":" +
        @ev.json_string_array(res.cardano_edges) +
        ",\"reasons\":" +
        @ev.json_string_array(res.reasons) +
        "}"
      } else {
        "check-v1-scope --check-core-closure: verdict=" +
        res.verdict.to_wire_string() +
        " checked=" +
        res.checked_core_modules.length().to_string()
      }
      (if res.ok { 0 } else { 1 }, out)
    }
    "clean-install" => {
      if targets.is_empty() {
        return (
          2,
          q07_cli_error_json(
            "check-v1-scope",
            "missing-targets",
            "--clean-install requires at least one --target <dir>",
          ),
        )
      }
      let moon_exe = if moon_override != "" {
        moon_override
      } else {
        host_which("moon")
      }
      if moon_exe == "" {
        return (
          2,
          q07_cli_error_json(
            "check-v1-scope",
            "missing-moon",
            "cannot locate moon executable on PATH",
          ),
        )
      }
      let outcomes : Array[@checker.V1CleanInstallTargetOutcome] = []
      for t in targets {
        outcomes.push(q14_cli_run_clean_install_target(repo_root, t, moon_exe))
      }
      let res = @checker.evaluate_v1_clean_install_gate(outcomes)
      let out = "{\"command\":\"check-v1-scope\",\"mode\":\"clean-install\",\"ok\":" +
        (if res.ok { "true" } else { "false" }) +
        ",\"verdict\":" +
        @ev.json_string(res.verdict.to_wire_string()) +
        ",\"targets_checked\":" +
        res.targets_checked.to_string() +
        ",\"failed_targets\":" +
        @ev.json_string_array(res.failed_targets) +
        ",\"reasons\":" +
        @ev.json_string_array(res.reasons) +
        "}"
      (if res.ok { 0 } else { 1 }, out)
    }
    "crypto-pack-stages" | "noncrypto-stages" => {
      if run_open_path == "" ||
        expected_run_open_env == "" ||
        trusted_issuers.is_empty() {
        return (
          2,
          q07_cli_error_json(
            "check-v1-scope",
            "missing-required-args",
            "required: --run-open, --expected-run-open-envelope, and --trusted-issuer",
          ),
        )
      }
      let (resolved_root, live_tree, live_dirty) = match
        q07_cli_resolve_and_verify_git(repo_root, tree_override, None, false) {
        Ok(v) => v
        Err(e) =>
          return (2, q07_cli_error_json("check-v1-scope", "git-binding-failed", e))
      }
      let tc_digest = match
        q14_cli_resolve_toolchain_digest(
          toolchain_lock,
          resolved_root,
          lane_locks~,
        ) {
        Ok(d) => d
        Err(e) => {
          if e.contains("[external-lock-mismatch]") {
            return (
              1,
              q07_cli_error_json(
                "check-v1-scope",
                "Q14-14[external-lock-mismatch]",
                e,
              ),
            )
          }
          return (
            2,
            q07_cli_error_json("check-v1-scope", "toolchain-lock-error", e),
          )
        }
      }
      let issuers = @ev.IssuerRegistry::new()
      for spec in trusted_issuers {
        match q14_cli_parse_issuer_spec(spec, issuers) {
          Ok(_) => ()
          Err(e) =>
            return (2, q07_cli_error_json("check-v1-scope", "invalid-issuer", e))
        }
      }
      let trust_cat = @ev.TrustCatalog::new(
        catalog_name="silverfire-v1-stages",
        catalog_sha256=@ev.sha256_utf8_hex("silverfire-v1-stages"),
      )
      let gv = @ev.GateVerifier::new(issuers~, trust_catalog=trust_cat)
      let att = @ev.AttachmentStore::new()
      let loaded_att_raws : Array[Bytes] = []
      match
        q14_cli_load_attachments_dir(
          attachments_dir,
          att,
          loaded_raws=Some(loaded_att_raws),
        ) {
        Ok(_) => ()
        Err(e) =>
          return (2, q07_cli_error_json("check-v1-scope", "attachments-error", e))
      }
      let ro_bytes : Bytes? = if (@fs.is_file(run_open_path) catch {
          _ => false
        }) {
        Some(@fs.read_file_to_bytes(run_open_path) catch { _ => b"" })
      } else {
        None
      }
      let subs : Array[@checker.V1StageReceiptSubmission] = []
      for spec in stage_receipt_specs {
        let (sid, spath, senv) = match q14_cli_parse_receipt_triple(spec) {
          Ok(v) => v
          Err(e) =>
            return (2, q07_cli_error_json("check-v1-scope", "stage-arg-error", e))
        }
        let raw = @fs.read_file_to_bytes(spath) catch { _ => b"" }
        subs.push({
          stage_id: sid,
          receipt_bytes: raw,
          expected_envelope_sha256: senv,
        })
      }
      if mode == "crypto-pack-stages" {
        if pack_path == "" {
          return (
            2,
            q07_cli_error_json(
              "check-v1-scope",
              "missing-pack",
              "--check-crypto-pack-stages requires --pack <crypto-domain-pack.json>",
            ),
          )
        }
        let pack_bytes = @fs.read_file_to_bytes(pack_path) catch {
          e =>
            return (
              1,
              q07_cli_error_json(
                "check-v1-scope",
                "Q14-07[incomplete-stage-chain]",
                "cannot read --pack: " + @debug.to_string(e),
              ),
            )
        }
        let pack_json = @utf8.decode_lossy(pack_bytes)
        let (git_pack_rc, git_pack_bytes, _) = run_capture(
          [
            "git",
            "cat-file",
            "blob",
            live_tree + ":libs/silverfire_mt/crypto-domain-pack.json",
          ],
          resolved_root,
          [],
        )
        let committed_git_pack_bytes : Bytes? = if git_pack_rc == 0 &&
          git_pack_bytes.length() > 0 {
          Some(git_pack_bytes)
        } else {
          None
        }
        let pack_matches_git = match committed_git_pack_bytes {
          Some(git_bytes) => {
            let git_sha = @ev.sha256_bytes_hex(git_bytes)
            @ev.constant_time_eq_bytes(
              @utf8.encode(@ev.sha256_bytes_hex(pack_bytes)),
              @utf8.encode(git_sha),
            ) &&
            @ev.constant_time_eq_bytes(
              @utf8.encode(@ev.sha256_utf8_hex(pack_json)),
              @utf8.encode(git_sha),
            )
          }
          None => false
        }
        let rs = @ev.ReadStore::new()
        if pack_matches_git {
          rs.put_unverified_raw("crypto-domain-pack.json", pack_bytes)
          rs.put_unverified_raw(
            "libs/silverfire_mt/crypto-domain-pack.json",
            pack_bytes,
          )
          if q14_cli_is_safe_rel_path(pack_path) {
            rs.put_unverified_raw(pack_path, pack_bytes)
          }
          let read_roots : Array[String] = []
          if reads_dir != "" {
            read_roots.push(reads_dir)
          }
          read_roots.push(resolved_root)
          q14_cli_populate_pack_contract_reads(pack_json, read_roots, rs)
          match ro_bytes {
            Some(rb) => q14_cli_populate_reads_from_receipt(rb, read_roots, rs)
            None => ()
          }
          for sub in subs {
            q14_cli_populate_reads_from_receipt(sub.receipt_bytes, read_roots, rs)
          }
          for att_raw in loaded_att_raws {
            q14_cli_populate_reads_from_receipt(att_raw, read_roots, rs)
          }
        }
        let res = @checker.check_v1_crypto_pack_six_stages(
          pack_json,
          ro_bytes,
          expected_run_open_env,
          subs,
          live_tree,
          live_dirty,
          tc_digest,
          gv,
          att,
          read_store=Some(rs),
          committed_git_pack_bytes~,
          require_committed_git_pack=true,
          supplied_pack_bytes=Some(pack_bytes),
        )
        let out = "{\"command\":\"check-v1-scope\",\"mode\":\"crypto-pack-stages\",\"ok\":" +
          (if res.ok { "true" } else { "false" }) +
          ",\"verdict\":" +
          @ev.json_string(res.verdict.to_wire_string()) +
          ",\"pack_name\":" +
          @ev.json_string(res.pack_name) +
          ",\"declared_stages\":" +
          @ev.json_string_array(res.declared_stages) +
          ",\"verified_stages\":" +
          @ev.json_string_array(res.verified_stages) +
          ",\"missing_stages\":" +
          @ev.json_string_array(res.missing_stages) +
          ",\"reasons\":" +
          @ev.json_string_array(res.reasons) +
          "}"
        (if res.ok { 0 } else { 1 }, out)
      } else {
        if package_dir == "" {
          return (
            2,
            q07_cli_error_json(
              "check-v1-scope",
              "missing-package",
              "--check-noncrypto-stages requires --package <dir>",
            ),
          )
        }
        let disc_errors : Array[String] = []
        let node = match
          q14_cli_read_module_node(package_dir, ".", errors=Some(disc_errors)) {
          Some(n) => { ..n, rel_dir: package_dir }
          None =>
            return (
              1,
              q07_cli_error_json(
                "check-v1-scope",
                "Q14-08[noncrypto-imports-crypto]",
                "cannot read moon.mod in --package '" + package_dir + "'",
              ),
            )
        }
        let src_files : Array[(String, Bytes)] = []
        q14_cli_collect_package_sources_rec(
          package_dir,
          "",
          src_files,
          0,
          errors=Some(disc_errors),
        )
        if !disc_errors.is_empty() {
          return (
            1,
            q07_cli_error_json(
              "check-v1-scope",
              "Q14-11[incomplete-package-discovery]",
              disc_errors.join("; "),
            ),
          )
        }
        let subj_manifest_bytes = @checker.compute_v1_noncrypto_subject_manifest_bytes(
          node,
          source_files=src_files,
        )
        let rs = @ev.ReadStore::new()
        rs.put_unverified_raw("subject-manifest", subj_manifest_bytes)
        if node.module_name != "" {
          rs.put_unverified_raw(
            node.module_name + "/subject-manifest",
            subj_manifest_bytes,
          )
        }
        let read_roots : Array[String] = []
        if reads_dir != "" {
          read_roots.push(reads_dir)
        }
        read_roots.push(package_dir)
        read_roots.push(resolved_root)
        match ro_bytes {
          Some(rb) => q14_cli_populate_reads_from_receipt(rb, read_roots, rs)
          None => ()
        }
        for sub in subs {
          q14_cli_populate_reads_from_receipt(sub.receipt_bytes, read_roots, rs)
        }
        for att_raw in loaded_att_raws {
          q14_cli_populate_reads_from_receipt(att_raw, read_roots, rs)
        }
        let res = @checker.check_v1_noncrypto_stages_1_to_4(
          node,
          ro_bytes,
          expected_run_open_env,
          subs,
          live_tree,
          live_dirty,
          tc_digest,
          gv,
          att,
          read_store=Some(rs),
          source_files=src_files,
        )
        let out = "{\"command\":\"check-v1-scope\",\"mode\":\"noncrypto-stages\",\"ok\":" +
          (if res.ok { "true" } else { "false" }) +
          ",\"verdict\":" +
          @ev.json_string(res.verdict.to_wire_string()) +
          ",\"package_dir\":" +
          @ev.json_string(res.package_dir) +
          ",\"forbidden_imports\":" +
          @ev.json_string_array(res.forbidden_imports) +
          ",\"verified_stages\":" +
          @ev.json_string_array(res.verified_stages) +
          ",\"missing_stages\":" +
          @ev.json_string_array(res.missing_stages) +
          ",\"reasons\":" +
          @ev.json_string_array(res.reasons) +
          "}"
        (if res.ok { 0 } else { 1 }, out)
      }
    }
    "stage5-ec" => {
      if package_dir == "" || kernel_name == "" {
        return (
          2,
          q07_cli_error_json(
            "check-v1-scope",
            "missing-required-args",
            "--check-stage5-ec requires --package <dir> and --kernel-name <name>",
          ),
        )
      }
      let disc_errors : Array[String] = []
      let node = match
        q14_cli_read_module_node(package_dir, ".", errors=Some(disc_errors)) {
        Some(n) => { ..n, rel_dir: package_dir }
        None =>
          {
            rel_dir: package_dir,
            module_name: "",
            moon_mod_content: "",
            moon_work_content: "",
            moon_pkg_contents: [],
          }
      }
      if !disc_errors.is_empty() {
        return (
          1,
          q07_cli_error_json(
            "check-v1-scope",
            "Q14-11[incomplete-package-discovery]",
            disc_errors.join("; "),
          ),
        )
      }
      let kernel_present = q14_cli_dir_contains_kernel(package_dir, kernel_name)
      let resolved_ec_rel = if ec_spec_rel != "" {
        ec_spec_rel
      } else {
        q14_cli_find_ec_spec_in_dir(package_dir)
      }
      let ec_content : String? = if resolved_ec_rel != "" {
        let full = package_dir + "/" + resolved_ec_rel
        if (@fs.is_file(full) catch { _ => false }) {
          Some(@fs.read_file_to_string(full) catch { _ => "" })
        } else {
          None
        }
      } else {
        None
      }
      let res = @checker.check_v1_noncrypto_stage5_easycrypt_spec(
        package_dir, kernel_name, kernel_present, resolved_ec_rel, ec_content, node,
      )
      let out = "{\"command\":\"check-v1-scope\",\"mode\":\"stage5-ec\",\"ok\":" +
        (if res.ok { "true" } else { "false" }) +
        ",\"verdict\":" +
        @ev.json_string(res.verdict.to_wire_string()) +
        ",\"package_dir\":" +
        @ev.json_string(res.package_dir) +
        ",\"kernel_name\":" +
        @ev.json_string(res.kernel_name) +
        ",\"ec_spec_path\":" +
        @ev.json_string(res.ec_spec_path) +
        ",\"stage5_gate_allowed\":" +
        (if res.stage5_gate_allowed { "true" } else { "false" }) +
        ",\"reasons\":" +
        @ev.json_string_array(res.reasons) +
        "}"
      (if res.ok { 0 } else { 1 }, out)
    }
    _ =>
      (
        2,
        q07_cli_error_json(
          "check-v1-scope",
          "missing-mode",
          "specify one of --check-core-closure, --clean-install, --check-crypto-pack-stages, --check-noncrypto-stages, or --check-stage5-ec",
        ),
      )
  }
}
