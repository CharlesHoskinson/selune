///| Pure MoonBit 1.0 RC3 native CLI (`hoskinson/agentic_validate/cmd`).
/// Subcommands:
///   validate    — Run moon check/test/prove inside hermetic bwrap with supervisor trust & SQLite cache
///   job         — Run arbitrary command inside enforced hermetic bwrap sandbox (P0-03)
///   test-escape — Execute live sandbox escape, P0-03/P0-04/P0-08/P1-08, evidence & cache test suite

///|
fn is_validate_option_name(tok : String) -> Bool {
  match tok {
    "--method"
    | "--candidate"
    | "--candidate-dir"
    | "--closure-digest"
    | "--obligation"
    | "--spec-digest"
    | "--toolchain-digest"
    | "--definitions"
    | "--flags"
    | "--timeout-s"
    | "--memory-mb"
    | "--moon-home"
    | "--solver-bins"
    | "--required-proved-packages"
    | "--overlay-candidate"
    | "--cache-db"
    | "--sample-rate-bps"
    | "--writer-id"
    | "--trust-config"
    | "--attestation-key-file"
    | "--trusted-writers-file"
    | "--builder-id"
    | "--out-evidence"
    | "--out-attestation"
    | "--out-sarif"
    | "--help"
    | "-h" => true
    _ => false
  }
}

///|
fn is_job_option_name(tok : String) -> Bool {
  match tok {
    "--candidate-dir"
    | "--timeout-s"
    | "--memory-mb"
    | "--moon-home"
    | "--solver-bins"
    | "--scratch-dir"
    | "--overlay-candidate"
    | "--cwd"
    | "--"
    | "--help"
    | "-h" => true
    _ => false
  }
}

///|
struct ValidateArgs {
  method_str : String
  candidate : String
  candidate_dir : String
  closure_digest : String
  obligation : String
  spec_digest : String
  toolchain_digest : String
  definitions : Array[String]
  flags : Array[String]
  timeout_s : Int
  memory_mb : Int
  moon_home : String
  solver_bins : Array[String]
  required_proved_packages : Array[String]
  overlay_candidate : Bool
  cache_db : String?
  sample_rate_bps : Int
  writer_id : String
  trust_config : String?
  attestation_key_file : String?
  trusted_writers_file : String?
  builder_id : String?
  out_evidence : String?
  out_attestation : String?
  out_sarif : String?
}

