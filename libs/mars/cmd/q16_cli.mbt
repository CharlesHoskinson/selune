///|
/// Native CLI subcommand `mars1 qa-suite` for Silverfire v1.0.0 T16
/// (`libs/mars/cmd/q16_cli.mbt`):
/// Supports:
/// - `--manifest <json>`
/// - `--trusted-receipt <path> | <tool>:<pos|neg>=<path> | <tool>:<pos|neg>=<path>=<64-hex>`
/// - `--expected-envelope <64-hex> | <tool>:<pos|neg>=<64-hex>`
/// - `--trusted-issuer <role:id | id>`
/// - `--repo-root <dir>`
/// - `--tree <oid>`
/// - `--toolchain-lock <path>`
/// - `--attachments-dir <dir>`
/// - `--run-ci-oracle`
/// - `--inject-unguarded <fault_id>` (negative control hook for Q11-22)
/// - `--inject-poisoned-cache` (negative control hook for Q11-21)
/// - `--simulate-forged-pass <boundary>` (negative control hook for Q11-20)
/// - `--format json|text`
///
/// Security invariants:
/// - Out-of-band `--expected-envelope` (or embedded `=<64-hex>` on `--trusted-receipt`)
///   is ALWAYS mandatory; NEVER self-hashes submitted receipt bytes and NEVER
///   borrows expected digests from `--manifest`.
/// - Resolves live git `HEAD^{tree}` and `dirty_count` via `q07_cli_resolve_and_verify_git`
///   and real `toolchain.lock` digest via `q14_cli_resolve_toolchain_digest`.

///|
fn q16_cli_register_issuer(
  spec : String,
  registry : @ev.IssuerRegistry,
) -> Result[Unit, String] {
  match spec.split_once(":") {
    Some(_) => q14_cli_parse_issuer_spec(spec, registry)
    None => {
      let id = trim_str(spec)
      if id == "" {
        Err("empty issuer id in --trusted-issuer")
      } else {
        // Default bare --trusted-issuer <id> strictly to BackendLane (never
        // silently granting MasterCoordinator privilege without explicit prefix).
        registry.register_backend_lane(id)
        Ok(())
      }
    }
  }
}

///|
fn q16_cli_normalize_polarity(raw : String) -> String {
  let low = trim_str(raw).to_lower()
  if low == "pos" || low == "positive" {
    "positive"
  } else if low == "neg" || low == "negative" {
    "negative"
  } else {
    low
  }
}

///|
/// Parse `--trusted-receipt` spec into `(tool_opt, polarity_opt, path, env_opt)`.
fn q16_cli_parse_receipt_arg(
  spec : String,
) -> Result[(String, String, String, String), String] {
  match spec.split_once("=") {
    None => {
      let p = trim_str(spec)
      if p == "" {
        Err("empty path in --trusted-receipt")
      } else {
        Ok(("", "", p, ""))
      }
    }
    Some((lhs_v, rhs_v)) => {
      let lhs = trim_str(lhs_v.to_owned())
      let rhs = rhs_v.to_owned()
      let (tool, polarity) = match lhs.split_once(":") {
        Some((t_v, k_v)) =>
          (
            trim_str(t_v.to_owned()),
            q16_cli_normalize_polarity(k_v.to_owned()),
          )
        None =>
          return Err(
            "invalid --trusted-receipt prefix '" +
            lhs +
            "' (expected <tool>:<positive|negative>=<path>[=<64-hex>])",
          )
      }
      if tool == "" || polarity == "" {
        return Err("empty tool or polarity in --trusted-receipt '" + spec + "'")
      }
      match rhs.rev_find("=") {
        None => {
          let p = trim_str(rhs)
          if p == "" {
            Err("empty path in --trusted-receipt '" + spec + "'")
          } else {
            Ok((tool, polarity, p, ""))
          }
        }
        Some(idx) => {
          let p = trim_str(rhs[:idx].to_owned())
          let env_sha = trim_str(rhs[idx + 1:].to_owned())
          if p == "" || env_sha == "" {
            Err("empty path or envelope in --trusted-receipt '" + spec + "'")
          } else {
            Ok((tool, polarity, p, env_sha))
          }
        }
      }
    }
  }
}

///|
/// Parse `--expected-envelope` spec into `(key_opt, sha256)`.
fn q16_cli_parse_envelope_arg(spec : String) -> Result[(String, String), String] {
  match spec.split_once("=") {
    None => {
      let sha = trim_str(spec)
      if sha == "" {
        Err("empty digest in --expected-envelope")
      } else {
        Ok(("", sha))
      }
    }
    Some((lhs_v, rhs_v)) => {
      let lhs = trim_str(lhs_v.to_owned())
      let sha = trim_str(rhs_v.to_owned())
      match lhs.split_once(":") {
        Some((t_v, k_v)) => {
          let key = trim_str(t_v.to_owned()) +
            ":" +
            q16_cli_normalize_polarity(k_v.to_owned())
          if sha == "" {
            Err("empty digest in --expected-envelope '" + spec + "'")
          } else {
            Ok((key, sha))
          }
        }
        None =>
          Err(
            "invalid --expected-envelope key '" +
            lhs +
            "' (expected <tool>:<positive|negative>=<64-hex> or bare <64-hex>)",
          )
      }
    }
  }
}

///|
/// Extract routing `(tool_id, control_kind)` from raw receipt JSON ONLY when
/// `--trusted-receipt` was passed as a bare path. Note: `evaluate_q16_formal_qa_suite`
/// ALWAYS verifies the out-of-band `expected_envelope_sha256` and `GateVerifier`
/// before trusting any field.
fn q16_cli_peek_receipt_route(raw : Bytes) -> (String, String) {
  match @ev.parse_receipt_v2_bytes(raw) {
    Ok(r) => {
      let mut polarity = ""
      for ext in r.extensions() {
        if ext.key == "x-qa.control_kind" {
          match ext.value {
            @ev.ExtString(v) => polarity = q16_cli_normalize_polarity(v)
            _ => ()
          }
        }
      }
      return (trim_str(r.backend()), polarity)
    }
    Err(_) => ()
  }
  let text = @utf8.decode_lossy(raw)
  let j = @json.parse(text) catch { _ => return ("", "") }
  match j {
    Object(m) => {
      let tool = match m.get("backend") {
        Some(String(s)) => trim_str(s)
        _ => ""
      }
      let mut polarity = ""
      match m.get("extensions") {
        Some(Object(em)) =>
          match em.get("x-qa.control_kind") {
            Some(String(v)) => polarity = q16_cli_normalize_polarity(v)
            Some(Object(slot)) =>
              match slot.get("value") {
                Some(String(v)) => polarity = q16_cli_normalize_polarity(v)
                _ => ()
              }
            _ => ()
          }
        _ => ()
      }
      (tool, polarity)
    }
    _ => ("", "")
  }
}