///|
fn parse_validate_args(args : Array[String]) -> Result[ValidateArgs, String] {
  let mut method_str = ""
  let mut candidate = ""
  let mut candidate_dir = ""
  let mut closure_digest = ""
  let mut obligation = ""
  let mut spec_digest = ""
  let mut toolchain_digest = ""
  let definitions : Array[String] = []
  let flags : Array[String] = []
  let mut timeout_s = 60
  let mut memory_mb = 2048
  let mut moon_home = host_default_moon_home()
  let solver_bins : Array[String] = []
  let required_proved_packages : Array[String] = []
  let mut overlay_candidate = false
  let mut cache_db : String? = None
  let mut sample_rate_bps = 100
  let mut writer_id = ""
  let mut trust_config : String? = None
  let mut attestation_key_file : String? = None
  let mut trusted_writers_file : String? = None
  let mut builder_id : String? = None
  let mut out_evidence : String? = None
  let mut out_attestation : String? = None
  let mut out_sarif : String? = None

  let mut i = 2
  while i < args.length() {
    let tok = args[i]
    let next_val = fn(flag : String, idx : Int) -> Result[String, String] {
      if idx + 1 >= args.length() {
        Err("missing value for " + flag)
      } else {
        Ok(args[idx + 1])
      }
    }
    match tok {
      "--method" => {
        method_str = match next_val(tok, i) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        i = i + 2
      }
      "--candidate" => {
        candidate = match next_val(tok, i) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        i = i + 2
      }
      "--candidate-dir" => {
        candidate_dir = match next_val(tok, i) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        i = i + 2
      }
      "--closure-digest" => {
        closure_digest = match next_val(tok, i) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        i = i + 2
      }
      "--obligation" => {
        obligation = match next_val(tok, i) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        i = i + 2
      }
      "--spec-digest" => {
        spec_digest = match next_val(tok, i) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        i = i + 2
      }
      "--toolchain-digest" => {
        toolchain_digest = match next_val(tok, i) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        i = i + 2
      }
      "--definitions" => {
        i = i + 1
        while i < args.length() && !is_validate_option_name(args[i]) {
          definitions.push(args[i])
          i = i + 1
        }
      }
      "--flags" => {
        i = i + 1
        while i < args.length() && !is_validate_option_name(args[i]) {
          flags.push(args[i])
          i = i + 1
        }
      }
      "--timeout-s" => {
        let v = match next_val(tok, i) {
          Ok(s) => s
          Err(e) => return Err(e)
        }
        timeout_s = match parse_int_strict(v) {
          Some(n) => n
          None => return Err("invalid integer for --timeout-s: " + v)
        }
        i = i + 2
      }
      "--memory-mb" => {
        let v = match next_val(tok, i) {
          Ok(s) => s
          Err(e) => return Err(e)
        }
        memory_mb = match parse_int_strict(v) {
          Some(n) => n
          None => return Err("invalid integer for --memory-mb: " + v)
        }
        i = i + 2
      }
      "--moon-home" => {
        moon_home = match next_val(tok, i) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        i = i + 2
      }
      "--solver-bins" => {
        i = i + 1
        while i < args.length() && !is_validate_option_name(args[i]) {
          solver_bins.push(args[i])
          i = i + 1
        }
      }
      "--required-proved-packages" => {
        i = i + 1
        while i < args.length() && !is_validate_option_name(args[i]) {
          required_proved_packages.push(args[i])
          i = i + 1
        }
      }
      "--overlay-candidate" => {
        overlay_candidate = true
        i = i + 1
      }
      "--cache-db" => {
        cache_db = Some(
          match next_val(tok, i) {
            Ok(v) => v
            Err(e) => return Err(e)
          },
        )
        i = i + 2
      }
      "--sample-rate-bps" => {
        let v = match next_val(tok, i) {
          Ok(s) => s
          Err(e) => return Err(e)
        }
        sample_rate_bps = match parse_int_strict(v) {
          Some(n) => n
          None => return Err("invalid integer for --sample-rate-bps: " + v)
        }
        i = i + 2
      }
      "--writer-id" => {
        writer_id = match next_val(tok, i) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        i = i + 2
      }
      "--trust-config" => {
        trust_config = Some(
          match next_val(tok, i) {
            Ok(v) => v
            Err(e) => return Err(e)
          },
        )
        i = i + 2
      }
      "--attestation-key-file" => {
        attestation_key_file = Some(
          match next_val(tok, i) {
            Ok(v) => v
            Err(e) => return Err(e)
          },
        )
        i = i + 2
      }
      "--trusted-writers-file" => {
        trusted_writers_file = Some(
          match next_val(tok, i) {
            Ok(v) => v
            Err(e) => return Err(e)
          },
        )
        i = i + 2
      }
      "--builder-id" => {
        builder_id = Some(
          match next_val(tok, i) {
            Ok(v) => v
            Err(e) => return Err(e)
          },
        )
        i = i + 2
      }
      "--out-evidence" => {
        out_evidence = Some(
          match next_val(tok, i) {
            Ok(v) => v
            Err(e) => return Err(e)
          },
        )
        i = i + 2
      }
      "--out-attestation" => {
        out_attestation = Some(
          match next_val(tok, i) {
            Ok(v) => v
            Err(e) => return Err(e)
          },
        )
        i = i + 2
      }
      "--out-sarif" => {
        out_sarif = Some(
          match next_val(tok, i) {
            Ok(v) => v
            Err(e) => return Err(e)
          },
        )
        i = i + 2
      }
      other => return Err("unknown validate argument: " + other)
    }
  }

  if method_str.length() == 0 {
    return Err("missing required --method")
  }
  if candidate.length() == 0 {
    return Err("missing required --candidate")
  }
  if candidate_dir.length() == 0 {
    return Err("missing required --candidate-dir")
  }
  if closure_digest.length() == 0 {
    return Err("missing required --closure-digest")
  }
  if obligation.length() == 0 {
    return Err("missing required --obligation")
  }
  if spec_digest.length() == 0 {
    return Err("missing required --spec-digest")
  }
  if toolchain_digest.length() == 0 {
    return Err("missing required --toolchain-digest")
  }
  if definitions.length() == 0 {
    return Err("missing required --definitions")
  }
  if writer_id.length() == 0 {
    return Err("missing required --writer-id")
  }

  Ok({
    method_str,
    candidate,
    candidate_dir,
    closure_digest,
    obligation,
    spec_digest,
    toolchain_digest,
    definitions,
    flags,
    timeout_s,
    memory_mb,
    moon_home,
    solver_bins,
    required_proved_packages,
    overlay_candidate,
    cache_db,
    sample_rate_bps,
    writer_id,
    trust_config,
    attestation_key_file,
    trusted_writers_file,
    builder_id,
    out_evidence,
    out_attestation,
    out_sarif,
  })
}

///|
struct JobArgs {
  candidate_dir : String
  timeout_s : Int
  memory_mb : Int
  moon_home : String
  solver_bins : Array[String]
  scratch_dir : String?
  overlay_candidate : Bool
  cwd : String
  inner_cmd : Array[String]
}

///|
fn parse_job_args(args : Array[String]) -> Result[JobArgs, String] {
  let mut candidate_dir = ""
  let mut timeout_s = 60
  let mut memory_mb = 2048
  let mut moon_home = host_default_moon_home()
  let solver_bins : Array[String] = []
  let mut scratch_dir : String? = None
  let mut overlay_candidate = false
  let mut cwd = "/work/src"
  let inner_cmd : Array[String] = []

  let mut i = 2
  while i < args.length() {
    let tok = args[i]
    if tok == "--" {
      i = i + 1
      while i < args.length() {
        inner_cmd.push(args[i])
        i = i + 1
      }
      break
    }
    let next_val = fn(flag : String, idx : Int) -> Result[String, String] {
      if idx + 1 >= args.length() {
        Err("missing value for " + flag)
      } else {
        Ok(args[idx + 1])
      }
    }
    match tok {
      "--candidate-dir" => {
        candidate_dir = match next_val(tok, i) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        i = i + 2
      }
      "--timeout-s" => {
        let v = match next_val(tok, i) {
          Ok(s) => s
          Err(e) => return Err(e)
        }
        timeout_s = match parse_int_strict(v) {
          Some(n) => n
          None => return Err("invalid integer for --timeout-s: " + v)
        }
        i = i + 2
      }
      "--memory-mb" => {
        let v = match next_val(tok, i) {
          Ok(s) => s
          Err(e) => return Err(e)
        }
        memory_mb = match parse_int_strict(v) {
          Some(n) => n
          None => return Err("invalid integer for --memory-mb: " + v)
        }
        i = i + 2
      }
      "--moon-home" => {
        moon_home = match next_val(tok, i) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        i = i + 2
      }
      "--solver-bins" => {
        i = i + 1
        while i < args.length() && !is_job_option_name(args[i]) {
          solver_bins.push(args[i])
          i = i + 1
        }
      }
      "--scratch-dir" => {
        scratch_dir = Some(
          match next_val(tok, i) {
            Ok(v) => v
            Err(e) => return Err(e)
          },
        )
        i = i + 2
      }
      "--overlay-candidate" => {
        overlay_candidate = true
        i = i + 1
      }
      "--cwd" => {
        cwd = match next_val(tok, i) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        i = i + 2
      }
      other => {
        if other.has_prefix("--") {
          return Err("unknown job argument: " + other)
        }
        while i < args.length() {
          inner_cmd.push(args[i])
          i = i + 1
        }
        break
      }
    }
  }
  if candidate_dir.length() == 0 {
    return Err("missing required --candidate-dir")
  }
  Ok({
    candidate_dir,
    timeout_s,
    memory_mb,
    moon_home,
    solver_bins,
    scratch_dir,
    overlay_candidate,
    cwd,
    inner_cmd,
  })
}

///|
fn cmd_job(args : Array[String]) -> Int {
  let ja = match parse_job_args(args) {
    Ok(a) => a
    Err(e) => {
      host_stderr_line("{\"error\":" + @ev.json_string(e) + "}")
      return 2
    }
  }
  if ja.inner_cmd.length() == 0 {
    host_stderr_line("{\"error\":\"missing inner_cmd after --\"}")
    return 2
  }
  let cfg = SandboxRunConfig::make(
    candidate_dir=ja.candidate_dir,
    moon_home=ja.moon_home,
    scratch_dir=ja.scratch_dir,
    timeout_s=ja.timeout_s,
    memory_mb=ja.memory_mb,
    overlay_candidate=ja.overlay_candidate,
    solver_bins=ja.solver_bins,
  )
  let res = match run_in_sandbox(cfg, ja.inner_cmd, cwd=ja.cwd) {
    Ok(r) => r
    Err(e) => {
      host_stderr_line("{\"error\":" + @ev.json_string(e) + "}")
      return 2
    }
  }
  host_stdout_line(res.to_job_json())
  if !res.timed_out && !res.cancelled && res.exit_code == Some(0) {
    0
  } else {
    1
  }
}