///|
fn q16_cli_format_report_json(rep : @checker.Q16FormalQaReport) -> String {
  let sb = StringBuilder(capacity=2048)
  sb.write_string("{\"command\":\"qa-suite\",\"ok\":")
  sb.write_string(if rep.ok { "true" } else { "false" })
  sb.write_string(",\"verdict_code\":")
  sb.write_string(rep.verdict_code.to_string())
  sb.write_string(",\"verdict\":")
  sb.write_string(t10_json_escape(rep.verdict.to_wire_string()))
  sb.write_string(",\"expected_tree_oid\":")
  sb.write_string(t10_json_escape(rep.expected_tree_oid))
  sb.write_string(",\"expected_dirty_count\":")
  sb.write_string(rep.expected_dirty_count.to_string())
  sb.write_string(",\"installed_required_count\":")
  sb.write_string(rep.installed_required_count.to_string())
  sb.write_string(",\"installed_verified_count\":")
  sb.write_string(rep.installed_verified_count.to_string())
  sb.write_string(",\"uninstalled_falsely_credited\":")
  sb.write_string(rep.uninstalled_falsely_credited.to_string())
  sb.write_string(",\"ci_oracle_ran\":")
  sb.write_string(if rep.ci_oracle_ran { "true" } else { "false" })
  sb.write_string(",\"ci_matrix_ok\":")
  sb.write_string(if rep.ci_matrix_ok { "true" } else { "false" })
  sb.write_string(",\"forged_vs_honest_ok\":")
  sb.write_string(if rep.forged_vs_honest_ok { "true" } else { "false" })
  sb.write_string(",\"cached_vs_fresh_ok\":")
  sb.write_string(if rep.cached_vs_fresh_ok { "true" } else { "false" })
  sb.write_string(",\"missing_tools\":[")
  for i in 0..<rep.missing_tools.length() {
    if i > 0 {
      sb.write_string(",")
    }
    sb.write_string(t10_json_escape(rep.missing_tools[i]))
  }
  sb.write_string("],\"failed_tools\":[")
  for i in 0..<rep.failed_tools.length() {
    if i > 0 {
      sb.write_string(",")
    }
    sb.write_string(t10_json_escape(rep.failed_tools[i]))
  }
  sb.write_string("],\"tool_outcomes\":[")
  for i in 0..<rep.tool_outcomes.length() {
    if i > 0 {
      sb.write_string(",")
    }
    let o = rep.tool_outcomes[i]
    sb.write_string("{\"tool_id\":")
    sb.write_string(t10_json_escape(o.tool_id))
    sb.write_string(",\"control_code\":")
    sb.write_string(o.control_code.to_string())
    sb.write_string(",\"positive_ok\":")
    sb.write_string(if o.positive_ok { "true" } else { "false" })
    sb.write_string(",\"negative_ok\":")
    sb.write_string(if o.negative_ok { "true" } else { "false" })
    sb.write_string(",\"positive_verdict\":")
    sb.write_string(t10_json_escape(o.positive_verdict))
    sb.write_string(",\"negative_verdict\":")
    sb.write_string(t10_json_escape(o.negative_verdict))
    sb.write_string(",\"tree_match\":")
    sb.write_string(if o.tree_match { "true" } else { "false" })
    sb.write_string(",\"clean_tree\":")
    sb.write_string(if o.clean_tree { "true" } else { "false" })
    sb.write_string(",\"envelope_ok\":")
    sb.write_string(if o.envelope_ok { "true" } else { "false" })
    sb.write_string("}")
  }
  sb.write_string("],\"uninstalled_disclosures\":[")
  for i in 0..<rep.uninstalled_disclosures.length() {
    if i > 0 {
      sb.write_string(",")
    }
    let d = rep.uninstalled_disclosures[i]
    sb.write_string("{\"tool_id\":")
    sb.write_string(t10_json_escape(d.tool_id))
    sb.write_string(",\"owner_gate\":")
    sb.write_string(t10_json_escape(d.owner_gate))
    sb.write_string(",\"status\":")
    sb.write_string(t10_json_escape(d.status))
    sb.write_string(",\"release_credit\":")
    sb.write_string(if d.release_credit { "true" } else { "false" })
    sb.write_string(",\"policy_ok\":")
    sb.write_string(if d.policy_ok { "true" } else { "false" })
    sb.write_string("}")
  }
  sb.write_string("],\"reasons\":[")
  for i in 0..<rep.reasons.length() {
    if i > 0 {
      sb.write_string(",")
    }
    sb.write_string(t10_json_escape(rep.reasons[i]))
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
fn q16_cli_format_report_text(rep : @checker.Q16FormalQaReport) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string("mars1 qa-suite: ")
  sb.write_string(rep.verdict.to_wire_string())
  sb.write_string(" (installed=")
  sb.write_string(rep.installed_verified_count.to_string())
  sb.write_string("/")
  sb.write_string(rep.installed_required_count.to_string())
  sb.write_string(", tree=")
  sb.write_string(rep.expected_tree_oid)
  sb.write_string(", dirty=")
  sb.write_string(rep.expected_dirty_count.to_string())
  sb.write_string(", ci_matrix=")
  sb.write_string(if rep.ci_matrix_ok { "passed" } else { "failed" })
  sb.write_string(", forged_honest=")
  sb.write_string(if rep.forged_vs_honest_ok { "passed" } else { "failed" })
  sb.write_string(", cached_fresh=")
  sb.write_string(if rep.cached_vs_fresh_ok { "passed" } else { "failed" })
  sb.write_string(", uninstalled_falsely_credited=")
  sb.write_string(rep.uninstalled_falsely_credited.to_string())
  sb.write_string(")\n")
  for d in rep.uninstalled_disclosures {
    sb.write_string("  uninstalled ")
    sb.write_string(d.tool_id)
    sb.write_string(" [")
    sb.write_string(d.owner_gate)
    sb.write_string("]: status=")
    sb.write_string(d.status)
    sb.write_string(" release_credit=")
    sb.write_string(if d.release_credit { "true" } else { "false" })
    sb.write_string("\n")
  }
  for r in rep.reasons {
    sb.write_string("  reason: ")
    sb.write_string(r)
    sb.write_string("\n")
  }
  sb.to_string()
}

///|
/// `mars1 qa-suite`: Cross-Tool 10-Tool Formal QA Gate CLI (`T16`).
fn exec_qa_suite(args : Array[String]) -> (Int, String) {
  let usage = "Usage: mars1 qa-suite [--manifest <json>] --trusted-receipt <path|tool:pos|neg=path[=64-hex]>... --trusted-issuer <role:id|id>... [--expected-envelope <64-hex|tool:pos|neg=64-hex>]... [--attachments-dir <dir>] [--toolchain-lock <path>] [--repo-root <dir>] [--tree <oid>] [--run-ci-oracle] [--inject-unguarded <fault_id>] [--inject-poisoned-cache] [--simulate-forged-pass <boundary>] [--format json|text]"
  let mut manifest_path = ""
  let trusted_receipt_args : Array[String] = []
  let expected_envelope_args : Array[String] = []
  let trusted_issuers : Array[String] = []
  let mut repo_root = "."
  let mut tree_override = ""
  let mut toolchain_lock = ""
  let mut attachments_dir = ""
  let mut run_ci_oracle = false
  let mut inject_unguarded = ""
  let mut inject_poisoned_cache = false
  let mut simulate_forged_pass = ""
  let mut format = "json"

  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--help" || a == "-h" {
      return (0, usage)
    } else if a == "--manifest" && i + 1 < args.length() {
      manifest_path = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--trusted-receipt" && i + 1 < args.length() {
      trusted_receipt_args.push(trim_str(args[i + 1]))
      i = i + 2
    } else if a == "--expected-envelope" && i + 1 < args.length() {
      expected_envelope_args.push(trim_str(args[i + 1]))
      i = i + 2
    } else if a == "--trusted-issuer" && i + 1 < args.length() {
      trusted_issuers.push(trim_str(args[i + 1]))
      i = i + 2
    } else if a == "--repo-root" && i + 1 < args.length() {
      repo_root = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_override = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--toolchain-lock" && i + 1 < args.length() {
      toolchain_lock = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--attachments-dir" && i + 1 < args.length() {
      attachments_dir = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--run-ci-oracle" {
      run_ci_oracle = true
      i = i + 1
    } else if a == "--inject-unguarded" && i + 1 < args.length() {
      inject_unguarded = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--inject-poisoned-cache" {
      inject_poisoned_cache = true
      i = i + 1
    } else if a == "--simulate-forged-pass" && i + 1 < args.length() {
      simulate_forged_pass = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--format" && i + 1 < args.length() {
      format = trim_str(args[i + 1]).to_lower()
      i = i + 2
    } else {
      return (
        2,
        q07_cli_error_json(
          "qa-suite",
          "unknown-arg",
          "unknown argument '" + a + "'",
        ),
      )
    }
  }

  if format != "json" && format != "text" {
    return (
      2,
      q07_cli_error_json(
        "qa-suite",
        "invalid-format",
        "unsupported --format '" + format + "' (expected json or text)",
      ),
    )
  }
  if trusted_issuers.is_empty() {
    return (
      2,
      q07_cli_error_json(
        "qa-suite",
        "missing-required-args",
        "at least one --trusted-issuer is required",
      ),
    )
  }

  let (resolved_root, live_tree, live_dirty) = match
    q07_cli_resolve_and_verify_git(repo_root, tree_override, None, false) {
    Ok(v) => v
    Err(e) =>
      return (2, q07_cli_error_json("qa-suite", "git-binding-failed", e))
  }
  let tc_digest = match
    q14_cli_resolve_toolchain_digest(toolchain_lock, resolved_root) {
    Ok(d) => d
    Err(e) =>
      return (2, q07_cli_error_json("qa-suite", "toolchain-lock-error", e))
  }

  let issuers = @ev.IssuerRegistry::new()
  for spec in trusted_issuers {
    match q16_cli_register_issuer(spec, issuers) {
      Ok(_) => ()
      Err(e) =>
        return (2, q07_cli_error_json("qa-suite", "invalid-issuer", e))
    }
  }
  let trust_cat = @ev.TrustCatalog::new(
    catalog_name="silverfire-v1-formal-qa",
    catalog_sha256=@ev.sha256_utf8_hex("silverfire-v1-formal-qa"),
  )
  let gv = @ev.GateVerifier::new(issuers~, trust_catalog=trust_cat)
  let att = @ev.AttachmentStore::new()
  match q14_cli_load_attachments_dir(attachments_dir, att) {
    Ok(_) => ()
    Err(e) =>
      return (2, q07_cli_error_json("qa-suite", "attachments-error", e))
  }

  // Parse untrusted manifest strictly for uninstalled disclosures (never digests).
  let uninstalled_claims : Array[@checker.Q16UninstalledToolClaim] = if manifest_path !=
    "" {
    let raw_m = @fs.read_file_to_string(manifest_path) catch {
      e =>
        return (
          1,
          q07_cli_error_json(
            "qa-suite",
            "Q16[manifest-read-failed]",
            "cannot read --manifest '" +
            manifest_path +
            "': " +
            @debug.to_string(e),
          ),
        )
    }
    match @checker.parse_q16_uninstalled_claims_from_manifest_json(raw_m) {
      Ok(xs) => xs
      Err(e) =>
        return (1, q07_cli_error_json("qa-suite", "Q16[invalid-manifest]", e))
    }
  } else {
    []
  }

  // Parse out-of-band expected envelopes: keyed (`tool:polarity=sha`) and positional (`sha`).
  let keyed_envelopes : Map[String, String] = Map([])
  let positional_envelopes : Array[String] = []
  for spec in expected_envelope_args {
    match q16_cli_parse_envelope_arg(spec) {
      Err(e) =>
        return (
          2,
          q07_cli_error_json("qa-suite", "invalid-expected-envelope", e),
        )
      Ok((k, sha)) =>
        if k == "" {
          positional_envelopes.push(sha)
        } else if keyed_envelopes.contains(k) {
          return (
            2,
            q07_cli_error_json(
              "qa-suite",
              "duplicate-expected-envelope",
              "duplicate --expected-envelope key '" + k + "'",
            ),
          )
        } else {
          keyed_envelopes[k] = sha
        }
    }
  }

  let submissions : Array[@checker.Q16ReceiptSubmission] = []
  let mut pos_env_idx = 0
  for spec in trusted_receipt_args {
    let (arg_tool, arg_pol, r_path, arg_env) = match
      q16_cli_parse_receipt_arg(spec) {
      Ok(v) => v
      Err(e) =>
        return (2, q07_cli_error_json("qa-suite", "invalid-receipt-arg", e))
    }
    let raw_bytes = @fs.read_file_to_bytes(r_path) catch {
      e =>
        return (
          1,
          q07_cli_error_json(
            "qa-suite",
            "Q16[receipt-read-failed]",
            "cannot read receipt '" + r_path + "': " + @debug.to_string(e),
          ),
        )
    }
    let (tool_id, control_kind) = if arg_tool != "" && arg_pol != "" {
      (arg_tool, arg_pol)
    } else {
      q16_cli_peek_receipt_route(raw_bytes)
    }
    let key = tool_id + ":" + control_kind
    let expected_envelope_sha256 = if arg_env != "" {
      arg_env
    } else {
      match keyed_envelopes.get(key) {
        Some(sha) => sha
        None =>
          if pos_env_idx < positional_envelopes.length() {
            let sha = positional_envelopes[pos_env_idx]
            pos_env_idx = pos_env_idx + 1
            sha
          } else {
            // ZERO self-hash fallback: pass empty string so Gate fails closed
            // with Q16[missing-expected-envelope].
            ""
          }
      }
    }
    submissions.push({
      tool_id,
      control_kind,
      receipt_bytes: raw_bytes,
      expected_envelope_sha256,
    })
  }

  let ci_pf_entries : Array[@checker.PlantedFaultEntry]? = if inject_unguarded !=
    "" {
    let xs = @checker.default_q11_planted_fault_matrix()
    xs.push({
      fault_id: inject_unguarded,
      description: "CLI-injected unguarded planted fault",
      kind: @checker.MissingAssumedPropWitness,
    })
    Some(xs)
  } else {
    None
  }
  let sim_forged : String? = if simulate_forged_pass == "" {
    None
  } else {
    Some(simulate_forged_pass)
  }

  let rep = @checker.evaluate_q16_formal_qa_suite(
    submissions,
    uninstalled_claims,
    gv,
    att,
    expected_tree_oid=live_tree,
    expected_dirty_count=live_dirty,
    expected_toolchain_digest=tc_digest,
    run_ci_oracle~,
    ci_planted_fault_entries=ci_pf_entries,
    ci_simulate_forged_pass_boundary=sim_forged,
    ci_inject_stale_cache_poisoning=inject_poisoned_cache,
  )
  let out = if format == "text" {
    q16_cli_format_report_text(rep)
  } else {
    q16_cli_format_report_json(rep)
  }
  (rep.verdict_code, out)
}