///|
fn cmd_validate(args : Array[String]) -> Int {
  let va = match parse_validate_args(args) {
    Ok(a) => a
    Err(e) => {
      host_stderr_line("{\"error\":" + @ev.json_string(e) + "}")
      return 2
    }
  }
  let method_kind = match parse_validation_method(va.method_str) {
    Ok(m) => m
    Err(e) => {
      host_stderr_line("{\"error\":" + @ev.json_string(e) + "}")
      return 2
    }
  }

  // P0-08: Fail closed if supervisor trust config is missing or writer_id is untrusted!
  let trust = match
    load_supervisor_trust_config(
      trust_config_path=va.trust_config,
      attestation_key_file=va.attestation_key_file,
      trusted_writers_file=va.trusted_writers_file,
      builder_id=va.builder_id,
    ) {
    Ok(t) => t
    Err(e) => {
      host_stderr_line(
        "{\"error\":" +
        @ev.json_string(e.message()) +
        ",\"status\":\"untrusted\"}",
      )
      return 2
    }
  }
  let writer_secret = match trust.writer_secret_for(va.writer_id) {
    Ok(s) => s
    Err(e) => {
      host_stderr_line(
        "{\"error\":" +
        @ev.json_string(e.message()) +
        ",\"status\":\"untrusted\"}",
      )
      return 2
    }
  }

  let cfg_policy = SandboxRunConfig::make(
    candidate_dir=va.candidate_dir,
    moon_home=va.moon_home,
    timeout_s=va.timeout_s,
    memory_mb=va.memory_mb,
    overlay_candidate=va.overlay_candidate,
    solver_bins=va.solver_bins,
  ).execution_policy()

  let run_fresh = fn() -> Result[(@ev.EvidenceRecord, @ev.DsseEnvelope?, String), String] {
    match
      validate_obligation(
        method_kind~,
        candidate=va.candidate,
        candidate_dir=va.candidate_dir,
        closure_digest=va.closure_digest,
        definitions=va.definitions,
        obligation=va.obligation,
        specification_digest=va.spec_digest,
        toolchain_digest=va.toolchain_digest,
        flags=va.flags,
        timeout_s=va.timeout_s,
        memory_mb=va.memory_mb,
        moon_home=va.moon_home,
        solver_bins=va.solver_bins,
        required_proved_packages=va.required_proved_packages,
        overlay_candidate=va.overlay_candidate,
        signing_key=Some(trust.attestation_key),
        keyid=Some(trust.attestation_keyid),
        builder_id=trust.builder_id,
      ) {
      Ok(o) => Ok((o.record, o.attestation, o.sarif_json))
      Err(e) => Err(e)
    }
  }

  let final_res : Result[(@ev.EvidenceRecord, @ev.DsseEnvelope?, String), String] = match
    va.cache_db {
    Some(db_path) => {
      let cache = match
        PersistentEvidenceCache::open(
          db_path,
          trusted_writers=trust.trusted_writers,
          sample_rate_bps=va.sample_rate_bps,
          attestation_verify_key=Some(trust.attestation_key),
        ) {
        Ok(c) => c
        Err(e) => {
          host_stderr_line("{\"error\":" + @ev.json_string(e.message()) + "}")
          return 2
        }
      }
      let ck = @cache.compute_cache_key({
        obligation: va.obligation,
        method_name: va.method_str,
        specification_digest: va.spec_digest,
        closure_digest: va.closure_digest,
        toolchain_digest: va.toolchain_digest,
        flags: va.flags,
        execution_policy: cfg_policy,
      })
      let rerun_only_rec = fn() -> Result[@ev.EvidenceRecord, String] {
        match run_fresh() {
          Ok((r, _, _)) => Ok(r)
          Err(e) => Err(e)
        }
      }
      let out : Result[(@ev.EvidenceRecord, @ev.DsseEnvelope?, String), String] = match
        cache.lookup(
          ck,
          va.obligation,
          rerun_only_rec,
          expected_method=va.method_str,
          expected_spec_digest=va.spec_digest,
          expected_closure_digest=va.closure_digest,
          expected_toolchain_digest=va.toolchain_digest,
        ) {
        Err(e) => Err(e.message())
        Ok((outcome, Some(cached_rec))) =>
          match
            cached_rec.scope_for_cache_reuse(
              va.candidate,
              va.definitions,
              cache_key=ck,
              expected_method=va.method_str,
              expected_obligation=va.obligation,
              expected_spec_digest=va.spec_digest,
              expected_closure_digest=va.closure_digest,
              expected_toolchain_digest=va.toolchain_digest,
              sampled_verified=outcome == "sampled_hit_verified",
            ) {
            Err(_) => Err("Cache provenance rebinding mismatch")
            Ok(scoped_rec) => {
              let env = @ev.sign_intoto_slsa(
                scoped_rec,
                trust.attestation_key,
                trust.attestation_keyid,
                va.flags,
                builder_id=trust.builder_id,
              )
              let sarif = @ev.export_sarif_v2_1_0(scoped_rec, [])
              Ok((scoped_rec, Some(env), sarif))
            }
          }
        Ok((_, None)) =>
          match run_fresh() {
            Err(e) => Err(e)
            Ok((rec, env, sarif)) => {
              let wsig = @cache.sign_cache_write(
                va.writer_id,
                writer_secret,
                ck,
                rec.evidence_id(),
              )
              match cache.store(va.writer_id, wsig, ck, rec, attestation=env) {
                Err(e) => Err(e.message())
                Ok(_) => Ok((rec, env, sarif))
              }
            }
          }
      }
      cache.close()
      out
    }
    None => run_fresh()
  }

  let (rec, env_opt, sarif_json) = match final_res {
    Ok(t) => t
    Err(e) => {
      host_stderr_line("{\"error\":" + @ev.json_string(e) + "}")
      return 2
    }
  }

  match va.out_evidence {
    Some(p) =>
      match write_text_file(p, rec.to_canonical_json() + "\n") {
        Err(e) => {
          host_stderr_line("{\"error\":" + @ev.json_string(e) + "}")
          return 2
        }
        Ok(_) => ()
      }
    None => ()
  }
  match (va.out_attestation, env_opt) {
    (Some(p), Some(env)) =>
      match write_text_file(p, env.to_canonical_json() + "\n") {
        Err(e) => {
          host_stderr_line("{\"error\":" + @ev.json_string(e) + "}")
          return 2
        }
        Ok(_) => ()
      }
    _ => ()
  }
  match va.out_sarif {
    Some(p) =>
      match write_text_file(p, sarif_json + "\n") {
        Err(e) => {
          host_stderr_line("{\"error\":" + @ev.json_string(e) + "}")
          return 2
        }
        Ok(_) => ()
      }
    None => ()
  }

  host_stdout_line(rec.to_canonical_json())
  if rec.result().is_positive() {
    0
  } else {
    1
  }
}

///|
fn print_usage() -> Unit {
  host_stdout_line("agentic_validate — Native MoonBit 1.0 RC3 Hermetic Sandbox Validator CLI")
  host_stdout_line("Usage:")
  host_stdout_line("  validate --method moon-check|moon-test|moon-prove --candidate ID --candidate-dir DIR ...")
  host_stdout_line("  job --candidate-dir DIR [--timeout-s N] [--memory-mb N] [--overlay-candidate] -- <cmd...>")
  host_stdout_line("  test-escape")
  host_stdout_line("  spec-gate --root DIR [--interop-doc PATH] [--run-fixtures]")
  host_stdout_line("  ledger-gen --root DIR --change NAME [--module MOD] [--out PATH]")
  host_stdout_line("  manual-gen --root DIR --out-dir EXTERNAL_DIR [--tree OID] [--proof-pkg DIR]... [--issuer-id ID]")
  host_stdout_line("  manual-generate --root DIR --tree OID --receipt PATH --out EXTERNAL_PATH [--anchor id|path|line|sym|desc] ...")
  host_stdout_line("  manual-verify --root DIR --manual PATH [--tree OID] [--receipts-dir DIR] [--issuer-id ID]")
  host_stdout_line("  emit-proof-receipt --out PATH --tree OID --goals N [--row ROW] [--issuer-id ID]")
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    print_usage()
    @env.exit(2)
  }
  let code = match args[1] {
    "validate" => cmd_validate(args)
    "job" => cmd_job(args)
    "test-escape" => run_test_escape_suite()
    "spec-gate" => cmd_spec_gate(args)
    "ledger-gen" => cmd_ledger_gen(args)
    "manual-gen" => cmd_manual_gen(args)
    "manual-generate" => cmd_manual_generate(args)
    "manual-verify" => cmd_manual_verify(args)
    "emit-proof-receipt" => cmd_emit_proof_receipt(args)
    "__probe-escape" => run_internal_probe_escape(args)
    "__probe-spam" => run_internal_probe_spam(args)
    "__probe-oom" => run_internal_probe_oom(args)
    "__probe-write" => run_internal_probe_write(args)
    "--help" | "-h" | "help" => {
      print_usage()
      0
    }
    other => {
      host_stderr_line("{\"error\":" + @ev.json_string("unknown subcommand: " + other) + "}")
      2
    }
  }
  if code != 0 {
    @env.exit(code)
  }
}
